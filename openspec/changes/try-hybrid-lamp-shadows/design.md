## Design

Reuse the project's Vulkan acceleration structure and ray generation workflow. Trace from each fixture into the actual static city in local coordinates. Skip moving joint pieces and the emitting shapes. The first hit distance along each octahedrally mapped ray can be reused for any camera position and time because the architecture and fixtures are fixed.

Build the atlas once on a worker with a local device. Retain the raster path until validation succeeds. The kingdom material samples visibility per receiver in world space, tracking lamp energy, range, distance fade, material colour and wetness. Exclude the replacement direct contribution from native lamps on those batches only. Restore all bindings when disabled. Do not touch other cities or mutate shared library materials.

Keep this mode separate from the moving-camera ReSTIR and SVGF experiment. Optical depth for a fixed point source does not require per-frame stochastic history. Rigid movers can receive shadows but are excluded from the static acceleration structure. The atlas cannot model their moving occlusion.

## Evidence

The first pass uses Godot's Vulkan RenderingDevice API and the project's existing hardware ray probe. The native lighting reference is Godot's `get_omni_attenuation` in `scene_forward_lights_inc.glsl`. The replacement term uses a simplified diffuse and roughness response. Receiver-plane depth correction and a weighted 5×5 percentage-closer filter soften the angular visibility boundary. This approximates a penumbra. There is no ray-traced reflection or path-traced indirect light.

The custom board entry `20261222-011230-kingdom-rt` pairs 15 views and 240-frame H.264 sweeps. Both use 1280×720, 4× MSAA, Balanced shadows, SSIL, weather seed 421 and the same five cameras. Frames 45, 135 and 195 were checked against sequential decoding. The intermediate entries are `20261222-005520-hybrid-shadows` and `20261222-010630-rt-penumbra`.

On the RTX 3060 Ti the worker reported 490–636 ms across the captured runs for 23 lamps, excluding main-thread preparation, texture upload and shader warmup. The midnight gate viewport GPU median was 3.258 ms with raster shadows and 3.354 ms with cached visibility over 24 frames each. These are short individual measurements. The compiler still prints `OpTypeAccelerationStructureKHR is not supported yet` while the actual generated atlas contains both blocked and clear rays. No third-party SDK is linked.
