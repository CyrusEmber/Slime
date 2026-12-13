using Godot;
using System;

namespace Crest.Godot;

/// GPU regression: an unbroken ocean must cover a red background at every pose.
/// Exercises the real vertex shader, meshes and cascade uploads, not a CPU mirror.
public partial class CrestMeshSeamSelfTest : Node3D
{
    public override async void _Ready()
    {
        if (RenderingServer.GetRenderingDevice() == null)
        {
            GD.PushError("[Crest seams] RenderingDevice required; run without --headless.");
            GetTree().Quit(1);
            return;
        }

        try
        {
            AddChild(new WorldEnvironment
            {
                Environment = new global::Godot.Environment
                {
                    BackgroundMode = global::Godot.Environment.BGMode.Color,
                    BackgroundColor = Colors.Red,
                    AmbientLightSource = global::Godot.Environment.AmbientSource.Color,
                    AmbientLightColor = Colors.White,
                },
            });
            var camera = new Camera3D { Current = true, Fov = 50.0f, Far = 20000.0f };
            AddChild(camera);
            var checks = 0;
            var failures = 0;
            // Includes non-power-of-two geometry density, both sides of zero,
            // the exact island regression, scale changes and large teleports.
            var positions = new[]
            {
                new Vector3(-54.00001f, 52.89142f, 44.02865f),
                new Vector3(-54.000004f, 52.89142f, 44.02865f),
                new Vector3(-54.0f, 52.89142f, 44.02865f),
                new Vector3(-53.999996f, 52.89142f, 44.02865f),
                new Vector3(54.00001f, 52.89142f, -44.02865f),
                new Vector3(0.000001f, 36.01f, -0.000001f),
                new Vector3(-0.000001f, 35.99f, 0.000001f),
                new Vector3(500.00003f, 68.01f, -500.00003f),
                new Vector3(-500.00003f, 67.99f, 500.00003f),
            };
            foreach (var (resolution, downsample) in new[] { (256, 4), (384, 2), (512, 1) })
            {
                var shader = GD.Load<Shader>("res://addons/crest/shaders/ocean.gdshader");
                var material = new ShaderMaterial { Shader = shader };
                // Debug 19 shades every above-water fragment green. Red pixels
                // therefore measure missing geometry independently of lighting,
                // refraction, foam and caustics; retain real wave displacement.
                material.SetShaderParameter(CrestShaderNames.debug_view, 19.0f);
                material.SetShaderParameter(CrestShaderNames.force_opaque, 1.0f);
                var ocean = new CrestOceanRendererFacade
                {
                    _material = material,
                    _lodDataResolution = resolution,
                    _geometryDownSampleFactor = downsample,
                    _lodCount = 7,
                    _minScale = 4.0f,
                    _maxScale = 128.0f,
                    _createFoamSim = false,
                    _createSeaFloorDepthData = false,
                    EnableTransitionOverlap = false,
                    _viewpoint = camera,
                };
                ocean.AddChild(new CrestShapeGerstner
                {
                    _randomSeed = 1701,
                    _overrideGlobalWindSpeed = true,
                    _windSpeed = 6.0f,
                    _spectrum = new CrestWaveSpectrum { _multiplier = 0.14f, _chop = 0.55f },
                });
                AddChild(ocean);
                foreach (var position in positions)
                {
                    camera.Position = position;
                    // Island camera direction, with the whole image below the
                    // horizon. The finite outer skirt covers the entire view.
                    camera.LookAt(position + new Vector3(54.0f, -52.89142f, -44.02865f));
                    // Check the transition frames as well as the settled pose.
                    for (var frame = 0; frame < 24; frame++)
                    {
                        await ToSignal(GetTree(), SceneTree.SignalName.ProcessFrame);
                        await ToSignal(RenderingServer.Singleton, RenderingServer.SignalName.FramePostDraw);
                        if (frame is not (2 or 8 or 23)) continue;
                        using var image = GetViewport().GetTexture().GetImage();
                        image.Convert(Image.Format.Rgba8);
                        var data = image.GetData();
                        var exposed = 0;
                        for (var i = 0; i < data.Length; i += 4)
                            if (data[i] > 180 && data[i + 1] < 80 && data[i + 2] < 80) exposed++;
                        checks++;
                        if (exposed == 0) continue;
                        failures++;
                        var path = System.IO.Path.Combine(OS.GetTempDir(), $"crest_seam_failure_{resolution}_{checks}.png");
                        image.SavePng(path);
                        GD.PrintErr($"[Crest seams] {exposed} exposed pixels at {position}, frame {frame}; {path}");
                    }
                }
                ocean.Free();
                await ToSignal(GetTree(), SceneTree.SignalName.ProcessFrame);
            }
            GD.Print($"[Crest seams] done — checks: {checks}, failures: {failures}");
            GetTree().Quit(failures == 0 ? 0 : 1);
        }
        catch (Exception exception)
        {
            GD.PushError($"[Crest seams] {exception}");
            GetTree().Quit(1);
        }
    }
}
