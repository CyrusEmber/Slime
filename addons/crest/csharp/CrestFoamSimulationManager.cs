using Godot;
using Godot.Collections;

namespace Crest.Godot;

/// C# foam simulation manager with fixed-step scheduling, prewarm and GPU input injection.
[GlobalClass]
public partial class CrestFoamSimulationManagerCs : RefCounted
{
    public CrestSimSettingsFoam settings { get; set; } = new();
    public CrestLodDataMgrCs Data { get; } = new();
    public Texture2DArrayRD texture_array => Data.TextureArray;
    public float TimeToSimulate { get; private set; }
    public bool NeedsPrewarm { get; private set; } = true;
    public int LastSubstepCount { get; private set; }
    public float LastSubstepDelta { get; private set; }
    private RenderingDevice? _device;
    private CrestRDComputeCs? _update;
    private CrestRDComputeCs? _inject;
    private readonly System.Collections.Generic.Dictionary<ulong, (Rid Rid, bool Owned)> _textureCache = new();
    private Rid _fallbackTexture;

    public void InitManager(int resolution, int layers, CrestSimSettingsFoam? source = null)
    {
        settings = source ?? new CrestSimSettingsFoam();
        Data.InitSim(resolution, layers, RenderingDevice.DataFormat.R16Sfloat, true);
        _device = Data.Device;
        if (_device != null)
        {
            _update = CrestRDComputeCs.FromFile(_device, "res://addons/crest/shaders/sim/update_foam.glsl");
            _inject = CrestRDComputeCs.FromFile(_device, "res://addons/crest/shaders/sim/inject_foam.glsl");
        }
        TimeToSimulate = 0.0f;
        NeedsPrewarm = true;
        LastSubstepCount = 0;
        LastSubstepDelta = 0.0f;
    }

    public void NotifyTeleport() => NeedsPrewarm = true;

    /// Advances the fixed-frequency simulation clock and returns the number
    /// of dispatches the renderer should issue this frame.
    public int UpdateSchedule(float delta)
    {
        var frequency = Mathf.Max(settings._simulationFrequency, 1.0f);
        TimeToSimulate += Mathf.Max(delta, 0.0f);
        var substeps = Mathf.FloorToInt(TimeToSimulate * frequency);
        var step = 1.0f / frequency;
        if (substeps == 0)
        {
            substeps = 1;
            LastSubstepDelta = 0.0f;
        }
        else
        {
            TimeToSimulate -= substeps * step;
            LastSubstepDelta = step;
        }
        LastSubstepCount = substeps;
        return substeps;
    }

    /// Dispatches one update step using the same bindings and float-only push
    /// constants as the compute shader contract. Returns false when no GPU is present.
    public bool DispatchUpdate(float dt, Rid cascadeCurrent, Rid cascadeSource,
        CrestLodDataMgrCs? flow, CrestLodDataMgrCs? animatedWaves,
        CrestLodDataMgrCs? depth, float oceanLevel, float lodChange,
        bool useSourceTransforms)
    {
        if (_device == null || _update == null || !_update.IsValid)
            return false;
        var uniforms = new Array<RDUniform>
        {
            StorageUniform(0, cascadeCurrent), StorageUniform(1, cascadeSource),
            Data.MakeSampledUniform(2), Data.MakeImageUniform(3),
            (flow ?? Data).MakeSampledUniform(4),
            (animatedWaves ?? Data).MakeSampledUniform(5),
            (depth ?? Data).MakeSampledUniform(6),
        };
        var set = _update.MakeTransientUniformSet(uniforms);
        var values = new[]
        {
            (float)Data.Resolution, (float)Data.LayerCount, dt, lodChange, oceanLevel,
            useSourceTransforms ? 1.0f : 0.0f, settings._foamFadeRate,
            settings._waveFoamStrength, settings._waveFoamCoverage,
            (float)settings._filterWaves, settings._shorelineFoamMaxDepth,
            settings._shorelineFoamStrength, NeedsPrewarm && settings._prewarm ? 1.0f : 0.0f,
        };
        _update.DispatchFloats((uint)Mathf.CeilToInt(Data.Resolution / 8.0f),
            (uint)Mathf.CeilToInt(Data.Resolution / 8.0f), (uint)Data.LayerCount,
            set, values);
        CrestRDComputeCs.FreeUniformSetDeferred(_device, set);
        Data.SwapTargets();
        NeedsPrewarm = false;
        return true;
    }

