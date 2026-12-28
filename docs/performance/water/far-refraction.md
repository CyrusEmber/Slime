# Underwater far refraction GPU comparison

RTX 5070, Vulkan Forward+, native 3840 × 2160, 4× MSAA, fixed 60 Hz simulation, play_test, seed 421. The baseline uses the finite projection for every receiver. The first correction checked the sky first, reconstructed eye depth with optical_depth and conditionally calculated the fallback. The selected version calculates the finite fallback first and tests the sky candidate against reversed depth directly. Both corrections keep the far threshold at half the camera far distance.

## Fixed waves

After settling at each elevation, freeze the simulation. Alternate three shader variants in forward and reverse order, six blocks of 17 frames each per variant. Exclude the first seven frames per block. The figures are median GPU milliseconds over 60 samples per cell. All three views use the general surface shader, approximately 1.9 m underwater, looking along the sun azimuth. The transparent interval uses RenderingDevice timestamps between pre-transparent and post-transparent compositor callbacks and includes resolve and other transparent draws.

| Elevation | Viewport baseline | First correction | Selected | Transparent baseline | First correction | Selected |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 21° | 9.878 | 10.505 | 9.958 | 5.442 | 6.175 | 5.511 |
| 46° | 9.100 | 9.629 | 9.018 | 4.861 | 5.443 | 4.893 |
| 66° | 7.930 | 8.635 | 8.264 | 4.409 | 5.057 | 4.428 |

A separate fixed 46° comparison measured 5.376 ms for the first correction, 5.276 ms after moving the angular test after the fallback while retaining optical_depth, 4.837 ms after also using the direct depth comparison and 4.838 ms with the depth guard omitted. Retain the guard. The magnitude depends on shader compilation. No hardware counter measurement established a particular register, cache or occupancy limit.

## Moving waves

Four blocks of 23 frames each per variant, excluding nine warmup frames per block. The camera was lowered to about 3.5 m at 66° to exercise the deep variant. The two shallower views may switch variants with the moving surface. The table uses viewport GPU medians over 56 frames per cell.

| Elevation | Baseline | First correction | Selected |
| --- | ---: | ---: | ---: |
| 21° | 10.264 | 10.898 | 10.385 |
| 46° | 9.884 | 10.122 | 9.819 |
| 66° | 8.099 | 8.066 | 8.066 |

These are representative samples on this device. Independent GPU workloads can dominate timings. Runs with strong contention were excluded. The Water · RefractionCost temporary review contains matched v1 and v2 clips. Check the sun and foreground with tools/check_solar_water.gd and tools/check_gel_water_depth.gd through tools/capture.py at fixed 60 Hz.
