# Island lighting review

The board entry [20261221-001525-island-day-night](../../../screenshots/review/20261221-001525-island-day-night/) contains 42 matching 4K views. The F5 camera pans at 24 fps for 96 frames. v1 keeps the original lighting. v2 motion.mp4 sweeps one day from 18:00 while normal.mp4 uses the live clock. The player stays at spawn. A night return trip still needs a playtest.

Board history returned v2 and v1 with matching image dimensions. Both video timelines and the normal-speed take decoded to four seconds. Seeking to seconds 1, 2 and 3 reproduced the sequential frames. Browser controls were not exercised.

At 30 and 120 fixed fps the clock advanced one island minute per simulated second. Reversing hero and beach gave the same midnight key direction and energy (0.405). The fixed shot tool reported hour 0 after 0.5 seconds of weather warmup.

## Measurements

Mean Rec. 709 luma on 8-bit RGB after resizing coast_hero to 1280 × 720. The water and sand patches start at (670, 30) and (670, 175), each 85 × 35 pixels. Ideal level-ground lengths use the cotangent of key elevation per metre of vertical height. Tree canopies and slopes change visible lengths.

| View | Mean | Water | Sand | Shadow m/m |
|---|---:|---:|---:|---:|
| Original sunset | 140.8 | 144.9 | 123.9 | 4.01 |
| 07:00 | 136.8 | 142.8 | 138.6 | 3.11 |
| 12:00 | 212.0 | 218.3 | 207.2 | 0.45 |
| 18:00 | 141.8 | 144.5 | 124.1 | 4.01 |
| 00:00 | 88.6 | 103.9 | 91.3 | 1.00 |

The fixed sunset sand patches measured 157.8 lit and 109.3 shaded versus 154.9 and 109.6 before. Check bright noon sand and midnight route readability in play.

One GPU capture crashed in Crest's sky panorama readback while switching to rain. Repeating the capture succeeded. Three further noon-to-rainy-midnight cycles passed on the GPU with shadows disabled. The cause remains unconfirmed.