    public int DispatchInputs(Rid cascadeCurrent, Array<Dictionary> inputs, float time)
    {
        if (_device == null || _inject == null || !_inject.IsValid)
            return 0;
        var dispatched = 0;
        for (int inputIndex = 0; inputIndex < inputs.Count; inputIndex++)
        {
            using var input = inputs[inputIndex];
            var texture = GetTexture(input);
            var textureUniform = new RDUniform
            {
                UniformType = RenderingDevice.UniformType.SamplerWithTexture,
                Binding = 1,
            };
            textureUniform.AddId(Data.Sampler);
            textureUniform.AddId(GetTextureRid(texture));
            var uniforms = new Array<RDUniform>
            {
                StorageUniform(0, cascadeCurrent), textureUniform,
                Data.MakeImageUniform(2, false),
            };
            var set = _inject.MakeTransientUniformSet(uniforms);
            var center = input.ContainsKey(CrestDataKeys.rect_center) ? (Vector2)input[CrestDataKeys.rect_center] : Vector2.Zero;
            var half = input.ContainsKey(CrestDataKeys.rect_half_size) ? (Vector2)input[CrestDataKeys.rect_half_size] : Vector2.One;
            var values = new[]
            {
                (float)Data.Resolution, (float)Data.LayerCount,
                center.X, center.Y, half.X, half.Y,
                input.ContainsKey(CrestDataKeys.strength) ? (float)input[CrestDataKeys.strength] : 1.0f,
                input.ContainsKey(CrestDataKeys.mode) ? (float)input[CrestDataKeys.mode] : 0.0f,
                texture != null ? 1.0f : 0.0f, time,
            };
            _inject.DispatchFloats((uint)Mathf.CeilToInt(Data.Resolution / 8.0f),
                (uint)Mathf.CeilToInt(Data.Resolution / 8.0f), (uint)Data.LayerCount,
                set, values);
            CrestRDComputeCs.FreeUniformSetDeferred(_device, set);
            dispatched++;
        }
        return dispatched;
    }

    public void update_sim(double delta, CrestLodTransformCs lodTransform, Rid cascadeCurrent,
        Rid cascadeSource, CrestFlowManagerCs? flow, CrestAnimatedWavesManagerCs? animatedWaves,
        CrestSeaFloorDepthManagerCs? depth, double oceanLevel, double lodChange)
    {
        _ = lodTransform;
        var count = UpdateSchedule((float)delta);
        for (var i = 0; i < count; i++)
        {
            // LOD migration maps previous-frame slices on the first substep
            // only. Subsequent substeps already use the current layout.
            var substepLodChange = i == 0 ? (float)lodChange : 0.0f;
            DispatchUpdateDynamic(LastSubstepDelta, cascadeCurrent, cascadeSource,
                flow, animatedWaves, depth, (float)oceanLevel, substepLodChange, i == 0);
        }
    }

    public void inject_inputs(CrestLodTransformCs lodTransform, Rid cascadeCurrent, Array inputs, double time)
    {
        _ = lodTransform;
        var typed = new Array<Dictionary>();
        using var typedStorage = (Array)typed;
        for (int i = 0; i < inputs.Count; i++)
        {
            using var value = inputs[i];
            if (value.VariantType != Variant.Type.Dictionary) continue;
            using var input = value.AsGodotDictionary();
            typed.Add(input);
        }
        DispatchInputs(cascadeCurrent, typed, (float)time);
    }


    public void FreeRids()
    {
        _update?.DisposeRid();
        _inject?.DisposeRid();
        if (_device != null)
        {
            // 只释放本设备分配的(图片上传)条目;视口纹理归渲染服务器所有,不在此释放。
                foreach (var entry in _textureCache.Values)
                    if (entry.Owned && entry.Rid.IsValid) CrestRDComputeCs.FreeRidDeferred(_device, entry.Rid);
            if (_fallbackTexture.IsValid)
                CrestRDComputeCs.FreeRidDeferred(_device, _fallbackTexture);
        }
        _textureCache.Clear();
        _fallbackTexture = new Rid();
        Data.FreeRids();
    }

    private static Texture2D? GetTexture(Dictionary input)
    {
        if (!input.ContainsKey(CrestDataKeys.texture))
            return null;
        using var value = input[CrestDataKeys.texture];
        return value.VariantType == Variant.Type.Object ? value.AsGodotObject() as Texture2D : null;
    }

