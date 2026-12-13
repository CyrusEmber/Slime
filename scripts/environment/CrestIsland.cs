using Crest.Godot;
using Godot;

// Feed native Crest cascades to either the island material or the complete Crest ocean.
public partial class CrestIsland : Node3D
{
    private readonly CrestOceanRendererFacade _ocean = new()
    {
        Name = "CrestOcean",
        _globalWindSpeed = 12.0f,
        _minScale = 4.0f,
        _simSettingsFoam = new CrestSimSettingsFoam
        {
            _shorelineFoamMaxDepth = 0.18f,
            _shorelineFoamStrength = 0.35f,
        },
    };
    private CrestShapeFFT? _waves;
    private static CrestShapeFFT CreateWaves() => new()
    {
        Name = "CrestFFT",
        _weight = 0.018f,
        _spectrum = new CrestWaveSpectrum { _chop = 0.5f },
    };
    private Node3D? _body;
    private CrestSphereWaterInteraction? _sphere;

    public void Setup(Texture2D bed, float extent, float level, uint reflectionMask,
        ShaderMaterial? surface, bool ripplesEnabled)
    {
        _ocean.Position = Vector3.Up * level;
        _ocean._createDynamicWaveSim = ripplesEnabled;
        _ocean._createFlowSim = ripplesEnabled;
        if (surface == null)
        {
            _waves = CreateWaves();
            _ocean.AddChild(_waves);
        }
        else
        {
            // Let Crest publish its textures and LOD transforms directly to Water.
            _ocean.Visible = false;
            _ocean._material = surface;
        }
        var depth = new CrestOceanDepthCache { Name = "IslandDepth", Position = Vector3.Down * level };
        depth.SetBakedCache(bed, Vector2.One * extent);
        _ocean.AddChild(depth);
        AddChild(_ocean);
        ProcessPriority = _ocean.ProcessPriority + 1;
        if (surface != null)
        {
            SetProcess(false);
            return;
        }
        _ocean._material?.SetShaderParameter("refraction_strength", 0.10f);
        AddChild(new CrestOceanPlanarReflection { Name = "CrestReflection", _reflectionLayers = reflectionMask });
        AddChild(new CrestUnderwaterRenderer { Name = "CrestUnderwater" });
    }

    public void Track(Node3D body, float radius)
    {
        if (!_ocean._createDynamicWaveSim) return;
        // A fresh interaction starts with no velocity on respawn or form change.
        _sphere?.Free();
        _body = body;
        _sphere = new CrestSphereWaterInteraction
        {
            Name = "CrestContact",
            _radius = radius,
            _weight = 4.0f,
            _weightUpDownMul = 0.25f,
        };
        AddChild(_sphere);
    }

    public override void _PhysicsProcess(double delta)
    {
        if (_sphere == null) return;
        if (!IsInstanceValid(_body) || !_body!.IsInsideTree())
        {
            _sphere.Free();
            _sphere = null;
            return;
        }
        _sphere.GlobalPosition = _body.Call("body_center").AsVector3();
    }

    public override void _Process(double delta)
    {
        // The low chase camera is usually inside Crest's two-metre transition.
        // Use its above-water shading for folded faces above the splash zone.
        var camera = GetViewport().GetCamera3D();
        if (camera != null && camera.GlobalPosition.Y > _ocean.OceanLevel + 0.25f)
            _ocean._material?.SetShaderParameter("force_underwater", -1.0f);
    }

    public int WaveUpdates() => _waves?.SampleDispatchCount ?? 0;
    public int ContactUpdates() => _ocean.SphereDispatchCount;
}
