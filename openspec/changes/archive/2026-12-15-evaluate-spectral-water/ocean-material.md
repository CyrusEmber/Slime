# Direct material and lighting comparison

The player chose the island material with FFT waves. The opaque material was removed after comparison. This is an independent material comparison requested after the FFT trial. The baseline is `opt6_c` and the candidate is `opt7_a`. Both use the same waves, 1280 × 720 review camera, 4× MSAA and island weather. The candidate tested the GodotOceanWaves material and light function; that addon was removed in `81018f0`, so read it with `git show 81018f0^:addons/godot_ocean_waves/README.md`. It used the original roughness 0.65 and normal strength 1.0. The opaque surface skips the island planar pass and hides submerged geometry from above. It also culls the underside. The shader applies light color to diffuse lighting only.

The fourth tab in the local `water.html` isolates environment lighting. It compares the new material in island lighting with the same material under the demo panorama, white directional sun, ACES and demo color adjustments. The sky and sun were yawed together to keep the camera fixed. This preview excludes island post-processing and keeps the island geometry. The actual game keeps island lighting and weather.

| Measurement | Island material | Ocean material | Ocean material and demo lighting |
|---|---:|---:|---:|
| Bright warm pixels | 12091 | 0 | 0 |
| Median luma | 69.53 | 123.56 | 112.72 |

Use the first PNG at phase 1.75 and the [trial 4](../2026-12-16-refine-water-optics/trial-4.md) window and warm-pixel definition. The island reef depth span fell from 0.302 to 0.072 against a minimum of 0.10. The foam contrast metric rose from 0.194 to 0.428. The number of missed island reference targets went from 20 to 24 with eight new misses, including blue share and median luma at all three cameras. Thresholds are unchanged.

The six focused checks passed. GPU captures cover normal play, sunset, horizon, swimming, dense contact, entry, release, cruise, rain and underwater views. The original material passed its planar gate test. The ocean material uses environment reflections. No performance conclusion from the planar probe applies to it.

## Selected material

The `opt8_a` run restored the island material with the existing clarity of 0.885 m and unchanged FFT settings. The reef depth span returned to 0.302 and foam contrast to 0.194. The same 20 reference metrics missed as in `opt6_c`. Matched shots show the reef bed and submerged slime again. The local comparison page includes the reef still, swimming and rain. All six focused checks passed. Extra captures were stopped after the gameplay start view because of GPU contention. The earlier underwater and planar checks were not repeated in this run.