    private Rid GetTextureRid(Texture2D? texture)
    {
        if (_device == null || texture == null)
            return GetFallbackTexture();
        var key = texture.GetInstanceId();
        if (_textureCache.TryGetValue(key, out var cached) && _device.TextureIsValid(cached.Rid))
            return cached.Rid;
        // GPU 光栅化产物是视口渲染目标(ViewportTexture):直接取渲染服务器的
        // RD 纹理,零下载零上传(同一主设备)。不属于本设备分配,FreeRids 时
        // 不可释放(owned = false)。rid 并非永久稳定:render target 新建与每次
        // resize 后要等下一次绘制才(重)分配纹理 —— 绘制前查询拿到无效 rid,
        // resize 后缓存旧 rid 同样失效。所以只缓存验证过有效的 rid,无效帧
        // 回退 1×1 纹理,下一帧查询自然恢复(动态注入源激活首帧即此情形)。
        if (texture is ViewportTexture)
        {
            var ridGpu = RenderingServer.TextureGetRdTexture(texture.GetRid());
            if (_device.TextureIsValid(ridGpu))
            {
                _textureCache[key] = (ridGpu, false);
                return ridGpu;
            }
            return GetFallbackTexture();
        }
        var image = texture.GetImage();
        if (image == null || image.IsEmpty())
            return GetFallbackTexture();
        image.Convert(Image.Format.Rgbaf);
        var format = new RDTextureFormat
        {
            Format = RenderingDevice.DataFormat.R32G32B32A32Sfloat,
            Width = (uint)image.GetWidth(), Height = (uint)image.GetHeight(),
            UsageBits = RenderingDevice.TextureUsageBits.SamplingBit |
                RenderingDevice.TextureUsageBits.CanUpdateBit,
        };
        var rid = _device.TextureCreate(format, new RDTextureView(), new Array<byte[]> { image.GetData() });
        _textureCache[key] = (rid, true);
        return rid;
    }

    private Rid GetFallbackTexture()
    {
        if (_device == null || _fallbackTexture.IsValid)
            return _fallbackTexture;
        var format = new RDTextureFormat
        {
            Format = RenderingDevice.DataFormat.R32G32B32A32Sfloat,
            Width = 1, Height = 1,
            UsageBits = RenderingDevice.TextureUsageBits.SamplingBit |
                RenderingDevice.TextureUsageBits.CanUpdateBit,
        };
        var data = CrestRDComputeCs.PackPushConstants(new[] { 1.0f, 1.0f, 1.0f, 1.0f });
        _fallbackTexture = _device.TextureCreate(format, new RDTextureView(), new Array<byte[]> { data });
        return _fallbackTexture;
    }

    private static RDUniform StorageUniform(uint binding, Rid rid)
    {
        var uniform = new RDUniform
        {
            UniformType = RenderingDevice.UniformType.StorageBuffer,
            Binding = (int)binding,
        };
        uniform.AddId(rid);
        return uniform;
    }

    private bool DispatchUpdateDynamic(float dt, Rid cascadeCurrent, Rid cascadeSource,
        CrestFlowManagerCs? flow, CrestAnimatedWavesManagerCs? animatedWaves,
        CrestSeaFloorDepthManagerCs? depth,
        float oceanLevel, float lodChange, bool useSourceTransforms)
    {
        if (_device == null || _update == null || !_update.IsValid)
            return false;
        var uniforms = new Array<RDUniform>
        {
            StorageUniform(0, cascadeCurrent), StorageUniform(1, cascadeSource),
            Data.MakeSampledUniform(2), Data.MakeImageUniform(3),
            flow?.Data.MakeSampledUniform(4) ?? Data.MakeSampledUniform(4),
            animatedWaves?.Data.MakeSampledUniform(5) ?? Data.MakeSampledUniform(5),
            depth?.Data.MakeSampledUniform(6) ?? Data.MakeSampledUniform(6),
        };
        var set = _update.MakeTransientUniformSet(uniforms);
        var values = new[]
        {
            (float)Data.Resolution, (float)Data.LayerCount, dt, lodChange, oceanLevel,
            useSourceTransforms ? 1.0f : 0.0f, settings._foamFadeRate,
            settings._waveFoamStrength, settings._waveFoamCoverage,
            (float)settings._filterWaves, settings._shorelineFoamMaxDepth,
            settings._shorelineFoamStrength, NeedsPrewarm && settings._prewarm ? 1.0f : 0.0f,
        };
        _update.DispatchFloats((uint)Mathf.CeilToInt(Data.Resolution / 8.0f),
            (uint)Mathf.CeilToInt(Data.Resolution / 8.0f), (uint)Data.LayerCount,
            set, values);
        CrestRDComputeCs.FreeUniformSetDeferred(_device, set);
        Data.SwapTargets();
        NeedsPrewarm = false;
        return true;
    }

}
