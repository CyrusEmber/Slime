# Crest 5.10.0 data port · 2026-12-14

The standalone probe uses a local Godot RenderingDevice. The [island host](../../../../scripts/environment/crest_preview.gd) uses the main RenderingDevice and [publishes textures](../../../../assets/shaders/environment/crest_publish.glsl) directly to the water shader. See [reproduction](../../../../docs/modules/water.md#crest-data-provider) and the [Unity entry points](design.md#source-map).

## Source inventory

The local package SHA-256 is `9f6f1c28db67a3d756af32451a19a714e6d380b0d770d9c31ecc695395ce4461`. The [importer](../../../../tools/import_crest_data.py) reads Unity YAML directly from the archive. It resolves managed reference IDs, keeps 64-bit identifiers as strings, preserves local object names, activity and transforms, decodes octave mute flags and records prefab modifications separately. The generated JSON stays in the ignored capture directory.

The importer follows nested prefab instances and applies overrides per instance. It resolves component transforms, material inheritance, mesh references and shader paths across 38 serialized files. Twelve external GUIDs remain unresolved, including the Storm material and a Main depth texture. The eight selectable scene configurations reuse the island host. The standalone generator loads scene objects separately. The Examples controller supplies another 22 configurations.

Waterfall loads six inputs including the local Gerstner quad through [the source adapter](../../../../scripts/environment/crest_source_inputs.gd). Planes, a sloped face and a horizontal cylinder use analytic height functions. The flow and foam quads use material values. The parent rotation maps local forward onto world +X. A DX12 probe at the origin returned 4.998 m of level and 2 m/s along +X. Level also contributes to the published slope. Arbitrary Unity mesh rasterization remains open.

Twelve external GUIDs were absent from the supplied package. Ten are references in `Runtime/Settings/Resources.asset`. The Main scene depth probe references a missing saved texture (`83ef00b95b0b64a31b16163a45a7323b`). The Storm renderer references a missing material (`e7ba21da00c774e2abd1253e36784c36`). The importer lists these in `external_guids`. The Storm spectrum resolves independently of that material.

## Godot bindings

| Source stage | Godot destination | Stored data and next reader |
| --- | --- | --- |
| WaterRenderer, Lod, PersistentLod | [crest_data.gd](../../../../scripts/environment/crest_data.gd), [crest_simulation.gd](../../../../scripts/environment/crest_simulation.gd) | Layer settings, snapped grids, old and new origins, per-layer step accumulators and history offsets. The dispatcher runs enabled layers in source order. |
| Depth, Level, Flow | [crest_fields.glsl](../../../../assets/shaders/environment/crest_fields.glsl) inputAt | Terrain Y and optional shore distance, level offset, current XZ in m/s. Dynamic Waves, composition, foam, color and queries read these fields. |
| SphereWaterInteraction, UpdateDynamicWaves | advanceWave, acceleration | Previous height and vertical velocity are backtraced by flow. A damped wave step precedes input acceleration. The next step reads the published pair. |
| WaveSpectrum, ShapeFFT, FFTCompute | fft_parameters and [crest_fft.glsl](../../../../assets/shaders/environment/crest_fft.glsl) | Wind in m/s, 14 power, chop and gravity entries. Sixteen periodic spectra use seeded forward and backward modes. Two inverse transforms produce XYZ displacement. |
| ShapeGerstner, Gerstner.compute | generate_swell and swell | Stratified wavelength and direction, power interpolation, dispersion, snapped vectors and phase pairs. The combined Storm choice adds these to FFT displacements. |
| Area.hlsl, ClipPrimitive.compute | set_inputs and drawInputs | Ordered uniform areas, five blend operations, local space signed distance for spheres, boxes and rectangles. Spline and painted inputs remain open. |
| AnimatedWavesGenerate, ShapeCombine, PackLevel | ambient, combine | Coarse-to-fine composition reads adjacent slices, two flow offsets and local wave gradients. XYZ holds displacement. W holds the sampled level offset. |
| UpdateFoam | foam | History follows the current. Compression, shore depth and external input add foam. The scalar decays at the configured rate. |
| ShorelineColor, Clip, Albedo | inputAt and field pass | Depth or distance drives the color gradient. Clip holds mask coverage. Albedo stores RGBA. |
| UpdateShadow, Blur | shadowSample and separable blur passes | Camera visibility and fade feed soft and hard channels. Temporal weighting, terrain rejection and jitter precede history storage. |
| Query, Cascade | filtered, readQuery, submit and fetch | Four horizontal inversion iterations locate wave displacement. Depth and flow use the original position. Results include the submitted request and frame number. |

## Verification and remaining differences

[The GPU probe](../../../../tests/test_crest_data.gd) dispatched all nine renderer configurations on Godot 4.7.2 Forward+ with Vulkan and subsequently Direct3D 12 on an RTX 3060 Ti. Ripples and Waterfall have no ShapeFFT in the selected file and returned zero ambient displacement in this isolated run. The other seven produced nonzero displacement. Wakes used its original nine slices, 384-cell Dynamic Waves, 128-point FFT and 30 Hz foam. Six steps included a sphere moving for three ticks, release and a grid shift.

A separate fixture enabled all eleven layers at 64 cells with explicit map inputs. At frame six one sample returned depth 0.2 m, level offset 0.15 m, flow (0.25, -0.2) m/s, foam 0.09296 and soft/hard shadow (0.12549, 0.30980). These are diagnostics from synthetic inputs. The fixture does not modify sample settings or game quality.

- Storage uses float4 buffers with explicit half or normalized rounding for common layer formats. Disabled depth uses a finite 65504 m sentinel. Other disabled fields return zero. Manual format variants and precision differences remain to be checked.
- The FFT re-evaluates deterministic initial modes with each dispatch. The implementation packs the real transforms and assigns independent offsets to the local and global FFTs. Wave generation and flow sampling are fused. The live provider handles uniform areas with queue ordering and clip primitives. Spline, arbitrary mesh and painted inputs still need general data bindings. Sample-specific primitives are described below.
- The host supplies raster maps, sphere motion, scale and light visibility. The standalone fixture does not use a scene camera. The graphical host supplies a light visibility texture. A constant or supplied map exercises the field update only. Shallow Water Simulation is excluded.
- Standalone fetch waits for one outstanding local-device batch. This demonstrates request identity and filtering. The live host uses asynchronous readback with the original physics tick. Matching the Unity queue lifecycle remains open. No Unity reference session was run.

## Direct3D 12 preview

F5 and the Windows launcher use [crest_host.gd](../../../../scripts/environment/crest_host.gd) with the main RenderingDevice. The graphical island uses Wakes, an island bed, fixed base scale 4 m, nine slices and explicit enable overrides for all eleven layers. The source assets retain their original flags. Six shared arrays carry shape and level, slope and compression plus foam, absorption plus soft shadow, scattering plus hard shadow, albedo with negative alpha for clipping, and horizontal flow.

| Source | Live binding | Differences still to review |
| --- | --- | --- |
| Water.shadergraph, Wakes material, texture references | The importer reads graph defaults before applying material values. The package supplies normals, caustics and packed foam. | The separate Storm combination selects the wind, FFT and Gerstner swell. The 512 m band can generate very large displacements. One isolated deep-water query returned −47.19 m vertically. Godot random sampling and direct evaluation of tiled Gerstner modes differ from Unity random sequences and texture interpolation. Storm has no resolved scene material. There is no authored lake scene in the import. |
| JumpFloodSDF, UpdateShadow | Bidirectional jump flood on the completed island bed and a top-down Forward+ light receiver feeding the shadow history. | The 512-square receiver follows the simulation center at mean water level. The update projects displaced samples through the main camera and retains history outside the view. Fade uses the Godot sun distance and fade start. The light receiver differs from Unity shadow atlas access. |
| Query, FloatingObject, SphereWaterInteraction | Body-sized minimum slice, two 0.1 m normal queries, filtered velocity, wave compensation and blended contact fields. The first enabled Wakes sphere supplies the initial settings. The editor exposes all five. | The slime supplies its collider radius. The two Boats_Probes interaction transforms and radii scale with hull dimensions. Boats_Probes uses a fitted footprint, effective area and SI mass conversion. FloatingBox lift uses normalized slime depth and distributes force to the soft body. These are host adaptations, not Unity prefab replication. |
| Surface/Fragment, Fresnel, VolumeLighting, Normal, Refraction, Caustics, Foam, Emission | Dedicated [surface](../../../../assets/shaders/environment/crest_surface.gdshader) plus Godot Forward+ lighting. | FlowLod offsets drive normals, foam and caustics. PinchSSS uses compression and sun direction. Shader Graph variants, environment lighting and the complete specular response remain unverified. |
| WaterReflections, UnderwaterShared | Dedicated [camera](../../../../scripts/environment/crest_camera.gd) and [volume](../../../../assets/shaders/environment/crest_volume.gdshader). Wakes starts with the mirror disabled. | The meniscus uses per-pixel near-plane displacement and slopes from the shared arrays. Full oblique clipping, the dedicated waterline texture and Unity render ordering remain open. Godot disables subsurface scattering on transparent mirror targets. |

Run [the live check](../../../../tools/check_crest_panel.gd) with the graphical console and the imported package. It exercises eleven control pages, saves and reloads a local flow area, rejects a truncated spectrum, reads the eleven fields, checks queued area blends and a clip rectangle, probes twenty shadow positions, drives a swimming body and checks a pitched rigid box with two hull inputs under both Boats_Probes and Boats_AlignNormal. Foam shading includes normal derivatives, ambient light, reflection occlusion and underwater transmission. The runtime Areas and Presets pages are Godot controls. CrestWaterPreset exposes saved tuning and area properties through the Godot Inspector. Unity custom drawers and scene handles remain open. Pass `--legacy-water` to check comparison node isolation. No Unity reference run or visual acceptance is implied.

### Direct3D 12 checks after isolation

Godot 4.7.2 Forward+ reported D3D12 12_0 on the RTX 3060 Ti. The graphical test selected the combined Storm source and then switched back to FFT only. The packed swell table changed from 122 entries to zero. The two ordered FlowLod inputs returned 0.75 m/s along Z. The camera check toggled the meniscus, activated a below-water mirror with a submerged camera and returned to the original view. The transparent viewport reported a subsurface scattering warning.

One 60-frame swim returned 58 valid samples with peak absolute Dynamic Waves height 0.0352 m. A separate inclined box reported 27 wet physics ticks out of 30, peak absolute pitch rate 0.386 rad/s and two distinct bow and stern interactions. These readings depend on timing and local waves. They serve as diagnostics only.

### Historical matched capture before isolation

The [replay](../../../../tools/review_crest.gd) uses the generated island, a 60 Hz fixed step, a 1280×720 viewport and matching camera poses. It records every other frame. Both runs disable supplemental spray. The slime receives a target horizontal speed of 2.2 m/s for two seconds, then stops driving. The two runs share this control schedule and do not force the same trajectory.

| Local capture | Swim median luma | Viewport GPU median | Viewport GPU p95 |
| --- | ---: | ---: | ---: |
| dxlegacyMatch | 0.3686 | 3.346 ms | 7.236 ms |
| dxcrestMatch | 0.3634 | 3.283 ms | 7.463 ms |

Both logs report D3D12 12_0 on the RTX 3060 Ti. The timings cover the viewport only and cannot establish the total cost of the simulation. Live queries along the swim path returned heights from −0.0424 to 0.1020 m. The first preview produced a continuous white patch over the reef. The revised foam threshold uses the package pattern and the shorter island band. The leading ridge remains weaker than in the control. The edited comparison and unlabelled preview are local under `screenshots/islet/dx12-preview/`.

## Standalone scenes

[The generator](../../../../scripts/gen/crest_scene.gd) consumes camera and sun transforms, primitive meshes, material scalar and color values, rigid bodies, colliders, motion tracks and input sockets. It runs in a separate SceneTree. The simulation follows the camera and samples separately snapped origins per cascade. A dense central plane expands towards the far clip distance. This host uses Godot physical sky and a stretched grid. Unity atmosphere, post-processing, camera controllers and tiled mesh transitions remain distinct.

- Main loads the nested Island model. Its importer has global scale 10 with file scale disabled. Compensating for Godot's centimetre conversion yields a 570.85 m footprint. Main and Stylized project static triangles into their depth probe grids. The missing Main depth texture cannot be compared to the reconstruction.
- Wakes moves five independent sphere inputs and the mounted camera. Ripples applies the timed radial velocity injection from RippleGenerator and DynamicWavesAddBump. Waterfall uses a local spectrum and five geometry inputs.
- [Boat and Boats](../../../../scripts/environment/crest_scene_body.gd) use the source probe arrays and weights, mass, drag, torque, control values, collider dimensions and socket transforms. The interior clip follows Open Container. Its buoyancy samples the displaced surface through the visual clip. The scripted DX12 checks require every body to register water contact. Longer voyages, grounding, controller curves and complete watertight hull behavior remain unverified.
- [Example events](../../../../scripts/environment/crest_scene_events.gd) resolve the source controller clips, Hermite position keys, surface and shore queries and audio volume events. Automated checks load streams silently. RandomMotion uses Godot Perlin noise. The selector loads all 22 prefabs and cycles on N/M. The checks cover switching, queries and selected component bindings. The example Sine Wave graph uses its material frequency, speed and amplitude. Trail and particle sources write a 128-square foam input map from motion and lifetime. Particle drag and the missing mask texture use an approximation. OverrideGlobalWaves dispatches separate 32 and 128 FFTs with independent parameters and storage for the uniform opaque texture in the package. Arbitrary texture masks, multiple overlapping local spectra, general Shader Graph conversion and full nested floating behavior remain incomplete.
- The optical path includes the material switches for displacement normals, minimum reflection direction, shoreline foam, distortion and planar smoothness. The viewport reflection samples a four-tap footprint when smoothness is enabled. This approximates Unity's mip chain. Full oblique clipping and dedicated waterline buffers remain open.

To run the scene check, launch the Godot console with `--path . --script res://scripts/gen/crest_scene.gd -- --crest-water --crest-scene --crest-sample=Examples --check-scene`. Substitute one of the eight named worlds for Examples. Check the exit status, the final CREST_SCENE_CHECK marker and the absence of script and rendering errors. The sample checks do not establish Unity visual equivalence.
