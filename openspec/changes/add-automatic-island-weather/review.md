# Automatic weather review

The [board comparison](../../../screenshots/review/20261221-005132-automatic-weather/) uses weather seed 532, a fixed 16:30 light sample and the same F5 camera pan in both passes. The first view faces the kingdom gate. Frame 16 cuts to the palm detail view. The player stays at spawn. Weather advances 2.5 seconds per video frame in ten substeps. This illustrates transitions at 60× speed. Walking to shelter and judging the warning at normal speed still need a playtest.

Board history returned v2 and v1 with 14 paired PNGs including the F3 panel. Each H.264 clip decoded to 96 frames at 24 fps. Seeking to seconds 1, 2 and 3 reproduced the matching frames from continuous decoding. Browser controls were not exercised.

| Weather seconds | Original | Automatic |
|---|---|---|
| 20 | Clear | Cloud 0.72, no precipitation |
| 40 | Clear | Light rain 0.18 |
| 80 | Clear | Rain 0.72, exposed wetness 1.0 |
| 140 | Clear | No rain, cloud 0.66 |
| 200 | Clear | Clear |

In a separate run starting at 23:00 with 60 simulation steps per second, the first drops arrived after 23.95 seconds. Rain crossed midnight and stopped at 125.35 seconds with reference wetness 0.99875. Both 30 and 120 fps returned the same sampled values and deadlines under different camera turns. Reversing the fixed beach and hero views consumed no choices. These timings describe this seed only.

Controlled checks covered two days of continuous clear or rainy weather, dry mist, thunderstorm recovery, and snow retained during cold clearing followed by thaw. A take replayed an automatic decision, manual interruption and return to automatic weather.

Full verification stopped at three model review errors involving reference fields and paths. The open-beach sound check also failed with automatic weather disabled. At its test position canopy distance was 4.48 m and surf volume was zero.
