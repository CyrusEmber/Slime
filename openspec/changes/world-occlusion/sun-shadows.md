# Sun shadow P0 comparison

Run `./tools/profile-sun-shadows.ps1` using the custom project engine. Add `-Gallery screenshots/temporary/性能调试/<timestamp>-<label>` for captures. No change to runtime defaults.

## Conditions

RTX 3060 Ti, Vulkan Forward+, 1920 × 1080, native occlusion enabled, isolated Balanced default, play seed 2485, weather seed 5821, sunset preset at 14:00, fixed 60 Hz step. No changes to local lights or filtering. The camera follows the test positions in the building instancing experiment. Each view settles for 60 frames, then pauses the scene tree so moving geometry stays fixed across variants. Rendering continues. This measures steady-state viewport rendering, excluding gameplay, streaming and moving-camera performance.

Each process visits each mode twice per camera in forward and reverse order. Each visit settles for 20 frames then samples 40 frames. One process captured clips after timing each view and two repeated without captures. For each mode and camera use the second (reverse) pass in each process, then the median of three upper-middle CPU and GPU readings and mean counts. Mean below weights all four cameras equally. CPU and GPU are root viewport render timings (ms). Draws are whole-frame totals. Shadow draws and primitives come from the root viewport shadow counters. First-pass gate baselines reached 26.9 and 34.9 ms versus 7.3 and 7.2 on the return, so the first pass is warm-up throughout. Results are indicative, especially for small timing differences. All observations are included below.

- v1 base uses Balanced 30 m / two cascades. v2 off disables only directional shadow casting.
- v3 to v5 change range to 24, 18 and 12 m, keeping the first split at 8.1 m. Fading starts at 80% of range.
- v6 four uses the High cascade layout at 30 m with Balanced filtering. v7 one uses orthogonal shadow mapping at 30 m.
- v8 small splits 3,899 static wood and masonry pieces across 46 batches on Surface and Courtyard by local box dimensions after scale (longest side ≤0.60 m and shortest ≤0.15 m). This is a size heuristic, not a semantic classification. Keep their visible rendering but disable casting. Exclude joint-driven parts, paving, steps and lamps. Extra visible batches count toward the cost. v9 combo adds the 18 m range.
- The temporary gallery `性能调试/20261225-155121-太阳阴影P0` contains matched 000 gate, 008 street, 016 court and 024 bridge views. 015 and 023 are supplementary closer angles because a tree and roof occupy much of the street and court frames. The video contains short camera pushes through those views. Ignore the overlay during PNG readback.

## Interpretation

Keep 30 m / two cascades for now. The 18 m range cuts shadow calls by 39% but shows no consistent GPU win. At the bridge 12 m reduces GPU time by 0.65 ms and loses some railing shadows. Four cascades add 70% shadow primitives. One cascade reduces work and gives a small mean GPU improvement, but is slower at the bridge. Removing tiny casters adds 27 total draws because of the additional visible batches. The gate off GPU readings were 5.720, 11.299, 11.489 ms even in the return sweeps. With this unstable gate included the mean off GPU saving is only 0.22 ms, compared with 1.38 to 1.94 ms in the other views. Avoid inferring a universal frame-rate gain.

## Return sweep results

### Mean

| Mode | CPU ms | GPU ms | Draws | Shadow draws | Shadow primitives |
| --- | ---: | ---: | ---: | ---: | ---: |
| base | 1.629 | 6.866 | 442.4 | 198.3 | 1838210 |
| off | 1.484 | 6.650 | 244.2 | 0.0 | 0 |
| 24m | 1.654 | 6.942 | 412.6 | 168.4 | 1752395 |
| 18m | 1.575 | 7.002 | 364.2 | 120.0 | 1573813 |
| 12m | 1.530 | 6.880 | 337.9 | 93.8 | 1365025 |
| four | 1.770 | 7.130 | 522.6 | 278.4 | 3122982 |
| one | 1.703 | 6.633 | 404.9 | 160.8 | 1207426 |
| small | 1.770 | 6.976 | 469.4 | 195.5 | 1737226 |
| combo | 1.759 | 6.880 | 391.4 | 117.5 | 1496341 |

