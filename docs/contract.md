# Style contract and metric targets

> Single source of truth for "done" on visual work.
> Rules from `plan-diorama.md` §0 and §6.3 — supersedes those sections.

## Five rules (all must hold)

| # | Rule | How checked |
|---|---|---|
| 1 | Shore has clean contour; stones have readable planes at play distance | Inspect `hero` + `beach` shots |
| 2 | Terrain colour follows height and slope, not noise | Inspect unlit terrain shot |
| 3 | Warm key from low sun, cool sky fill; shadows soft and blue-shifted | `shadow_hue_deg` 190–260 |
| 4 | Water depth-tinted in three steps, foam line at shore | `water_depth_span` > 0.10, `foam_contrast` > 0.06 |
| 5 | Grass patches leave open sand between them | Inspect `grass_detail` shot |

Tone reference: 04/08 "Dawn" — pink-cream sand, teal water going deep blue, olive grass tufts, warm key, no sun disc, no hard black.

## Metric targets (`measure_islet.py`)

| Key | Target | Rule |
|---|---|---|
| `luma_p50` | 0.42–0.62 | overall exposure |
| `clip_high` | < 0.005 | no blown clouds or sand |
| `clip_low` | < 0.02 | no crushed shadow |
| `saturation_mean` | 0.30–0.45 | pastel, not neon |
| `shadow_hue_deg` | 190–260 | blue-shifted shadow |
| `unique_colors_5bit` | < 3000 | limited palette |
| `top8_hue_share` | > 0.65 | palette discipline |
| `edge_density` | 0.04–0.10 | faceted, not noisy |
| `green_share` | 0.20–0.40 | grass not the whole frame |
| `sand_share` | 0.20–0.45 | beach present |
| `blue_share` | 0.10–0.30 | water present |
| `water_depth_span` | > 0.10 | depth tint works |
| `foam_contrast` | > 0.06 | foam line exists |
| `frame_ms` | < 12.0 | perf |
| `draw_calls` | < 120 | batching held |
| `primitives` | < 900 k | budget |

## Reference-delta targets (with `--reference ref.png`)

| Key | Target |
|---|---|
| `delta_luma` | < 0.10 |
| `delta_hue_hist` | < 0.35 |
| `delta_sat` | < 0.08 |
| `delta_edge` | < 0.03 |

`delta_*` are proxies; the eye is still the judge.

## Round report format (no adjectives)

```
ROUND <n>
file: <data file>
changed: <param> <old> -> <new>
before: luma_p50 X  clip_high X  <other relevant key> X
after:  luma_p50 X  clip_high X  <other relevant key> X
verdict: keep | revert | continue
```
