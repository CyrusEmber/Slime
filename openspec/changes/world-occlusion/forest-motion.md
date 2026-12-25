# ForestHLOD integration and movement profile

## Shipped paths

Settlement generation uses ForestHLOD.attach_town. Each host shares a controller and maps local XZ to 16 m squares at every level. Original tree nodes keep the same contacts, layer masks and wind margins. Previews and headless construction retain their previous paths. Valley forest controllers precompute a second key for LOD0–1 when a quadrant contains 20 or more trees within a cell of 48 or more. LOD2 uses its quadrant. The last two levels retain parent grouping. Keep refined batches active even when all trees reach maximum detail.

## Integration runs

The board entry `性能调试/20261225-170843-森林正式接入` contains v1 before and v2 after. Both used the default 65,536-slot shader instance storage. No overflow occurred along these routes. This is a limited traversal check, not a peak memory test. Play seed 2485, weather seed 5821, sunset 14:00, Forward+ at 1920 × 1080, native occlusion, Balanced 30 m shadows. Fixed simulation step 60 Hz. After warm-up, pause gameplay, move the active camera and manually invoke each live controller's normal process method once per frame. The four wild paths follow [the valley benchmark](../../../tools/profile_forest_cells.gd). Two additional approaches move from 16% to 34% along the gate and court sight lines in [the town benchmark](../../../tools/profile_town_trees.gd).

Each route runs three 60-frame passes. Timings use the median of visit medians. Primitive and draw counts use the median of visit means. The first row averages the four wild routes only. Timing is subject to load differences across processes. The after run's higher render CPU on the summit and in the dense grove merits follow-up before inferring a consistent CPU benefit. Viewport render CPU, direct script wall time and GPU timings describe different work and should not be summed. HLOD updates in all routes include all loaded controllers, including those outside the view.

| Route | Render CPU ms | GPU ms | Calls | Visible primitives | Shadow primitives | Forest ms | Forest P95 ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Wild mean | 2.783 → 3.345 | 14.805 → 14.014 | 1054 → 1108 | 5049381 → 4513145 | 1372410 → 1041470 | 1.116 → 1.222 | 1.373 → 1.462 |
| Dense | 4.246 → 4.969 | 19.253 → 17.835 | 1613 → 1692 | 8405641 → 7378759 | 1976968 → 1142404 | 1.071 → 1.204 | 1.303 → 1.370 |
| Edge | 1.662 → 1.685 | 14.528 → 14.463 | 332 → 417 | 1937548 → 1925563 | 1295197 → 1185168 | 1.103 → 1.222 | 1.321 → 1.480 |
| Summit | 3.088 → 4.591 | 13.016 → 11.742 | 1506 → 1544 | 6775350 → 5867010 | 437786 → 385630 | 1.113 → 1.187 | 1.360 → 1.438 |
| Road | 2.134 → 2.133 | 12.423 → 12.014 | 767 → 780 | 3078986 → 2881247 | 1779689 → 1452679 | 1.177 → 1.275 | 1.509 → 1.559 |
| Gate | 1.732 → 1.641 | 7.830 → 6.544 | 532 → 559 | 1971268 → 1399017 | 1902704 → 932732 | 1.079 → 1.028 | 1.319 → 1.357 |
| Court | 1.156 → 1.160 | 6.268 → 5.223 | 243 → 238 | 1512149 → 966554 | 1842307 → 647604 | 1.060 → 0.716 | 1.342 → 1.276 |

## CPU breakdown

A separate temporary copy of the live controller received timers around camera setup, the scan up to each actual transition, assignment including allocation, and dirty batch flush. Its fields and active batches were transferred from the live controllers. Six 60-frame passes per route. Arithmetic mean of per-frame microseconds over the four wild routes. The inclusive 1.100 ms and the 1.222 ms uninstrumented reading above are separate runs with different summary statistics. The residual contains dispatch, bookkeeping, timer calls and other unmeasured work. No profiling hooks were added to gameplay.

| Stage | µs per frame |
| --- | ---: |
| Camera transforms, projection and cached-view check | 96.0 |
| Tree projection, hysteresis and selection | 817.3 |
| Slot changes excluding batch creation | 35.9 |
| Creating batches | 7.3 |
| Visibility, instance counts and bounds | 29.9 |
| Residual including instrumentation | 113.7 |
| Total | 1,100.1 |

Across 44 controllers and 1,458 trees, the mean frame changes 0.994 trees and flushes 3.44 batches with 29.17 active poses. The first pass averages 1.266 ms versus 1.067 ms for subsequent passes. On the first pass 0.508 new batches are created per frame. This falls to zero on repeat passes.

## Isolated scan experiment

