## Prototype

Reuse the kingdom's generated batches, nearby village, kiln and moving rigid pieces. Use the main view's depth and normals to find reflecting surfaces, hardware intersections for secondary rays and the existing Forward+ lighting as the fallback. Preserve the current resolution and MSAA. Keep GPU output on the render device.

The [Khronos Vulkan reflection example](https://github.com/KhronosGroup/Vulkan-Samples/tree/main/shaders/ray_tracing_reflection) informs the payload and world-space reflection calculation. [FidelityFX SSSR](https://github.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK/blob/v1.1.4/sdk/include/FidelityFX/gpu/sssr/ffx_sssr_intersect.h) informs roughness handling and the fallback to environment lighting. Use Godot's existing compositor API for the handoff. No vendor SDK is linked.

## Integration

The F3 option preserves the saved shadow bit and adds the reflection bit. A camera compositor effect uses five deterministic cone directions, traces a single bounce and filters the result with depth and normal checks. The hit program returns a primitive index and distance. Fetching the palette in ray generation avoided invalid RGB payloads on the tested backend. An automated live GPU check verifies finite, nonzero radiance in addition to dispatch counts, switching modes and restoring the original compositor.

The test scene supplied 396724 triangles and 301 rigid moving parts. The top-level structure uses updated transforms each frame. The armour and roadway receiver tests approximate material membership with position, roughness and orientation. Reflected light uses instance tints, emission and an approximate sky and key response. Deforming objects, foliage, water and the complete material shading of reflected geometry remain outside this prototype. Fast toggling or initial activation can cost time to construct the scene.

## Review

Use board entry `20261222-013740-rt-wet-streets` for the final pair. Earlier diagnostic captures include an invalid output and an unchanged result and are excluded from this comparison. The final pair uses the play entry, weather seed 421, clear sky, inspected wetness 1, 1280×720, 4× MSAA, Balanced, SSIL and no cached lamp shadows. The capture has 15 PNGs and a 240-frame video per version. The main camera ran the reflection pass for all 1008 submitted frames. Matched seeks were decoded at frames 45, 135 and 195.

| View | Viewport GPU median off (ms) | On (ms) |
|---|---:|---:|
| Armour at 18:00 | 6.820 | 7.198 |
| Shoulder at 18:00 | 6.736 | 7.037 |
| Gate at midnight | 3.397 | 4.111 |
| Market at midnight | 3.004 | 4.104 |
| Camp at midnight | 3.490 | 4.734 |

These 24-frame samples are specific to the RTX 3060 Ti Vulkan run and exclude the rest of the frame. Godot still prints an OpTypeAccelerationStructureKHR diagnostic during compilation. The GPU buffer test and images confirmed functioning intersections on this machine.
