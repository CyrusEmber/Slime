# Trial 1 — Reflection and transmission

Pending playtest. Compare `opt1_base` and `opt1_b` in `screenshots/islet`. The candidate keeps the current waves, direct sunlight, colour presets, foam and mirror resolution. It removes the extra sky reflection on the clear surface, uses the two Fresnel polarizations and narrows the five-sample filter for resolved water. A stronger filter reduction in `opt1_c_sunset` made the reflections look stepped.

## Matched sunset

Run `tools/probe_wake.gd` at 60 Hz in `sunset` mode. Both views use 1280×720, eye (6.5351, 0.65, −2.5086), direction (0.9500, −0.1386, −0.2799), 25° vertical FOV and phases 1.75 to 3.75 in 0.05 s increments. The low camera is a diagnostic view. The regular island shots retain all project targets.

| Measurement | Original | Candidate |
|---|---:|---:|
| Water luma P10 / median, 0–255 | 108.8 / 127.0 | 96.7 / 113.4 |
| Median local edge contrast, 0–255 | 41.59 | 44.73 |
| Median 10–90% transition, px | 2.46 | 2.47 |
| Shore rock transition at 35°, px | 9.08 | 9.09 |
| Distant pixel change P99 per sample | 31.2 | 36.4 |
| Maximum change of distant mean luma per sample | 0.79 | 0.83 |
| Reef depth span / foam contrast | 0.2952 / 0.1955 | 0.2963 / 0.1958 |
| 35° mirror off / auto / on, ms | 1.54 / 3.05 / 3.07 | 1.52 / 3.12 / 3.11 |
| 50° mirror off / auto / on, ms | 1.49 / 1.43 / 3.01 | 1.43 / 1.52 / 2.87 |

Use display RGB weighted by (0.2126, 0.7152, 0.0722). Sample the first PNG outside the sun path at x 750–1189, y 300–679. Locate baseline vertical transitions exceeding 30 levels over two pixels. In each 11-pixel window require the first and last three samples to span under nine levels each, with their means over 35 apart. Measure the same 134 windows in both images, interpolating the first 10% and 90% crossings. The shore check uses x 460, y 398–417 of `35_auto.png`. For distant motion use absolute differences between successive JPEG samples at x 750–1189, y 190–239. This includes wave motion and compression.

## Review

The gain is contrast. Measured edges did not narrow. Watch the distant reflection for increased shimmer and check the partly submerged slime against the warm light. The center of the direct sun path still clips. The separate pan replay used a temporary probe with a 0.90-density swim and a 0.144 radian sweep over two seconds.

The five water checks, planar gate, cruise and release passed. The beach and rock sample spans remained 0.1195 m. The release still lifted the visible rim by 4.28 px. Rain and underwater views were inspected. Both standard rounds missed the same 20 shot targets across saturation, shadow hue, edge density, palette coverage and reference deltas. No target was relaxed. Keep the round pending.
