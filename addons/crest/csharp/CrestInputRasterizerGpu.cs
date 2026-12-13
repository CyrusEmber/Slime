using Godot;
using System.Collections.Generic;

namespace Crest.Godot;

/// <summary>
/// GPU input rasterizer: renders the input mesh into a pooled SubViewport with
/// a top-down orthographic camera, producing the coverage texture on the GPU.
/// Replaces <see cref="CrestInputRasterizer"/>'s per-frame CPU software
/// rasterization (Image.SetPixel per pixel + ImageTexture upload) for moving
/// inputs — a frame-budget killer with more than a handful of inputs.
/// Output semantics match the CPU path: U maps to +X, V maps to +Z, v = 0 sits
/// on the bounding box's min-Z side (image top row), so the inject shaders'
/// (world - center) / (2 * half) + 0.5 UV mapping needs no changes. Pixels the
/// mesh doesn't cover stay transparent black, matching the CPU path.
///
/// Supported value modes: Texture, VertexRed, Coverage, Albedo (content is
/// [0,1]-safe in the viewport's RGBA8 target). WorldHeight is NOT GPU-supported
/// here (heights exceed the [0,1] unorm range) — callers keep that mode on the
/// CPU path, where static geometry rasterizes exactly once thanks to the hash
/// cache.
///
/// Each rasterized input owns one pooled viewport; a per-call transform sync is
/// all a moving input needs. Half sizes are quantized to power-of-two buckets
/// so a rotating input doesn't resize its render target every frame. Idle
/// entries are freed after <see cref="IdleFramesBeforeFree"/> frames.
/// </summary>
internal static class CrestInputRasterizerGpu
{
    internal static bool Available => RenderingServer.GetRenderingDevice() != null;

    /// Raster resolution along the longer axis (CPU path uses 256).
    internal static int Resolution { get; set; } = 256;

    const int IdleFramesBeforeFree = 300;
    const float CameraHeight = 1000.0f;
    const float CameraFar = 2000.0f;

    static Shader? _modeShader;

    sealed class Entry
    {
        public SubViewport Viewport = null!;
        public MeshInstance3D Clone = null!;
        public Camera3D Camera = null!;
        public ShaderMaterial Material = null!;
        public int Mode = -1;
        public ulong SourceId;
        public Vector4 St;
        public float Cutoff = float.NaN;
        public Color DefaultSample;
        public ulong LastUsedFrame;
    }

    static readonly Dictionary<ulong, Entry> Pool = new();
    static ulong _lastSweepFrame;

    /// Rasterizes the input on the GPU. Returns null when unsupported — the
    /// caller falls back to the CPU rasterizer. Returns a stable
    /// <see cref="ViewportTexture"/>; re-calls only sync transforms/uniforms.
    internal static Texture2D? Rasterize(CrestRegisterLodDataInput input,
        CrestInputRasterizer.ValueMode mode, Texture2D? source, Color defaultSample,
        Vector4 st, float cutoff, out Vector2 rectCenter, out Vector2 rectHalf)
    {
        rectCenter = Vector2.Zero;
        rectHalf = Vector2.Zero;
        if (!Available || input.Mesh == null)
            return null;
        if (mode is CrestInputRasterizer.ValueMode.WorldHeight)
            return null;  // heights exceed the RGBA8 unorm range — keep on CPU

        var entry = GetEntry(input);
        var (center, half) = QuantizedRect(input);

        // Transform sync (every call — moving inputs land here every frame).
        entry.Clone.GlobalTransform = input.GlobalTransform;
        var halfMax = Mathf.Max(half.X, half.Y);
        entry.Camera.Projection = Camera3D.ProjectionType.Orthogonal;
        entry.Camera.KeepAspect = Camera3D.KeepAspectEnum.Height;
        // Non-square viewport, proportional to the (bucketed) rect: with
        // KeepHeight the camera's world height maps to 2*half.Y and its world
        // width to 2*half.X, so texel UV == (world - center) / (2 * half) + 0.5
        // exactly — the mapping the inject shaders assume. Bucketed halves keep
        // these sizes stable while an input rotates or drifts.
        var size = new Vector2I(
            Mathf.Max(8, Mathf.RoundToInt(Resolution * half.X / halfMax)),
            Mathf.Max(8, Mathf.RoundToInt(Resolution * half.Y / halfMax)));
        if (entry.Viewport.Size != size)
            entry.Viewport.Size = size;
        entry.Camera.Size = 2.0f * halfMax;
        entry.Camera.Transform = new Transform3D(
            new Basis(new Vector3(1, 0, 0), new Vector3(0, 0, -1), new Vector3(0, 1, 0)),
            new Vector3(center.X, CameraHeight, center.Y));
        entry.Camera.Near = 0.05f;
        entry.Camera.Far = CameraFar;

        // Uniform sync: runtime-created materials have unreliable defaults, so
        // every uniform is written explicitly on change (repo convention).
        entry.Material.SetShaderParameter(CrestShaderNames.u_mode, (int)mode);
        entry.Material.SetShaderParameter(CrestShaderNames.u_st, st);
        entry.Material.SetShaderParameter(CrestShaderNames.u_cutoff, cutoff);
        entry.Material.SetShaderParameter(CrestShaderNames.u_default, defaultSample);
        var sourceId = source?.GetInstanceId() ?? 0UL;
        if (entry.SourceId != sourceId)
        {
            entry.SourceId = sourceId;
            entry.Material.SetShaderParameter(CrestShaderNames.u_use_tex, source != null ? 1.0f : 0.0f);
            entry.Material.SetShaderParameter(CrestShaderNames.u_tex, source);
        }

        entry.LastUsedFrame = Engine.GetProcessFrames();
        SweepIdle();
        // 注入矩形必须与纹理覆盖范围一致(量化后的),基类把它报给 inject shader。
        rectCenter = center;
        rectHalf = half;
        return entry.Viewport.GetTexture();
    }