### Gate

| Mode | CPU ms | GPU ms | Draws | Shadow draws | Shadow primitives |
| --- | ---: | ---: | ---: | ---: | ---: |
| base | 1.926 | 7.294 | 504.0 | 209.0 | 1854728 |
| off | 1.865 | 11.299 | 295.0 | 0.0 | 0 |
| 24m | 1.861 | 7.400 | 470.0 | 175.0 | 1794372 |
| 18m | 1.763 | 7.456 | 399.7 | 104.7 | 1532352 |
| 12m | 1.815 | 7.562 | 366.0 | 71.0 | 1404844 |
| four | 2.074 | 7.656 | 576.7 | 281.7 | 3191036 |
| one | 2.138 | 7.167 | 473.0 | 178.0 | 1175408 |
| small | 2.225 | 7.585 | 537.0 | 205.0 | 1739776 |
| combo | 2.196 | 7.343 | 432.7 | 100.7 | 1448580 |

### Street

| Mode | CPU ms | GPU ms | Draws | Shadow draws | Shadow primitives |
| --- | ---: | ---: | ---: | ---: | ---: |
| base | 1.507 | 7.021 | 432.7 | 193.0 | 1941020 |
| off | 1.356 | 5.085 | 239.7 | 0.0 | 0 |
| 24m | 1.621 | 6.823 | 425.7 | 186.0 | 1885952 |
| 18m | 1.615 | 6.844 | 400.0 | 160.3 | 1730708 |
| 12m | 1.562 | 7.234 | 386.7 | 147.0 | 1693720 |
| four | 1.762 | 7.484 | 546.7 | 307.0 | 3556720 |
| one | 1.514 | 6.497 | 368.7 | 129.0 | 1125652 |
| small | 1.679 | 7.132 | 453.7 | 190.0 | 1837356 |
| combo | 1.697 | 7.312 | 421.0 | 157.3 | 1654220 |

### Court

| Mode | CPU ms | GPU ms | Draws | Shadow draws | Shadow primitives |
| --- | ---: | ---: | ---: | ---: | ---: |
| base | 1.386 | 5.778 | 278.0 | 163.0 | 1944624 |
| off | 1.225 | 4.394 | 115.0 | 0.0 | 0 |
| 24m | 1.241 | 5.880 | 277.0 | 162.0 | 1944208 |
| 18m | 1.213 | 5.904 | 263.0 | 148.0 | 1915540 |
| 12m | 1.277 | 6.004 | 235.0 | 120.0 | 1852816 |
| four | 1.410 | 6.008 | 368.0 | 253.0 | 3181164 |
| one | 1.306 | 5.383 | 237.0 | 122.0 | 1086388 |
| small | 1.306 | 5.741 | 294.0 | 162.0 | 1833336 |
| combo | 1.448 | 5.772 | 278.0 | 146.0 | 1804244 |

### Bridge

| Mode | CPU ms | GPU ms | Draws | Shadow draws | Shadow primitives |
| --- | ---: | ---: | ---: | ---: | ---: |
| base | 1.696 | 7.370 | 555.0 | 228.0 | 1612468 |
| off | 1.490 | 5.821 | 327.0 | 0.0 | 0 |
| 24m | 1.892 | 7.667 | 477.7 | 150.7 | 1385046 |
| 18m | 1.707 | 7.802 | 394.0 | 67.0 | 1116652 |
| 12m | 1.467 | 6.720 | 364.0 | 37.0 | 508720 |
| four | 1.834 | 7.370 | 599.0 | 272.0 | 2563006 |
| one | 1.854 | 7.486 | 541.0 | 214.0 | 1442254 |
| small | 1.872 | 7.445 | 593.0 | 225.0 | 1538436 |
| combo | 1.695 | 7.095 | 434.0 | 66.0 | 1078320 |

## Screenshot check

Fraction of pixels (%) with mean absolute RGB channel change of at least 16/255 against v1. Omit top left 385 × 285 and bottom left 310 × 110 for HUD. These include temporal variation and are not a measure of perceptual quality.

