# Native Crest gameplay trial

Player review pending. The F5 path uses [Crest-Godot 0.1.3](../../../addons/crest/SLIME.md), with its own FFT, depth cache, surface, reflection, foam, sphere input, dynamic waves and underwater overlay. The game still controls character motion, floating height, lighting and island generation. No island ripple, spray or secondary water surface is instantiated. The native contact is a sphere and cannot reproduce the deforming skin's spin response, rolling film or separate airborne beads. Driftwood and rain do not drive this trial.

The first pass with unit FFT weight overwhelmed the small island. The trial uses native wind 12 km/h, FFT weight 0.018 and chop 0.5. The sphere weight is 4. The native shoreline foam was initially opaque over the shallows. A 0.18 m maximum shore depth and 0.35 strength reveal the submerged stones. Above 0.25 m the camera uses Crest's above-water option to avoid dark folded triangles. Refraction strength is 0.10.

## Matched gameplay

Run `tools/probe_crest.gd` with a fresh label per track at 60 fixed ticks per second in Forward+. Compare `SLIME_ISLAND_WATER=1` with the default. The local `screenshots/islet/crest_native/water.html` pairs 60 frames per track at 1280 × 720 and 50 ms spacing. Movement starts at tick 46 and releases at 108. The standard swim uses the playable form. Cruise and shore use its low-density control. All sampled centre positions agreed between versions. Dispatch counts include settling before recording.

| Run | Forward travel (m) | FFT updates | Sphere updates | Mean luma before / after |
|---|---:|---:|---:|---:|
| Cruise | 2.982 | 201 | 170 | 65.10 / 108.32 |
| Swim | 2.858 | 201 | 170 | 58.65 / 108.17 |
| Shore | 2.210 | 201 | 167 | 100.36 / 122.88 |

Luma uses 8-bit RGB weights 0.2126, 0.7152 and 0.0722 over x 280–999 and y 180–539 on tick 105. The native shot is lighter, with a visible entry ring and a finer wake. The prominent warm reflection and raised bow are weaker. Performance under sustained play has not been benchmarked.

The separate PCG preview still uses island water. Its three comparison views had the same 20 reference misses as crest_b. Six focused gameplay checks passed on the headless fallback. Native verification used the rendered play scene, including replacement of the initial player by the swim body.
