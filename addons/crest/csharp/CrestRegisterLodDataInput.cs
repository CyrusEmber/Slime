using Godot;
using Godot.Collections;

namespace Crest.Godot;

/// C# port of Crest's RegisterLodDataInput base. Like Unity's component +
/// Renderer pairing, the Godot node is the renderer: Mesh stores the input
/// geometry and its ShaderMaterial stores the official Crest shader fields.
[Tool, GlobalClass]
public partial class CrestRegisterLodDataInput : MeshInstance3D, ICrestLodDataInputProvider
{
    private readonly System.Collections.Generic.Dictionary<string, (int Hash, Texture2D Texture)> _rasterCache = new();
    private int _activeSurface = -1;
    [Export] public bool _checkShaderName { get; set; } = true;
    [Export] public bool _checkShaderPasses { get; set; } = true;
    [Export] public bool _disableRenderer { get; set; } = true;
    /// Sim-collection toggle. Disabled inputs are invisible to the collectors
    /// (no GetInjection, no rasterization, no inject dispatch) — dynamic
    /// spawners (boat wakes, burst effects) park their inputs this way while
    /// idle so parked sources cost nothing per frame. Setting this re-syncs
    /// group membership immediately when inside the tree.
    [Export] public bool _enabled
    {
        get => _enabledValue;
        set { _enabledValue = value; SyncCollectionGroup(); }
    }
    private bool _enabledValue = true;
    public override void _EnterTree()
    {
        if (_enabledValue) AddToGroup(CollectionGroup);
    }

    /// The sim-collector group this input registers with.
    protected virtual string CollectionGroup => "";

    void SyncCollectionGroup()
    {
        if (!IsInsideTree()) return;
        var group = CollectionGroup;
        if (group == string.Empty) return;
        if (_enabledValue && !IsInGroup(group)) AddToGroup(group);
        else if (!_enabledValue && IsInGroup(group)) RemoveFromGroup(group);
    }

    public ShaderMaterial? GetInputMaterial()
    {
        if (MaterialOverride is ShaderMaterial material) return material;
        if (Mesh == null || Mesh.GetSurfaceCount() == 0) return null;
        var surface = _activeSurface >= 0 ? _activeSurface : 0;
        return Mesh.SurfaceGetMaterial(surface) as ShaderMaterial;
    }

    private Shader? _namedShader;
    private string _inputShaderName = string.Empty;
    private static readonly System.Collections.Generic.Dictionary<string, StringName> ParameterNames = new();
    public string GetInputShaderName()
    {
        var shader = GetInputMaterial()?.Shader;
        // Editor resources can be renamed in-place; runtime scene resources have stable paths.
        if (Engine.IsEditorHint() || shader != _namedShader)
        {
            _namedShader = shader;
            var path = shader?.ResourcePath ?? string.Empty;
            _inputShaderName = path.GetFile().GetBaseName().ToLowerInvariant();
        }
        return _inputShaderName;
    }
    protected Variant MaterialParameter(string name)
    {
        if (!ParameterNames.TryGetValue(name, out var key)) ParameterNames.Add(name, key = new StringName(name));
        return GetInputMaterial()?.GetShaderParameter(key) ?? default;
    }

    protected float MaterialFloat(string name, float fallback = 0.0f)
    {
        using var value = MaterialParameter(name);
        return value.VariantType is Variant.Type.Float or Variant.Type.Int ? (float)value : fallback;
    }

    protected Color MaterialColor(string name, Color fallback)
    {
        using var value = MaterialParameter(name);
        return value.VariantType == Variant.Type.Color ? (Color)value : fallback;
    }

    protected Vector4 MaterialVector4(string name, Vector4 fallback)
    {
        using var value = MaterialParameter(name);
        return value.VariantType == Variant.Type.Vector4 ? (Vector4)value : fallback;
    }

    protected Texture2D? MaterialTexture(string name)
    {
        using var value = MaterialParameter(name);
        return value.VariantType == Variant.Type.Object ? value.AsGodotObject() as Texture2D : null;
    }

    // GPU 光栅化的注入矩形(与视口纹理覆盖范围严格一致)。有它时
    // GetRectCenter/GetRectHalfSize 报告它,inject shader 的世界→UV 映射才不会
    // 与纹理错位;CPU 回退路径仍用精确包围盒。
    internal Vector2 GpuRectCenter;
    internal Vector2 GpuRectHalf;
    internal bool GpuRectValid;

