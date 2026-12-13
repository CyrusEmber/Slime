# Trial 4 — Direct sunlight

Pending playtest. Compare `opt3_d` with `opt4_d` at the [trial 1](trial-1.md) sunset camera and phase sequence. The local `water.html` also includes a swimming pan and a rainy pass. The rainy pass switches weather with the field paused to isolate lighting. The separate rainy reef view includes drops.

## Model

The [custom light function](https://docs.godotengine.org/en/stable/tutorials/shaders/shader_reference/spatial_shader.html#light-built-ins) replaces direct lighting. It uses the existing key, shadow attenuation, resolved normal and water Fresnel. The planar mirror and its fallback still supply the environment. Local lights use GGX. In a separate capture with direct specular disabled, Lambert matched the original diffuse response. The earlier Burley version in `opt4_c` reduced off-path luma by about seven levels.

The two controls are angular spread and peak scale. Approximate the [solar disc](https://docs.godotengine.org/en/stable/classes/class_light3d.html#class-light3d-property-light-angular-distance) by a Gaussian in half-vector slope space. For angular radius r in radians, the disc contributes r²/16 per axis before grazing stretch. Add a soft halo and a slope floor for waves below the spectrum. Split unresolved slope variance equally between axes. Rain increases the spread. As spread increases, the peak falls in proportion to the inverse area. The scale is tuned for the existing exposure. This is an approximation without a calibrated solar radiance. No new pass or texture is required.

## Matched results

Measure the PNG at phase 1.75 in x 160–839, y 185–709. Near-white pixels have all channels at least 235 and use eight-neighbour connectivity. Among pixels with red at least 235, count warm ones where red exceeds blue by at least 45. At y 240–699 average display luma over x 491–499. Count interior gaps of at least four rows between groups above 185. Use the [trial 1](trial-1.md) luma weights and distant region.

| Measurement | Trial 3 | Trial 4 |
|---|---:|---:|
| Largest near-white area, px | 20,405 | 453 |
| Total near-white area, px | 33,479 | 469 |
| Warm pixels / share of bright reds | 19,317 / 29% | 9,184 / 67% |
| Sunset gaps, still / median across 41 samples | 1 / 1 | 12 / 10 |
| Rain gaps, still / median | 1 / 3 | 10 / 5 |
| Rain near-white area, px | 31,856 | 0 |
| Off-path median luma, trial 1 still region | 113.97 | 113.29 |
| Distant change P99 per 50 ms | 35.00 | 34.35 |
| Sun path change P99, sunset / swimming / rain | 82.98 / 99.79 / 97.12 | 106.58 / 113.69 / 57.55 |
| Largest sunset path mean change | 5.86 | 3.90 |
| 35° mirror off / auto / on, ms | 5.29 / 9.10 / 9.02 | 5.14 / 8.83 / 9.01 |
| 50° mirror off / auto / on, ms | 4.60 / 5.15 / 8.04 | 5.64 / 5.86 / 9.19 |

Motion uses x 300–719, y 185–709 for the path. Individual glints change faster in clear weather. No sample in either set contained a pixel above 220 with all eight neighbours below 160. This cannot rule out shimmer between samples. Changing the mirror from on to off moved the horizontal centroid weighted by luma above 175 from 496.8 to 498.9 px. Only one path was visible.

For the shadow check, look along the horizontal sun heading with a downward component of 0.15 from 36 m opposite the heading at 0.65 m above water. Enabling key shadows reduced P95 luma in x 550–709, y 270–309 from 200.9 to 136.2. The sunlit control at y 420–459 stayed at 240.2.

Weather and five focused water checks passed. The mirror gate, cruise and release passed. The stern crest reached 22.18 mm by tick 93 in the current workspace. The earlier release miss was in a different gameplay build. This shader trial made no physics changes. Beach and rock spans remained 0.11946 m. Reef depth span and foam contrast were 0.2896 and 0.1964. Both island rounds missed the same 20 reference targets. No thresholds changed.