| Frame | Off | 24 m | 18 m | 12 m | Four | One | Small | Combo |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Gate 000 | 14.129 | 0.719 | 1.269 | 5.042 | 1.403 | 1.433 | 0.166 | 1.367 |
| Street 015 | 31.815 | 0.070 | 0.110 | 0.517 | 0.455 | 1.959 | 0.313 | 0.409 |
| Court 023 | 12.042 | 1.019 | 4.285 | 8.889 | 0.668 | 0.618 | 0.151 | 4.413 |
| Bridge 024 | 5.225 | 0.682 | 3.558 | 3.737 | 0.473 | 0.537 | 0.007 | 3.558 |

## All visits in order

```text
INFO (1920, 1080) forward_plus distance=30.0 mode=1 split=0.27000001072884 fade=0.80000001192093
COLUMNS view mode cpu_ms gpu_ms draws shadow_draws shadow_primitives
INFO small=3899 batches=46
DATA gate base 1.934 26.879 504.0 209.0 1907432
DATA gate off 1.717 26.889 295.0 0.0 0
DATA gate 24m 1.886 10.766 470.0 175.0 1847076
DATA gate 18m 2.050 10.589 399.0 104.0 1574760
DATA gate 12m 1.678 10.137 366.0 71.0 1404844
DATA gate four 2.003 8.182 576.0 281.0 3240716
DATA gate one 1.747 7.940 473.0 178.0 1228112
DATA gate small 1.965 7.369 537.0 205.0 1792480
DATA gate combo 1.650 7.376 432.0 100.0 1490988
DATA gate combo 1.597 7.343 432.0 100.0 1490988
DATA gate small 1.773 7.295 537.0 205.0 1792480
DATA gate one 1.792 7.019 473.0 178.0 1228112
DATA gate four 1.703 7.547 576.0 281.0 3240716
DATA gate 12m 1.580 7.315 366.0 71.0 1404844
DATA gate 18m 1.652 7.329 399.0 104.0 1574760
DATA gate 24m 1.440 7.707 470.0 175.0 1847076
DATA gate off 1.113 5.720 295.0 0.0 0
DATA gate base 1.225 7.294 504.0 209.0 1907432
INFO small=3899 batches=46
DATA street base 2.090 7.799 430.0 193.0 2002508
DATA street off 1.916 26.023 237.0 0.0 0
DATA street 24m 2.118 7.450 423.0 186.0 1947440
DATA street 18m 1.739 7.438 396.0 159.0 1740716
DATA street 12m 1.826 7.215 384.0 147.0 1711288
DATA street four 2.362 7.532 544.0 307.0 3626992
DATA street one 2.326 6.640 366.0 129.0 1178356
DATA street small 2.333 7.203 451.0 190.0 1898844
DATA street combo 2.301 7.050 417.0 156.0 1664228
DATA street combo 1.697 6.770 417.0 156.0 1664228
DATA street small 1.590 7.132 451.0 190.0 1898844
DATA street one 1.316 6.181 366.0 129.0 1178356
DATA street four 1.593 7.062 544.0 307.0 3626992
DATA street 12m 1.431 6.882 384.0 147.0 1711288
DATA street 18m 1.457 6.787 396.0 159.0 1740716
DATA street 24m 1.479 6.823 423.0 186.0 1947440
DATA street off 1.409 5.099 237.0 0.0 0
DATA street base 1.448 8.390 430.0 193.0 2002508
INFO small=3899 batches=46
DATA court base 1.159 5.568 278.0 163.0 2032464
DATA court off 1.132 4.354 115.0 0.0 0
DATA court 24m 1.205 5.623 277.0 162.0 2032048
DATA court 18m 1.286 5.650 263.0 148.0 2003380
DATA court 12m 1.395 5.672 235.0 120.0 1940656
DATA court four 1.417 15.204 368.0 253.0 3339276
DATA court one 1.322 5.380 237.0 122.0 1130308
DATA court small 1.462 5.684 294.0 162.0 1921176
DATA court combo 1.321 6.317 278.0 146.0 1892084
DATA court combo 1.448 5.654 278.0 146.0 1892084
DATA court small 1.306 5.609 294.0 162.0 1921176
DATA court one 1.322 5.383 237.0 122.0 1130308
DATA court four 1.700 6.008 368.0 253.0 3339276
DATA court 12m 1.329 5.681 235.0 120.0 1940656
DATA court 18m 1.310 6.433 263.0 148.0 2003380
DATA court 24m 1.435 5.920 277.0 162.0 2032048
DATA court off 1.225 4.394 115.0 0.0 0
DATA court base 1.386 5.675 278.0 163.0 2032464
INFO small=3899 batches=46
DATA bridge base 2.586 8.761 555.0 228.0 1665172
DATA bridge off 2.202 6.913 327.0 0.0 0
DATA bridge 24m 2.808 7.330 477.0 150.0 1427454
DATA bridge 18m 2.857 7.349 394.0 67.0 1116652
DATA bridge 12m 2.390 6.714 364.0 37.0 508720
DATA bridge four 3.112 7.786 599.0 272.0 2615710
DATA bridge one 1.702 7.404 541.0 214.0 1494958
DATA bridge small 1.832 7.155 593.0 225.0 1591140
DATA bridge combo 1.828 7.024 434.0 66.0 1078320
DATA bridge combo 1.688 7.077 434.0 66.0 1078320
DATA bridge small 1.804 7.166 593.0 225.0 1591140
DATA bridge one 2.795 7.223 541.0 214.0 1494958
DATA bridge four 1.663 7.370 599.0 272.0 2615710
DATA bridge 12m 1.459 6.720 364.0 37.0 508720
DATA bridge 18m 1.698 7.029 394.0 67.0 1116652
DATA bridge 24m 1.892 7.161 477.0 150.0 1427454
DATA bridge off 1.743 5.821 327.0 0.0 0
DATA bridge base 1.762 7.370 555.0 228.0 1665172
INFO (1920, 1080) forward_plus distance=30.0 mode=1 split=0.27000001072884 fade=0.80000001192093
COLUMNS view mode cpu_ms gpu_ms draws shadow_draws shadow_primitives
INFO small=3899 batches=46
DATA gate base 2.180 34.908 504.0 209.0 1828376
DATA gate off 1.790 26.095 295.0 0.0 0
DATA gate 24m 1.898 20.031 470.0 175.0 1768020
DATA gate 18m 1.685 10.545 400.0 105.0 1511148
DATA gate 12m 2.127 10.353 366.0 71.0 1404844
DATA gate four 2.231 11.444 577.0 282.0 3166196
DATA gate one 2.063 10.468 473.0 178.0 1149056
DATA gate small 2.474 7.773 537.0 205.0 1713424
DATA gate combo 2.610 7.591 433.0 101.0 1427376
DATA gate combo 2.196 7.271 433.0 101.0 1427376
DATA gate small 2.298 7.585 537.0 205.0 1713424
DATA gate one 2.138 7.427 473.0 178.0 1149056
DATA gate four 2.074 7.656 577.0 282.0 3166196
DATA gate 12m 1.815 7.562 366.0 71.0 1404844
DATA gate 18m 1.763 7.590 400.0 105.0 1511148
DATA gate 24m 1.861 7.263 470.0 175.0 1768020
DATA gate off 1.865 11.299 295.0 0.0 0
DATA gate base 1.926 7.225 504.0 209.0 1828376
INFO small=3899 batches=46
DATA street base 1.904 7.667 436.0 193.0 1910276
DATA street off 1.959 28.797 243.0 0.0 0
DATA street 24m 2.175 8.041 429.0 186.0 1855208
DATA street 18m 2.018 6.863 404.0 161.0 1725704
DATA street 12m 1.787 6.932 390.0 147.0 1684936
DATA street four 1.948 7.094 550.0 307.0 3521584
DATA street one 1.840 6.166 372.0 129.0 1099300
DATA street small 1.693 6.722 457.0 190.0 1806612
DATA street combo 2.000 7.151 425.0 158.0 1649216
DATA street combo 2.502 7.312 425.0 158.0 1649216
DATA street small 2.013 7.045 457.0 190.0 1806612
DATA street one 2.018 6.497 372.0 129.0 1099300
DATA street four 2.241 7.484 550.0 307.0 3521584
DATA street 12m 1.957 7.234 390.0 147.0 1684936
DATA street 18m 1.621 6.844 404.0 161.0 1725704
DATA street 24m 1.621 6.810 429.0 186.0 1855208
DATA street off 1.200 5.061 243.0 0.0 0
DATA street base 1.518 7.021 436.0 193.0 1910276
INFO small=3899 batches=46
DATA court base 1.023 5.725 278.0 163.0 1900704
DATA court off 0.955 4.358 115.0 0.0 0
DATA court 24m 1.201 5.790 277.0 162.0 1900288
DATA court 18m 1.237 5.786 263.0 148.0 1871620
DATA court 12m 1.194 5.954 235.0 120.0 1808896
DATA court four 1.062 5.935 368.0 253.0 3102108
DATA court one 0.982 5.586 237.0 122.0 1064428
DATA court small 1.195 5.747 294.0 162.0 1789416
DATA court combo 1.230 6.204 278.0 146.0 1760324
DATA court combo 1.248 5.772 278.0 146.0 1760324
DATA court small 1.287 5.741 294.0 162.0 1789416
DATA court one 1.199 5.356 237.0 122.0 1064428
DATA court four 1.374 5.939 368.0 253.0 3102108
DATA court 12m 1.277 6.117 235.0 120.0 1808896
DATA court 18m 1.213 5.835 263.0 148.0 1871620
DATA court 24m 1.241 5.801 277.0 162.0 1900288
DATA court off 1.499 4.829 115.0 0.0 0
DATA court base 1.508 6.428 278.0 163.0 1900704
INFO small=3899 batches=46
DATA bridge base 1.989 9.002 555.0 228.0 1586116
DATA bridge off 1.797 7.913 327.0 0.0 0
DATA bridge 24m 2.310 8.020 478.0 151.0 1363842
DATA bridge 18m 2.165 7.588 394.0 67.0 1116652
DATA bridge 12m 1.843 7.103 364.0 37.0 508720
DATA bridge four 1.677 7.991 599.0 272.0 2536654
DATA bridge one 1.487 7.886 541.0 214.0 1415902
DATA bridge small 1.649 7.888 593.0 225.0 1512084
DATA bridge combo 1.729 7.803 434.0 66.0 1078320
DATA bridge combo 1.695 7.674 434.0 66.0 1078320
DATA bridge small 1.872 7.573 593.0 225.0 1512084
DATA bridge one 1.698 7.967 541.0 214.0 1415902
DATA bridge four 2.034 7.963 599.0 272.0 2536654
DATA bridge 12m 1.467 7.305 364.0 37.0 508720
DATA bridge 18m 1.864 7.932 394.0 67.0 1116652
DATA bridge 24m 1.657 7.687 478.0 151.0 1363842
DATA bridge off 1.490 6.205 327.0 0.0 0
DATA bridge base 1.643 7.936 555.0 228.0 1586116
INFO (1920, 1080) forward_plus distance=30.0 mode=1 split=0.27000001072884 fade=0.80000001192093
COLUMNS view mode cpu_ms gpu_ms draws shadow_draws shadow_primitives
INFO small=3899 batches=46
DATA gate base 2.307 38.318 504.0 209.0 1828376
DATA gate off 1.880 27.309 295.0 0.0 0
DATA gate 24m 2.156 20.801 470.0 175.0 1768020
DATA gate 18m 2.076 24.591 400.0 105.0 1511148
DATA gate 12m 2.187 20.034 366.0 71.0 1404844
DATA gate four 2.630 13.291 577.0 282.0 3166196
DATA gate one 2.538 8.085 473.0 178.0 1149056
DATA gate small 2.677 8.103 537.0 205.0 1713424
DATA gate combo 2.740 11.363 433.0 101.0 1427376
DATA gate combo 2.310 14.127 433.0 101.0 1427376
DATA gate small 2.225 7.836 537.0 205.0 1713424
DATA gate one 2.448 7.167 473.0 178.0 1149056
DATA gate four 2.540 7.976 577.0 282.0 3166196
DATA gate 12m 2.250 7.834 366.0 71.0 1404844
DATA gate 18m 2.543 7.456 400.0 105.0 1511148
DATA gate 24m 2.104 7.400 470.0 175.0 1768020
DATA gate off 1.914 11.489 295.0 0.0 0
DATA gate base 2.194 14.959 504.0 209.0 1828376
INFO small=3899 batches=46
DATA street base 2.225 7.935 432.0 193.0 1910276
DATA street off 1.819 26.451 239.0 0.0 0
DATA street 24m 2.232 7.434 425.0 186.0 1855208
DATA street 18m 2.089 7.497 400.0 161.0 1725704
DATA street 12m 1.675 12.503 386.0 147.0 1684936
DATA street four 2.228 10.796 546.0 307.0 3521584
DATA street one 1.761 13.442 368.0 129.0 1099300
DATA street small 2.426 9.144 453.0 190.0 1806612
DATA street combo 1.937 17.389 421.0 158.0 1649216
DATA street combo 1.509 17.734 421.0 158.0 1649216
DATA street small 1.679 16.890 453.0 190.0 1806612
DATA street one 1.514 16.083 368.0 129.0 1099300
DATA street four 1.762 18.861 546.0 307.0 3521584
DATA street 12m 1.562 18.295 386.0 147.0 1684936
DATA street 18m 1.615 6.917 400.0 161.0 1725704
DATA street 24m 1.644 6.882 425.0 186.0 1855208
DATA street off 1.356 5.085 239.0 0.0 0
DATA street base 1.507 6.758 432.0 193.0 1910276
INFO small=3899 batches=46
DATA court base 1.285 5.754 278.0 163.0 1900704
DATA court off 1.119 4.354 115.0 0.0 0
DATA court 24m 1.392 5.830 277.0 162.0 1900288
DATA court 18m 1.435 6.205 263.0 148.0 1871620
DATA court 12m 1.452 6.163 235.0 120.0 1808896
DATA court four 1.707 6.554 368.0 253.0 3102108
DATA court one 1.366 5.415 237.0 122.0 1064428
DATA court small 1.483 5.833 294.0 162.0 1789416
DATA court combo 1.348 6.481 278.0 146.0 1760324
DATA court combo 1.453 5.849 278.0 146.0 1760324
DATA court small 1.365 5.805 294.0 162.0 1789416
DATA court one 1.306 5.413 237.0 122.0 1064428
DATA court four 1.410 6.026 368.0 253.0 3102108
DATA court 12m 1.245 6.004 235.0 120.0 1808896
DATA court 18m 1.148 5.904 263.0 148.0 1871620
DATA court 24m 1.186 5.880 277.0 162.0 1900288
DATA court off 1.203 4.384 115.0 0.0 0
DATA court base 1.271 5.778 278.0 163.0 1900704
INFO small=3899 batches=46
DATA bridge base 1.755 8.018 555.0 228.0 1586116
DATA bridge off 1.904 7.256 327.0 0.0 0
DATA bridge 24m 2.660 7.524 478.0 151.0 1363842
DATA bridge 18m 2.199 7.100 394.0 67.0 1116652
DATA bridge 12m 1.744 7.130 364.0 37.0 508720
DATA bridge four 1.665 7.435 599.0 272.0 2536654
DATA bridge one 1.544 7.301 541.0 214.0 1415902
DATA bridge small 1.891 7.605 593.0 225.0 1512084
DATA bridge combo 1.743 7.111 434.0 66.0 1078320
DATA bridge combo 1.827 7.095 434.0 66.0 1078320
DATA bridge small 2.179 7.445 593.0 225.0 1512084
DATA bridge one 1.854 7.486 541.0 214.0 1415902
DATA bridge four 1.834 7.297 599.0 272.0 2536654
DATA bridge 12m 1.535 6.644 364.0 37.0 508720
DATA bridge 18m 1.707 7.802 394.0 67.0 1116652
DATA bridge 24m 1.933 7.667 478.0 151.0 1363842
DATA bridge off 1.411 5.820 327.0 0.0 0
DATA bridge base 1.696 7.267 555.0 228.0 1586116
```