    /// World-XZ rect the texture covers: the input's axis-aligned bounds with
    /// half sizes rounded up to power-of-two buckets (stable under slow drift,
    /// so the render target isn't resized every frame by a rotating input).
    /// The base class reports this same rect to the inject shaders.
    static (Vector2 center, Vector2 half) QuantizedRect(CrestRegisterLodDataInput input)
    {
        CrestInputRasterizer.WorldBounds(input, out var min, out var max);
        var center = (min + max) * 0.5f;
        var half = (max - min) * 0.5f;
        half.X = Mathf.Max(NextPow2(half.X), 0.5f);
        half.Y = Mathf.Max(NextPow2(half.Y), 0.5f);
        return (center, half);
    }

    static float NextPow2(float value) => Mathf.Pow(2.0f, Mathf.Ceil(Mathf.Log(Mathf.Max(value, 0.001f)) / Mathf.Log(2.0f)));

    static Entry GetEntry(CrestRegisterLodDataInput input)
    {
        var key = input.GetInstanceId();
        if (Pool.TryGetValue(key, out var entry) && GodotObject.IsInstanceValid(entry.Viewport))
            return entry;

        if (_modeShader == null)
        {
            _modeShader = new Shader { Code = ModeShaderCode };
        }

        var viewport = new SubViewport
        {
            OwnWorld3D = true,           // isolated world: the clone renders alone
            TransparentBg = true,        // uncovered pixels = transparent black (CPU parity)
            Disable3D = false,
            HandleInputLocally = false,
            Msaa3D = Viewport.Msaa.Disabled,
            Size = new Vector2I(Resolution, Resolution),
            RenderTargetUpdateMode = SubViewport.UpdateMode.Always,
        };
        var clone = new MeshInstance3D
        {
            Mesh = input.Mesh,
            CastShadow = GeometryInstance3D.ShadowCastingSetting.Off,
        };
        var material = new ShaderMaterial { Shader = _modeShader };
        clone.MaterialOverride = material;
        var camera = new Camera3D { Current = true };
        viewport.AddChild(clone);
        viewport.AddChild(camera);
        input.AddChild(viewport);  // lifetime follows the input node; pool cleans stale entries

        entry = new Entry
        {
            Viewport = viewport,
            Clone = clone,
            Camera = camera,
            Material = material,
        };
        Pool[key] = entry;
        if (Pool.Count == 1)
            GD.Print("[crest] GPU input rasterizer engaged (pooled SubViewport per dynamic input)");
        return entry;
    }

    static void SweepIdle()
    {
        var frame = Engine.GetProcessFrames();
        if (frame - _lastSweepFrame < 60)
            return;
        _lastSweepFrame = frame;
        var stale = new List<ulong>();
        foreach (var (key, entry) in Pool)
        {
            if (!GodotObject.IsInstanceValid(entry.Viewport) || !GodotObject.IsInstanceValid(entry.Clone))
            {
                stale.Add(key);
                continue;
            }
            if (frame - entry.LastUsedFrame > IdleFramesBeforeFree)
            {
                entry.Viewport.QueueFree();
                stale.Add(key);
            }
        }
        foreach (var key in stale)
            Pool.Remove(key);
    }

    // One material for all value modes. Coverage reads .x downstream, so modes
    // write the semantic value into albedo's red channel (albedo = unshaded,
    // no blend — pixels are overwritten, not mixed, like the CPU writes).
    const string ModeShaderCode = """
        shader_type spatial;
        render_mode unshaded, cull_disabled, shadows_disabled;

        uniform sampler2D u_tex : source_color, filter_linear, repeat_enable;
        uniform float u_use_tex = 0.0;
        uniform vec4 u_default = vec4(1.0, 1.0, 1.0, 1.0);
        uniform vec4 u_st = vec4(1.0, 1.0, 0.0, 0.0);
        uniform int u_mode = 0; // 0 texture, 1 vertex_red, 2 coverage, 4 albedo
        uniform float u_cutoff = 0.0;

        varying vec3 v_world;

        void vertex() {
            v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
        }

        void fragment() {
            // Godot shader 语言的 fragment 不允许提前 return:用 if/else 链。
            vec3 albedo = vec3(1.0);
            vec2 uv2 = UV * u_st.xy + u_st.zw;
            if (u_mode == 2) {
                albedo = vec3(1.0);
            } else if (u_mode == 1) {
                albedo = vec3(COLOR.r);
            } else if (u_mode == 4) {
                vec4 value = (u_use_tex > 0.5 ? texture(u_tex, uv2) : u_default) * COLOR;
                if (value.a < u_cutoff) {
                    discard;
                }
                albedo = value.rgb;
            } else {
                albedo = (u_use_tex > 0.5 ? texture(u_tex, uv2) : u_default).rgb;
            }
            ALBEDO = albedo;
        }
        """;
}
