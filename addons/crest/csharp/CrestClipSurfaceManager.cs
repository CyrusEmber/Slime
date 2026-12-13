using Godot;
using Godot.Collections;

namespace Crest.Godot;

/// C# R8 clip-surface manager with default clear and masked clip/unclip inputs.
[GlobalClass]
public partial class CrestClipSurfaceManagerCs : RefCounted
{
    public CrestLodDataMgrCs Data { get; } = new();
    public Texture2DArrayRD texture_array => Data.TextureArray;
    public bool ClipByDefault { get; private set; } = true;
    private RenderingDevice? _device;
    private CrestRDComputeCs? _clear;
    private CrestRDComputeCs? _inject;
    private readonly System.Collections.Generic.Dictionary<ulong, (Rid Rid, bool Owned)> _textureCache = new();
    private Rid _fallbackTexture;
    private Rid _fallbackAnimatedWaves;

    public void init_mgr(int resolution, int layers, Resource? settings = null)
    {
        if (settings != null && settings.Get("clip_by_default").VariantType == Variant.Type.Bool)
            ClipByDefault = (bool)settings.Get("clip_by_default");
        Data.InitSim(resolution, layers, RenderingDevice.DataFormat.R8Unorm, false);
        _device = Data.Device;
        if (_device != null)
        {
            _clear = CrestRDComputeCs.FromFile(_device, "res://addons/crest/shaders/sim/clear_r8.glsl");
            _inject = CrestRDComputeCs.FromFile(_device, "res://addons/crest/shaders/sim/inject_clip.glsl");
        }
    }

    public void update_sim(CrestLodTransformCs lodTransform, Rid cascadeCurrent, Array inputs,
        CrestAnimatedWavesManagerCs? animatedWavesManager = null, double oceanLevel = 0.0)
    {
        _ = lodTransform;
        if (_device == null || _clear == null || !_clear.IsValid) return;
        var clearSet = _clear.MakeTransientUniformSet(new Array<RDUniform> { Data.MakeImageUniform(0, false) });
        _clear.DispatchFloats(Groups(), Groups(), (uint)Data.LayerCount,
            clearSet, new[] { (float)Data.Resolution, ClipByDefault ? 1.0f : 0.0f });
        CrestRDComputeCs.FreeUniformSetDeferred(_device, clearSet);
        if (_inject == null || !_inject.IsValid) return;
        for (int i = 0; i < inputs.Count; i++)
        {
            using var value = inputs[i];
            if (value.VariantType != Variant.Type.Dictionary) continue;
            using var input = value.AsGodotDictionary();
            DispatchInput(cascadeCurrent, input, animatedWavesManager, (float)oceanLevel);
        }
    }

    public void free_rids()
    {
        _clear?.DisposeRid(); _inject?.DisposeRid();
        if (_device != null)
        {
            // 只释放本设备分配的(图片上传)条目;视口纹理归渲染服务器所有,不在此释放。
                foreach (var entry in _textureCache.Values)
                    if (entry.Owned && entry.Rid.IsValid) CrestRDComputeCs.FreeRidDeferred(_device, entry.Rid);
            if (_fallbackTexture.IsValid) CrestRDComputeCs.FreeRidDeferred(_device, _fallbackTexture);
            if (_fallbackAnimatedWaves.IsValid) CrestRDComputeCs.FreeRidDeferred(_device, _fallbackAnimatedWaves);
        }
        _textureCache.Clear(); _fallbackTexture = new Rid(); _fallbackAnimatedWaves = new Rid(); Data.FreeRids();
    }

