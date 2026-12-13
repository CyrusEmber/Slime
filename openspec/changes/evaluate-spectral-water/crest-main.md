# Crest bow trial

Player review pending. Compare `crest_b` with [crest_a](crest-wake.md) in `screenshots/islet/crest_b/water.html`. The left view uses the original radial push with Crest detail. The right view uses the [two-band adapter](../../../addons/crest_dynamic_waves/README.md). The bow replaces the radial source. The existing current still carries the trailing flow and braking response. A combined surface drives the mesh, rim and visual support. Spray and rotation use their existing rules, so the changed rim can still affect the sheet shape.

## Matched review

Run `tools/probe_wake.gd` in Forward+ at 1280 × 720, 4× MSAA, fixed 60 Hz with fresh labels and modes `cruise`, `dense`, `release` and `coast`. Use `SLIME_LEGACY_BOW=1` for the previous trial. Leave both legacy flags unset for this trial. The comparison includes 40, 60 and 60 paired frames from the first three modes, sampled every 50 ms.

The rim peak uses the maximum raw height from the contact scan. Crest bow alone measures nine raw heights from the front contact radius out to another 0.5 m. The flank peak is the absolute packed displacement along the 33-point cut one metre behind the body. All values are in millimetres.

| Run | Rim peak before / after | Crest bow peak | Flank peak before / after |
|---|---:|---:|---:|
| Cruise | 99.70 / 61.29 | 26.25 | 54.89 / 46.44 |
| Dense | 69.63 / 40.31 | 25.72 | 37.04 / 48.99 |
| Release | 65.33 / 39.64 | 22.23 | 31.58 / 42.63 |

The leading arc becomes softer, particularly in deep immersion. At release tick 93, half a second after letting go, the first cell behind the contact rose from 22.17 to 49.36 mm. In the separate coast test, the largest outgoing peak at tick 150 moved from 3.56 m and 18.18 mm to 3.16 m and 14.68 mm relative to the probe anchor. At tick 360 both runs had zero area above 5 mm.

## Checks

Cruise, dense, release, coast, roll and spin passed. With the old bow restored, the isolated bow remained zero and the cruise rim peak returned to 99.70 mm. In a separate eight-second circle at 2.2 m/s and 0.48 m radius the sampled bow magnitude peaked at 81.73 mm, fell to 12.31 mm two seconds after stopping and cleared on a full window shift.

The wave textures use 1 MiB total, an increase of 0.5 MiB. The pass reuses the predictor texture and adds no dispatch or gameplay readback. Active GPU time was not isolated. The same 20 island targets missed in both rounds. Weather, water waves, ripples, splash, water entry and buoyancy passed. No thresholds or resolution changed.