    private protected Texture2D RasterizedInput(string cacheKey, CrestInputRasterizer.ValueMode mode,
        Texture2D? source = null, Color? defaultSample = null, Vector4? textureSt = null,
        float cutoff = 0.0f)
    {
        var sample = defaultSample ?? Colors.White;
        var st = textureSt ?? new Vector4(1, 1, 0, 0);
        var hash = System.HashCode.Combine(System.HashCode.Combine(Mesh?.GetInstanceId() ?? 0UL,
                GlobalTransform.GetHashCode(), GetInputMaterial()?.GetInstanceId() ?? 0UL,
                source?.GetInstanceId() ?? 0UL),
            (int)mode, sample.GetHashCode(), st.GetHashCode(), cutoff, _activeSurface);
        var surfaceKey = $"{cacheKey}:{_activeSurface}";
        if (_rasterCache.TryGetValue(surfaceKey, out var cached) && cached.Hash == hash)
            return cached.Texture;
        GpuRectValid = false;
        // GPU 优先:移动输入的 CPU 光栅化(256² Image 逐像素 SetPixel + 每帧
        // ImageTexture 上传)是帧预算杀手。多 surface 输入保持 CPU —— 逐 surface
        // 过滤的语义 GPU 视口给不了(WorldHeight 因超出 RGBA8 范围同样留给 CPU,
        // 静态几何有 hash 缓存只光栅化一次,代价可忽略)。
        if (MaterialOverride != null || (Mesh != null && Mesh.GetSurfaceCount() == 1))
        {
            var gpu = CrestInputRasterizerGpu.Rasterize(this, mode, source, sample, st, cutoff,
                out var rectCenter, out var rectHalf);
            if (gpu != null)
            {
                GpuRectCenter = rectCenter;
                GpuRectHalf = rectHalf;
                GpuRectValid = true;
                _rasterCache[surfaceKey] = (hash, gpu);
                return gpu;
            }
        }
        var texture = CrestInputRasterizer.Rasterize(this, 256, mode, source, sample, st, cutoff, _activeSurface);
        _rasterCache[surfaceKey] = (hash, texture);
        return texture;
    }

    public Vector2 GetRectCenter()
    {
        if (GpuRectValid) return GpuRectCenter;
        GetWorldXzBounds(out var minimum, out var maximum);
        return (minimum + maximum) * 0.5f;
    }

    /// Unity's input shaders subtract the sampled horizontal water motion
    /// when FollowHorizontalMotion is disabled. Moving the projected input
    /// rectangle by the same amount is equivalent for our raster textures.
    protected Vector2 GetRectCenter(bool followHorizontalMotion)
    {
        var center = GetRectCenter();
        if (followHorizontalMotion) return center;
        var displacement = CrestCollisionCs.SampleDisplacement(center);
        return center - new Vector2(displacement.X, displacement.Z);
    }

    public Vector2 GetRectHalfSize()
    {
        if (GpuRectValid) return GpuRectHalf;
        GetWorldXzBounds(out var minimum, out var maximum);
        var half = (maximum - minimum) * 0.5f;
        return new Vector2(Mathf.Max(half.X, 0.001f), Mathf.Max(half.Y, 0.001f));
    }

    private void GetWorldXzBounds(out Vector2 minimum, out Vector2 maximum)
    {
        if (Mesh == null)
        {
            minimum = maximum = new Vector2(GlobalPosition.X, GlobalPosition.Z);
            return;
        }
        CrestInputRasterizer.WorldBounds(this, out minimum, out maximum);
    }

    public virtual Dictionary GetInjection() => new();

    public virtual Array GetInjections()
    {
        var result = new Array();
        if (MaterialOverride != null || Mesh == null || Mesh.GetSurfaceCount() <= 1)
        {
            using var injection = GetInjection();
            if (injection.Count > 0) result.Add(injection);
            return result;
        }

        try
        {
            for (var surface = 0; surface < Mesh.GetSurfaceCount(); surface++)
            {
                if (Mesh.SurfaceGetMaterial(surface) is not ShaderMaterial) continue;
                _activeSurface = surface;
                using var injection = GetInjection();
                if (injection.Count > 0) result.Add(injection);
            }
        }
        finally
        {
            _activeSurface = -1;
        }
        return result;
    }
}