    private void DispatchInput(Rid cascadeCurrent, global::Godot.Collections.Dictionary input,
        CrestAnimatedWavesManagerCs? animatedWavesManager, float oceanLevel)
    {
        var texture = GetTexture(input);
        var texUniform = new RDUniform { UniformType = RenderingDevice.UniformType.SamplerWithTexture, Binding = 1 };
        texUniform.AddId(Data.Sampler); texUniform.AddId(TextureRid(texture));
        var animated = new RDUniform { UniformType = RenderingDevice.UniformType.SamplerWithTexture, Binding = 3 };
        animated.AddId(Data.Sampler); animated.AddId(AnimatedWavesRid(animatedWavesManager));
        var set = _inject!.MakeTransientUniformSet(new Array<RDUniform>
        {
            StorageUniform(cascadeCurrent), texUniform, Data.MakeImageUniform(2, false), animated,
        });
        var center = input.ContainsKey(CrestDataKeys.rect_center) ? (Vector2)input[CrestDataKeys.rect_center] : Vector2.Zero;
        var half = input.ContainsKey(CrestDataKeys.rect_half_size) ? (Vector2)input[CrestDataKeys.rect_half_size] : Vector2.One;
        var inverse = input.ContainsKey(CrestDataKeys.primitive_inverse) ? (Transform3D)input[CrestDataKeys.primitive_inverse] : Transform3D.Identity;
        System.ReadOnlySpan<float> values = stackalloc float[] { (float)Data.Resolution, (float)Data.LayerCount, center.X, center.Y, half.X, half.Y,
            input.ContainsKey(CrestDataKeys.mode) ? (float)input[CrestDataKeys.mode] : 0.0f, texture != null ? 1.0f : 0.0f,
            input.ContainsKey(CrestDataKeys.primitive) ? (float)input[CrestDataKeys.primitive] : -1.0f,
            input.ContainsKey(CrestDataKeys.displacement_iterations) ? (float)input[CrestDataKeys.displacement_iterations] : 4.0f,
            oceanLevel, 0.0f,
            inverse.Basis.X.X, inverse.Basis.Y.X, inverse.Basis.Z.X, inverse.Origin.X,
            inverse.Basis.X.Y, inverse.Basis.Y.Y, inverse.Basis.Z.Y, inverse.Origin.Y,
            inverse.Basis.X.Z, inverse.Basis.Y.Z, inverse.Basis.Z.Z, inverse.Origin.Z };
        _inject.DispatchFloats(Groups(), Groups(), (uint)Data.LayerCount,
            set, values);
        CrestRDComputeCs.FreeUniformSetDeferred(_device!, set);
    }

    private Rid AnimatedWavesRid(CrestAnimatedWavesManagerCs? manager)
    {
        if (manager != null && manager.Data.CurrentTexture().IsValid)
            return manager.Data.CurrentTexture();
        if (_device == null || _fallbackAnimatedWaves.IsValid) return _fallbackAnimatedWaves;
        var format = new RDTextureFormat
        {
            Format = RenderingDevice.DataFormat.R16G16B16A16Sfloat, Width = 1, Height = 1, ArrayLayers = 2,
            TextureType = RenderingDevice.TextureType.Type2DArray,
            UsageBits = RenderingDevice.TextureUsageBits.SamplingBit | RenderingDevice.TextureUsageBits.CanUpdateBit,
        };
        _fallbackAnimatedWaves = _device.TextureCreate(format, new RDTextureView(),
            new Array<byte[]> { new byte[8], new byte[8] });
        return _fallbackAnimatedWaves;
    }

    private uint Groups() => (uint)Mathf.CeilToInt(Data.Resolution / 8.0f);
    private static RDUniform StorageUniform(Rid rid)
    {
        var uniform = new RDUniform { UniformType = RenderingDevice.UniformType.StorageBuffer, Binding = 0 };
        uniform.AddId(rid); return uniform;
    }
    private static Texture2D? GetTexture(global::Godot.Collections.Dictionary input)
    {
        if (!input.ContainsKey(CrestDataKeys.texture)) return null;
        using var value = input[CrestDataKeys.texture];
        return value.VariantType == Variant.Type.Object ? value.AsGodotObject() as Texture2D : null;
    }
    private Rid TextureRid(Texture2D? texture)
    {
        if (_device == null || texture == null) return FallbackTexture();
        var key = texture.GetInstanceId();
        if (_textureCache.TryGetValue(key, out var cached) && _device.TextureIsValid(cached.Rid)) return cached.Rid;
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
            return FallbackTexture();
        }
        var image = texture.GetImage();
        if (image == null || image.IsEmpty()) return FallbackTexture();
        image.Convert(Image.Format.Rgbaf);
        var format = TextureFormat((uint)image.GetWidth(), (uint)image.GetHeight());
        var rid = _device.TextureCreate(format, new RDTextureView(), new Array<byte[]> { image.GetData() });
        _textureCache[key] = (rid, true); return rid;
    }
    private Rid FallbackTexture()
    {
        if (_device == null || _fallbackTexture.IsValid) return _fallbackTexture;
        _fallbackTexture = _device.TextureCreate(TextureFormat(1, 1), new RDTextureView(),
            new Array<byte[]> { CrestRDComputeCs.PackPushConstants(new[] { 1.0f, 1.0f, 1.0f, 1.0f }) });
        return _fallbackTexture;
    }
    private static RDTextureFormat TextureFormat(uint width, uint height) => new()
    {
        Format = RenderingDevice.DataFormat.R32G32B32A32Sfloat, Width = width, Height = height,
        UsageBits = RenderingDevice.TextureUsageBits.SamplingBit | RenderingDevice.TextureUsageBits.CanUpdateBit,
    };
}
