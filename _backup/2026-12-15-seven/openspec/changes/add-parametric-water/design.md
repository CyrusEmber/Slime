# How Crest simulation data moves through a frame

This data map governs explicit Crest 5.10 reference runs. Gameplay can reuse kernels without importing the reference configuration. See the [Godot bindings and implementation status](implementation.md).

## Source map

All paths start at `Packages/com.waveharmonic.crest/Runtime/` in the supplied 5.10.0 package. In `Scripts/WaterRenderer.cs`, the calls to `Simulations.Add` define the order below. Each row names a class in `Scripts/Data/`. Preserve its settings, inputs, formats and enabled state. The list describes available layers. A given configuration can disable some of them.

| Order | Source class | Data it provides |
| --- | --- | --- |
| 1 | `DepthLod.cs` | Scene height and optional signed distance to shore. Sampling converts scene height to water depth. |
| 2 | `LevelLod.cs` | Local water level relative to the base water plane. |
| 3 | `FlowLod.cs` | Horizontal current in world X and Z, in metres per second. |
| 4 | `DynamicWavesLod.cs` | Local surface height and vertical speed. Input spheres disturb this field. |
| 5 | `AnimatedWavesLod.cs` | Combined displacement in XYZ. The level offset is packed into W when enabled. |
| 6 | `FoamLod.cs` | Accumulated foam from wave compression, shore depth and foam inputs. |
| 7 | `AbsorptionLod.cs` | Spatial variation in how water absorbs light. |
| 8 | `ScatteringLod.cs` | Spatial variation in how water scatters light. |
| 9 | `ClipLod.cs` | A mask that marks where water is clipped. |
| 10 | `AlbedoLod.cs` | Surface color and alpha. |
| 11 | `ShadowLod.cs` | Soft shadow in red and hard shadow in green, with separate history weights. |

## Shared data before the first pass

Read the package settings, serialized assets and their references together. Track each value back to its class default, asset or scene override. Preserve the source configuration in reference fixtures. Keep the package and extracted Unity sources outside version control.

Use `Scripts/Data/Lod.cs`, `Scripts/Data/PersistentLod.cs` and `Shaders/Library/Cascade.hlsl` for grid layout and lifetime. Each layer needs its resolution, format, slice count, snapped origin, texel size, scale and sampling rules. Track previous transforms and buffers only where the source uses them. Preserve the source behavior for a disabled layer.

## Frame order

1. Update the viewpoint, water center, cascade transforms and time data. Keep the previous transforms available for history reads.
2. Follow the simulation loop in `Scripts/WaterRenderer.cs`. Respect enabled flags, end-of-frame exclusions and each layer's own update rate. Keep camera-dependent shadow work in its camera phase.
3. Execute the recorded passes and follow the source's `AfterExecute` sequence. Expose the correct buffer generation to each consumer.
4. Preserve the request and result timing of the collision, flow and depth providers. A delayed result belongs to the position and time that produced it.

## Wave and interaction data

- **Spectrum.** Follow `Scripts/Waves/WaveSpectrum.cs`, `Scripts/Data/Input/Shape/ShapeFFT.cs` and `Scripts/Waves/FFTCompute.cs`. Carry the 14 octave controls, power conversion, disabled bands, chop, gravity scales, wind, alignment and turbulence into `Shaders/Waves/FFT/FFTSpectrum.compute`. Keep the source mode selection, initialization, dispersion and transforms in `Shaders/Waves/FFT/FFTCompute.compute`.
- **Dynamic Waves.** Follow `Scripts/Data/Input/SphereWaterInteraction.cs` and `Shaders/Data/Input/Hidden/SphereWaterInteraction.compute` for immersion, relative velocity, motion offsets and force inputs. Follow `Shaders/Data/UpdateDynamicWaves.compute` for propagation, damping, current transport, edge handling and depth attenuation. Keep horizontal flow separate from vertical speed.
- **Composition.** Follow `Shaders/Library/Flow.hlsl` and `Shaders/Data/ShapeCombine.compute` for timed flow sampling, scale blending and dynamic displacement. In `Shaders/Data/PackLevel.compute`, the level lookup uses the horizontally displaced position. Keep this offset separate from vertical wave displacement until sampling.

## Other fields and queries

- `Shaders/Data/UpdateFoam.compute` updates foam history. Preserve its prewarm, transport, decay, compression and shore contributions.
- `Shaders/Data/ShorelineColor.compute` uses the selected shoreline source and falloff. Keep absorption, scattering, clipping and albedo as distinct fields.
- `Shaders/Data/UpdateShadow.compute` updates both shadow channels. Translate the camera and light inputs to Forward+ while retaining the source history rules.
- `Shaders/Data/Query/QueryDisplacements.compute` and `Shaders/Data/Query/QueryFlow.compute` define GPU reads. Follow the providers in `Scripts/Data/Query/` for collision, flow and depth results, including sample filtering and coordinate conversion.

## Godot boundary

Translate Unity resources, command buffers and shader bindings to Godot resources, RenderingDevice commands and GLSL. Preserve units, channel meanings, update order and lifetimes. Record each source producer, its Godot destination and its readers as the port progresses. Mark unresolved bindings explicitly. Keep the island solver and its textures outside this data path.