Replay the same previous levels and projected camera data with four scan variants in rotated order three times per frame. These loops omit buffer updates. Counts below are in microseconds for all controllers. The abbreviated transform and depth loops include a dummy comparison and a counter. Differences between those loops are approximate, not exclusive profiler measurements.

| Route | Current scan | Transform only | Through pixel projection | Cached low/high bounds |
| --- | ---: | ---: | ---: | ---: |
| dense | 788.9 | 177.9 | 395.9 | 557.1 |
| edge | 739.3 | 158.7 | 355.8 | 495.1 |
| summit | 755.1 | 151.1 | 374.1 | 516.9 |
| road | 766.7 | 164.2 | 392.6 | 537.4 |
| gate | 748.2 | 171.6 | 381.5 | 527.8 |
| court | 688.2 | 149.0 | 330.8 | 461.2 |

First candidate for a separate optimization is to precompute the inclusive lower and upper limits for each current level as PackedFloat64Array values. Use negative and positive infinity at the two open ends, keep the initialization path for level -1, and call the same level_for when outside the band. The wild scan fell from 762.5 to 526.6 µs. All 524,880 individual level choices across six routes matched on replay. This is a microbenchmark, not an integrated frame-time gain. For larger worlds, consider a conservative whole-cell check for already distant trees before testing native code. Do not skip offscreen casters merely because the camera does not see them.

## Raw data

### Before

```text
INFO (1920, 1080) forward_plus distance=30.0 mode=1 split=0.27000001072884 fade=0.80000001192093
INFO Forests 39 trees 1406 buffer 65536
DATA dense 0 base moving 4.258 19.342 1616.08 8355343 1886454 1.171 1.389
DATA dense 1 base moving 4.023 19.253 1612.53 8405641 1976968 1.071 1.291
DATA dense 2 base moving 4.246 19.183 1612.53 8405641 1976968 1.041 1.303
DATA edge 0 base moving 1.662 14.707 331.20 1958491 1297929 1.126 1.636
DATA edge 1 base moving 1.755 14.528 331.50 1937548 1295197 1.084 1.321
DATA edge 2 base moving 1.462 14.504 331.50 1937548 1295197 1.103 1.274
DATA summit 0 base moving 4.113 12.977 1506.07 6697810 427010 1.140 1.577
DATA summit 1 base moving 2.766 13.080 1524.02 7117992 437786 0.860 1.292
DATA summit 2 base moving 3.088 13.016 1496.92 6775350 437786 1.113 1.360
DATA road 0 base moving 2.623 12.662 770.22 3048540 1769596 1.297 1.642
DATA road 1 base moving 2.134 12.423 766.53 3078988 1779689 1.177 1.509
DATA road 2 base moving 1.979 12.375 766.48 3078986 1779689 1.154 1.419
DATA gate 0 base moving 1.732 7.830 530.77 1971168 1902704 1.079 1.328
DATA gate 1 base moving 1.737 7.845 531.52 1971268 1902704 1.075 1.319
DATA gate 2 base moving 1.540 7.807 532.12 1971810 1902704 1.090 1.250
DATA court 0 base moving 1.247 6.268 242.98 1512149 1842307 0.900 1.394
DATA court 1 base moving 1.156 6.616 242.98 1512149 1842307 1.060 1.342
DATA court 2 base moving 1.149 6.204 242.98 1512149 1842307 1.088 1.341
```

### After

```text
INFO (1920, 1080) forward_plus distance=30.0 mode=1 split=0.27000001072884 fade=0.80000001192093
INFO Forests 44 trees 1458 buffer 65536
DATA dense 0 base moving 4.651 18.724 1683.27 7354393 1123706 1.271 1.548
DATA dense 1 base moving 5.042 17.835 1691.62 7378759 1142404 1.204 1.370
DATA dense 2 base moving 4.969 16.801 1691.62 7378759 1142404 1.175 1.365
DATA edge 0 base moving 1.975 14.496 418.23 1946507 1187563 1.207 1.604
DATA edge 1 base moving 1.685 14.409 416.50 1925563 1185168 1.222 1.480
DATA edge 2 base moving 1.613 14.463 416.50 1925563 1185168 1.252 1.425
DATA summit 0 base moving 5.693 11.713 1543.72 5788938 379564 1.285 1.628
DATA summit 1 base moving 4.591 11.979 1564.73 6209601 385630 1.091 1.345
DATA summit 2 base moving 4.524 11.742 1537.67 5867010 385630 1.187 1.438
DATA road 0 base moving 2.275 12.035 783.85 2850801 1442586 1.353 1.767
DATA road 1 base moving 2.133 12.014 780.37 2881250 1452679 1.275 1.556
DATA road 2 base moving 1.957 11.853 780.32 2881247 1452679 1.173 1.559
DATA gate 0 base moving 1.256 6.540 554.18 1389213 923137 0.567 0.923
DATA gate 1 base moving 1.641 6.544 558.62 1399017 932732 1.028 1.357
DATA gate 2 base moving 1.794 6.620 559.32 1400274 932732 1.046 1.497
DATA court 0 base moving 1.216 5.241 238.72 946388 628709 0.788 1.320
DATA court 1 base moving 1.036 5.223 238.47 966554 647604 0.537 1.239
DATA court 2 base moving 1.160 5.181 238.47 966554 647604 0.716 1.276
```

