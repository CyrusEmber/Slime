# GodotOceanWaves

Source [2Retr0/GodotOceanWaves at a171446f81](https://github.com/2Retr0/GodotOceanWaves/tree/a171446f8174348895aaafc426576c26261058b9). See [LICENSE](LICENSE) for the MIT notice, copyright 2024 Ethan Truong.

Upstream credits the [OTFFT DIT Stockham Algorithm](http://wwwa.pikara.ne.jp/okojisan/otfft-en/stockham3.html) by Takuya Okahisa, used and modified under the [MIT license](http://wwwa.pikara.ne.jp/okojisan/otfft-en/download.html).

- The six compute shaders in `assets/shaders/compute/` and `assets/water/wave_cascade_parameters.gd` are from upstream. The filtering functions in `assets/shaders/spatial/filter.gdshaderinc` come from its `water.gdshader`.
- `assets/render_context.gd` resolves shader paths inside this folder, passes exact push constant lengths for Godot 4.7 and allows offline texture samples.
- `assets/water/wave_generator.gd` uses a separate read-only spectrum descriptor, matches the shaders' RGBA16F declaration and adds barriers between dependent dispatches. The spectrum, transforms and cascade scheduler are upstream.
- Slime adapts the clock, bindings and cascade initialization from upstream `assets/water/water.gd` in `scripts/environment/water_animate.gd`. The surface and height shaders adapt upstream displacement and normal sampling. The demo scenes, spray, audio, meshes and UI are excluded.
- The [opaque material comparison](../../openspec/changes/archive/2026-12-15-evaluate-spectral-water/ocean-material.md) used upstream `assets/water/mat_water.tres` and `assets/shaders/spatial/water.gdshader`. The game retains island shading and the upstream FFT generator.
- The separate lighting comparison uses the demo's [Evening Road 01 (Pure Sky)](https://polyhaven.com/a/evening_road_01_puresky) by Jarod Guest under [CC0](https://creativecommons.org/publicdomain/zero/1.0/). The demo sky stays outside the game assets.
