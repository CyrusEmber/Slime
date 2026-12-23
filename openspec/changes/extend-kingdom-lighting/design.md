## Boundaries

WeatherRig owns per-viewport selection of shadowed kingdom fixtures. Score by projected influence and energy with hysteresis. Off and Low reserve no local maps, Balanced and High have independent caps. The sun remains the only shadowed directional light.

The Vulkan probe owns its own device and static city BLAS. It will first record a moving camera without history. Reproject into the previous view, reject disocclusion and combine temporal and spatial candidates with target density correction. Refresh visibility after selection. Reconstruct an independent signal history and filter only across compatible surfaces. Compare against exhaustive visibility on the same rays. Keep these experiments isolated from F5 until moving geometry and compositing are supported.

Evaluate optional SDFGI with the kingdom shell as static geometry and moving light sources. Keep SSIL and the same input resolution. Check costs on the gate, camp, nave and market before choosing defaults.

## Open-source references

- Godot's MIT-licensed Forward+ implementation provides the positional [shadow atlas and fading](https://github.com/godotengine/godot/blob/master/servers/rendering/renderer_rd/storage_rd/light_storage.cpp) and [SDFGI](https://github.com/godotengine/godot/blob/master/servers/rendering/renderer_rd/environment/gi.cpp). The game supplies viewport-specific selection and dusk settings.
- [Bevy Solari 0.17.3](https://github.com/bevyengine/bevy/blob/v0.17.3/crates/bevy_solari/src/realtime/restir_di.wgsl), MIT or Apache-2.0, informed reservoir confidence, reprojection and visibility checks. The GLSL experiment uses a fresh weighted proposal from all 256 fragments and four current-frame neighbors. It keeps temporal history separate from the final spatial estimate. Target support can differ at silhouettes, so this approximate estimator can be biased.
- The [Falcor SVGF reprojection](https://github.com/NVIDIAGameWorks/Falcor/blob/master/Source/RenderPasses/SVGFPass/SVGFReproject.ps.slang) and [à trous filter](https://github.com/NVIDIAGameWorks/Falcor/blob/master/Source/RenderPasses/SVGFPass/SVGFAtrous.ps.slang) informed the moment history and edge-stopping passes. This is an independent implementation with a shorter adaptive history and two 3×3 passes. No Falcor or Bevy source files are bundled.

## Reproduction

Use unique labels in place of the examples. The tools save their ten views under `screenshots/islet` and report relative L2 errors against per-light visibility evaluated on matching rays.

```powershell
$env:GODOT = & ./tools/godot-path.ps1 -Console
python tools/capture.py --fixed-fps 60 --script res://tools/probe_kingdom_motion.gd -- single_new --single
python tools/capture.py --fixed-fps 60 --script res://tools/probe_kingdom_motion.gd -- reuse_new
python tools/capture.py --fixed-fps 60 --script res://tools/probe_kingdom_motion.gd -- filtered_new --denoise
```