### Timed sections

Kind 0 is valley, 1 is settlement. The total is common to both rows of a pass. The new batch timer is included in moves.

```text
INFO (1920, 1080) forward_plus distance=30.0 mode=1 split=0.27000001072884 fade=0.80000001192093
INFO Forests 44 trees 1458 buffer 65536
COLUMNS view cycle kind total_us camera scan moves_incl_new new flush switches new_batches changed_cells dirty_batches poses
DATA dense 0 0 1245.23333333333 90.7000 838.3500 88.5833 52.2333 18.9667 0.6333 0.5333 0.5833 2.2000 4.5000
DATA dense 0 1 1245.23333333333 25.3167 44.5667 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA dense 1 0 1098.38333333333 81.1667 818.9000 9.6833 0.0000 6.7167 0.2000 0.0000 0.2000 0.7333 1.4000
DATA dense 1 1 1098.38333333333 22.1167 37.9833 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA dense 2 0 984.766666666667 66.2333 744.9833 9.2333 0.0000 7.1667 0.2000 0.0000 0.2000 0.7333 1.4000
DATA dense 2 1 984.766666666667 19.6333 35.3333 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA dense 3 0 1039.51666666667 67.5667 796.0833 8.5333 0.0000 6.0500 0.2000 0.0000 0.2000 0.7333 1.4000
DATA dense 3 1 1039.51666666667 19.4333 36.2667 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA dense 4 0 1017.88333333333 68.0833 770.6667 10.0167 0.0000 6.4333 0.2000 0.0000 0.2000 0.7333 1.4000
DATA dense 4 1 1017.88333333333 19.5833 34.7667 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA dense 5 0 980.716666666667 66.4167 739.0000 9.5833 0.0000 7.4333 0.2000 0.0000 0.2000 0.7333 1.4000
DATA dense 5 1 980.716666666667 20.8167 33.6000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA edge 0 0 1178.43333333333 79.3833 815.1667 68.4500 27.0500 27.1000 0.9000 0.3333 0.8167 3.3333 8.7000
DATA edge 0 1 1178.43333333333 22.8500 37.4833 2.3167 1.7000 0.2500 0.0167 0.0167 0.0167 0.0333 0.0667
DATA edge 1 0 1147.1 78.8000 857.0833 16.3333 0.0000 13.4333 0.4333 0.0000 0.4000 1.5333 3.4000
DATA edge 1 1 1147.1 21.4667 40.0667 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA edge 2 0 1003.58333333333 62.3500 758.1167 13.9833 0.0000 11.3000 0.4333 0.0000 0.4000 1.5333 3.4000
DATA edge 2 1 1003.58333333333 20.7500 36.4000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA edge 3 0 948.65 63.3500 701.7000 14.8333 0.0000 11.6833 0.4333 0.0000 0.4000 1.5333 3.4000
DATA edge 3 1 948.65 22.1333 34.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA edge 4 0 1057.21666666667 78.1000 765.8833 18.1667 0.0000 12.7167 0.4333 0.0000 0.4000 1.5333 3.4000
DATA edge 4 1 1057.21666666667 24.3000 39.8500 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA edge 5 0 1017.01666666667 68.1667 748.0000 17.4667 0.0000 12.2500 0.4333 0.0000 0.4000 1.5333 3.4000
DATA edge 5 1 1017.01666666667 25.2667 36.5167 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA summit 0 0 1250.18333333333 79.9833 803.1000 117.0167 37.9833 60.3500 2.1500 0.4667 1.9667 6.8667 58.8833
DATA summit 0 1 1250.18333333333 26.6000 35.5333 1.5333 1.2333 0.2333 0.0167 0.0167 0.0167 0.0333 0.0167
DATA summit 1 0 1106.48333333333 72.3167 822.8500 20.2167 0.0000 18.6167 0.6500 0.0000 0.5833 2.2333 19.9500
DATA summit 1 1 1106.48333333333 24.0000 35.7667 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA summit 2 0 934.683333333333 61.8167 687.4333 18.2833 0.0000 16.7000 0.6500 0.0000 0.5833 2.2333 19.9500
DATA summit 2 1 934.683333333333 22.1833 31.7833 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA summit 3 0 913.25 56.9000 680.0500 19.9167 0.0000 17.4000 0.6500 0.0000 0.5833 2.2333 19.9500
DATA summit 3 1 913.25 19.6833 29.6000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA summit 4 0 961.316666666667 60.4167 715.8833 18.9833 0.0000 17.3500 0.6500 0.0000 0.5833 2.2333 19.9500
DATA summit 4 1 961.316666666667 21.1333 32.4333 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA summit 5 0 990.433333333333 62.0167 729.2167 19.8500 0.0000 18.4333 0.6500 0.0000 0.5833 2.2333 19.9500
DATA summit 5 1 990.433333333333 21.3167 36.1833 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA road 0 0 1390.78333333333 90.4667 822.3500 174.7500 50.9667 95.7167 2.9667 0.6333 2.4833 10.3000 98.5667
DATA road 0 1 1390.78333333333 28.3333 39.1167 3.4667 3.0500 0.3167 0.0167 0.0333 0.0167 0.0667 0.0333
DATA road 1 0 1249.06666666667 79.2500 837.9667 71.1500 0.0000 66.9833 2.1333 0.0000 1.7667 7.3667 81.0833
DATA road 1 1 1249.06666666667 28.1000 41.0333 0.3333 0.0000 0.4000 0.0167 0.0000 0.0167 0.0667 0.0333
DATA road 2 0 1217.25 81.9833 766.4167 89.7500 0.0000 75.5333 2.1333 0.0000 1.7667 7.3667 81.0833
DATA road 2 1 1217.25 29.3833 37.7500 0.4000 0.0000 0.4667 0.0167 0.0000 0.0167 0.0667 0.0333
DATA road 3 0 1405.8 89.4167 975.4667 70.2333 0.0000 68.1167 2.1333 0.0000 1.7667 7.3667 81.0833
DATA road 3 1 1405.8 25.2333 43.1500 0.4833 0.0000 0.5000 0.0167 0.0000 0.0167 0.0667 0.0333
DATA road 4 0 1087.93333333333 69.3167 740.9333 57.2000 0.0000 53.5833 2.1333 0.0000 1.7667 7.3667 81.0833
DATA road 4 1 1087.93333333333 22.5000 34.3500 0.3333 0.0000 0.4000 0.0167 0.0000 0.0167 0.0667 0.0333
DATA road 5 0 1176.51666666667 74.4000 799.5167 65.2667 0.0000 63.7000 2.1333 0.0000 1.7667 7.3667 81.0833
DATA road 5 1 1176.51666666667 23.9833 36.7667 0.3500 0.0000 0.4167 0.0167 0.0000 0.0167 0.0667 0.0333
DATA gate 0 0 1074.56666666667 70.5333 807.6167 9.3167 0.0000 8.9333 0.2500 0.0000 0.2500 0.8667 10.2667
DATA gate 0 1 1074.56666666667 21.5000 39.5333 4.1833 0.0000 3.2500 0.0833 0.0000 0.0667 0.3333 0.2333
DATA gate 1 0 667.55 45.1667 504.1333 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA gate 1 1 667.55 17.9167 26.0833 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA gate 2 0 603.683333333333 40.0000 457.0667 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA gate 2 1 603.683333333333 15.4000 23.7667 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA gate 3 0 660.9 45.1333 498.9667 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA gate 3 1 660.9 16.3167 27.0667 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA gate 4 0 684.533333333333 46.1833 516.1667 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA gate 4 1 684.533333333333 16.4333 26.1500 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA gate 5 0 662.866666666667 45.2333 501.1833 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA gate 5 1 662.866666666667 16.3000 25.2500 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA court 0 0 799.333333333333 54.0667 598.8167 3.4333 0.0000 2.5333 0.0667 0.0000 0.0667 0.2333 2.3167
DATA court 0 1 799.333333333333 19.5500 28.0333 3.7167 1.9500 1.6000 0.0333 0.0333 0.0333 0.1333 0.1000
DATA court 1 0 840.016666666667 58.4333 640.7000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA court 1 1 840.016666666667 17.9000 30.3500 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA court 2 0 721.283333333333 48.1833 551.3333 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA court 2 1 721.283333333333 16.0500 28.7833 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA court 3 0 755.7 53.9833 570.0333 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA court 3 1 755.7 18.1500 28.9500 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA court 4 0 1072.5 75.0500 827.1333 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA court 4 1 1072.5 21.4167 38.2167 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA court 5 0 1059.06666666667 73.8667 804.5500 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
DATA court 5 1 1059.06666666667 23.9833 37.7000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000 0.0000
```
