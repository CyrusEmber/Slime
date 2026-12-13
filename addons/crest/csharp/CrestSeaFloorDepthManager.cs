using Godot;
using Godot.Collections;

namespace Crest.Godot;

/// C# sea-floor depth manager: clear-to-baseline plus heightfield max/replace
/// injections using the same RG32F shader contract as Crest.
[GlobalClass]
public partial class CrestSeaFloorDepthManagerCs : RefCounted
{
    public CrestLodDataMgrCs Data { get; } = new();
    public Texture2DArrayRD texture_array => Data.TextureArray;
    private RenderingDevice? _device;
    private CrestRDComputeCs? _clear;
    private CrestRDComputeCs? _inject;
    private readonly System.Collections.Generic.Dictionary<ulong, (Rid Rid, bool Owned)> _textureCache = new();
    private Rid _fallbackTexture;

    public void init_mgr(int resolution, int layers)
    {
        Data.InitSim(resolution, layers, RenderingDevice.DataFormat.R32G32Sfloat, false,
            new Color(CrestConstantsCs.OceanDepthBaseline, 0, 0, 0));
        _device = Data.Device;
        if (_device != null)
        {
            _clear = CrestRDComputeCs.FromFile(_device, "res://addons/crest/shaders/sim/clear_rg32f.glsl");
            _inject = CrestRDComputeCs.FromFile(_device, "res://addons/crest/shaders/sim/inject_depth.glsl");
        }
    }

    public void update_sim(GodotObject? lodTransform, Rid cascadeCurrent, Array inputs, double oceanLevel = 0.0)
    {
        if (_device == null || _clear == null || !_clear.IsValid)
            return;
        var clearSet = _clear.MakeTransientUniformSet(new Array<RDUniform> { Data.MakeImageUniform(0, false) });
        _clear.DispatchFloats(Groups(), Groups(), (uint)Data.LayerCount,
            clearSet, new[] { (float)Data.Resolution, CrestConstantsCs.OceanDepthBaseline, 0.0f });
        CrestRDComputeCs.FreeUniformSetDeferred(_device, clearSet);
        if (_inject == null || !_inject.IsValid)
            return;
        for (int i = 0; i < inputs.Count; i++)
        {
            using var value = inputs[i];
            if (value.VariantType != Variant.Type.Dictionary) continue;
            using var input = value.AsGodotDictionary();
            DispatchInput(cascadeCurrent, input, (float)oceanLevel);
        }
    }

    public void InvalidateTexture(Texture2D? texture)
    {
        if (_device == null || texture == null) return;
        var key = texture.GetInstanceId();
        if (!_textureCache.Remove(key, out var entry) || !entry.Owned || !entry.Rid.IsValid) return;
        // 视口纹理(owned = false)归渲染服务器所有,不由这里释放。
        CrestRDComputeCs.FreeRidDeferred(_device, entry.Rid);
    }

    public void free_rids()
    {
        _clear?.DisposeRid();
        _inject?.DisposeRid();
        if (_device != null)
        {
            // 只释放本设备分配的(图片上传)条目;视口纹理归渲染服务器所有,不在此释放。
                foreach (var entry in _textureCache.Values)
                    if (entry.Owned && entry.Rid.IsValid) CrestRDComputeCs.FreeRidDeferred(_device, entry.Rid);
            if (_fallbackTexture.IsValid) CrestRDComputeCs.FreeRidDeferred(_device, _fallbackTexture);
        }
        _textureCache.Clear();
        _fallbackTexture = new Rid();
        Data.FreeRids();
    }

    private void DispatchInput(Rid cascadeCurrent, global::Godot.Collections.Dictionary input, float oceanLevel)
    {
        var texture = GetTexture(input);
        var texUniform = new RDUniform { UniformType = RenderingDevice.UniformType.SamplerWithTexture, Binding = 1 };
        texUniform.AddId(Data.Sampler);
        texUniform.AddId(TextureRid(texture));
        var set = _inject!.MakeTransientUniformSet(new Array<RDUniform>
        {
            StorageUniform(0, cascadeCurrent), texUniform, Data.MakeImageUniform(2, false),
        });
        var center = input.ContainsKey(CrestDataKeys.rect_center) ? (Vector2)input[CrestDataKeys.rect_center] : Vector2.Zero;
        var half = input.ContainsKey(CrestDataKeys.rect_half_size) ? (Vector2)input[CrestDataKeys.rect_half_size] : Vector2.One;
        var values = new[]
        {
            (float)Data.Resolution, (float)Data.LayerCount, center.X, center.Y,
            half.X, half.Y,
            input.ContainsKey(CrestDataKeys.height_offset) ? (float)input[CrestDataKeys.height_offset] : 0.0f,
            input.ContainsKey(CrestDataKeys.sea_level_offset) ? (float)input[CrestDataKeys.sea_level_offset] : 0.0f,
            input.ContainsKey(CrestDataKeys.mode) ? (float)input[CrestDataKeys.mode] : 0.0f,
            oceanLevel,
        };
        _inject.DispatchFloats(Groups(), Groups(), (uint)Data.LayerCount,
            set, values);
        CrestRDComputeCs.FreeUniformSetDeferred(_device!, set);
    }

    private uint Groups() => (uint)Mathf.CeilToInt(Data.Resolution / 8.0f);

    private static RDUniform StorageUniform(uint binding, Rid rid)
    {
        var uniform = new RDUniform { UniformType = RenderingDevice.UniformType.StorageBuffer, Binding = (int)binding };
        uniform.AddId(rid);
        return uniform;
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
        image.Convert(Image.Format.Rf);
        var format = new RDTextureFormat { Format = RenderingDevice.DataFormat.R32Sfloat,
            Width = (uint)image.GetWidth(), Height = (uint)image.GetHeight(),
            UsageBits = RenderingDevice.TextureUsageBits.SamplingBit | RenderingDevice.TextureUsageBits.CanUpdateBit };
        var rid = _device.TextureCreate(format, new RDTextureView(), new Array<byte[]> { image.GetData() });
        _textureCache[key] = (rid, true);
        return rid;
    }

    private Rid FallbackTexture()
    {
        if (_device == null || _fallbackTexture.IsValid) return _fallbackTexture;
        var format = new RDTextureFormat { Format = RenderingDevice.DataFormat.R32Sfloat, Width = 1, Height = 1,
            UsageBits = RenderingDevice.TextureUsageBits.SamplingBit | RenderingDevice.TextureUsageBits.CanUpdateBit };
        var data = System.BitConverter.GetBytes(CrestConstantsCs.OceanDepthBaseline);
        _fallbackTexture = _device.TextureCreate(format, new RDTextureView(), new Array<byte[]> { data });
        return _fallbackTexture;
    }
}
