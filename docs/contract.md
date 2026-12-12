# Style contract

> Single source of truth for "done" on visual work.

## Five rules (all must hold)

| # | Rule | How checked |
|---|---|---|
| 1 | Shore has clean contour; stones have readable planes at play distance | Inspect `hero` + `beach` shots |
| 2 | Terrain colour follows height and slope, not noise | Inspect unlit terrain shot |
| 3 | Warm key from low sun, cool sky fill; shadows soft and blue-shifted | Measure `shadow_hue_deg` |
| 4 | Water depth-tinted in three steps, foam line at shore | Measure `water_depth_span` and `foam_contrast` in the reef shot |
| 5 | Grass patches leave open sand between them | Inspect `grass_detail` shot |

Tone reference: 04/08 "Dawn" — pink-cream sand, teal water going deep blue, olive grass tufts, warm key, no sun disc, no hard black.

## Metric targets

Numeric targets live in `data/metric_targets.json`. `python tools/round.py` reads them and prints `PASS`/`FAIL` per key after every capture. The eye is still the judge; the numbers are the floor.

Reference-delta keys (`delta_luma`, `delta_hue_hist`, `delta_sat`, `delta_edge`) are in the `reference` section of that file and apply only when `--reference ref/ref.png` is passed to the measure step.

The round command applies reference bounds to each measured shot when using the reference. A missing required metric stops the round. Shadow hue is inapplicable when there are no colored shadow samples. A measured miss stays pending for review.

## Round report format (no adjectives)

```
ROUND <n>
file: <data file>
changed: <param> <old> -> <new>
before: luma_p50 X  clip_high X  <other relevant key> X
after:  luma_p50 X  clip_high X  <other relevant key> X
verdict: keep | revert | continue
```
