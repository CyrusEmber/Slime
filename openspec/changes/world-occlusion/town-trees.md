# Town tree rendering comparison

Run `./tools/profile-town-trees.ps1` from the project root. Use `-Gallery screenshots/temporary/性能调试/<timestamp>-<label>` for the four matching clips and stills. This is an isolated play-session experiment. No generator changes.

## Variants

- A (base) keeps the original tree batches under Surface and Courtyard.
- B (cells) reconstructs the exact asset variant and pose of each tree by matching both original meshes. It groups full-resolution copies by 16 m local XZ cell within each area. No extra collision shapes.
- C (hlod) adds the existing [ForestHLOD](../../../scripts/pcg/forest_hlod.gd) to each cell. It uses the existing projected crown height thresholds of 180, 85, 42 and 18 px, with 9% hysteresis. A cell can fall back to its full-resolution B batches when all its trees select level zero.
- D (proxy) uses C for the main view. Only the shadow comes from a second set of per-cell batches using ForestHLOD level 3 trunks and crown volumes with shadows-only casting. The proxy uses existing bark and foliage materials and the distant crown shader parameter. This deliberately tests one fixed low-detail shadow choice at all distances.

Only the two town layers change. Valley forests, shoreline palms, tree collision, gameplay and lighting stay in place. All variants use the original layers and wind margins. Each view verifies one visible and one casting trunk and crown per tree. Tree-only shadow counts are the viewport difference when muting just the active town casters. Do not add these counts to scene totals.

## Method

Forward+, RTX 3060 Ti, 1920 × 1080, 30 m Balanced sun shadows, native occlusion, play seed 2485, weather seed 5821, sunset preset at 14:00. After 300 warm-up frames, allow 90 frames at each P0 camera before pausing simulation. Run all modes in a balanced order over four cycles. Each visit settles for 18 frames then samples 31 frames. CPU and GPU timings are the median of four per-visit medians. Draws and primitives are mean end-of-visit counters. Weight the four cameras equally. CPU here is viewport rendering only. HLOD runs on camera changes before measurement. This test excludes moving-camera selection cost, simulation, build time and RAM, and does not measure live FPS.

Captures follow each timed view. All modes use the same camera path, sharing the same level decisions for C and D. Street and court clips start closer to avoid a foreground trunk and roof. Each clip contains four short camera pushes, 10 frames per view at 16 fps. Shader time and HUD can vary between frames. The captures assess visual differences, not frame pacing.

## Findings

41 trees occupy 16 nonempty cells. B saves 0.72 ms of GPU time on average. C saves 1.15 ms versus A, with 23 more total draws and about 0.07 ms more viewport CPU time. D saves a further 0.18 ms versus C. Tree-only shadow geometry falls by 81.8% in C and 99.0% in D compared with A. The first two gate visits reached 12.56 and 10.82 ms. All readings are retained and the median reduces their influence. Small CPU differences need an active gameplay check.

Prefer C as a candidate for integration. D reduces shadow detail and changes the projected area beneath nearby trees at the gate, court and street. The bridge gives up only 0.063 ms GPU by choosing C over D. The closest visible trees in the bridge view selected level 1 or lower detail. The isolated choice of 16 m is an experiment, not an optimized cell size.

## Measurements

### Equal-weight mean

| Mode | Render CPU ms | GPU ms | Draws | Shadow draws | Shadow primitives | Main primitives | Town tree shadow draws | Town tree shadow primitives |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| base | 1.362 | 6.738 | 435.25 | 194.75 | 1805611.5 | 1814655 | 22.5 | 1093047 |
| cells | 1.374 | 6.020 | 453 | 202.25 | 1056622.5 | 1426997.5 | 30 | 344058 |
| hlod | 1.434 | 5.583 | 458.25 | 206.5 | 911786.5 | 1239838 | 34.25 | 199222 |
| proxy | 1.324 | 5.401 | 450 | 198.25 | 723992.5 | 1239838 | 26 | 11428 |

### Gate

| Mode | Render CPU ms | GPU ms | Draws | Shadow draws | Shadow primitives | Main primitives | Town tree shadow draws | Town tree shadow primitives |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| base | 1.528 | 7.309 | 504 | 209 | 1828376 | 1789000 | 24 | 1206908 |
| cells | 1.696 | 6.867 | 535 | 222 | 1121404 | 1557394 | 37 | 499936 |
| hlod | 1.635 | 6.293 | 545 | 227 | 879866 | 1296878 | 42 | 258398 |
| proxy | 1.663 | 6.071 | 533 | 215 | 635616 | 1296878 | 30 | 14148 |

### Street

| Mode | Render CPU ms | GPU ms | Draws | Shadow draws | Shadow primitives | Main primitives | Town tree shadow draws | Town tree shadow primitives |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| base | 1.375 | 6.832 | 432 | 193 | 1910276 | 1756442 | 22 | 1124736 |
| cells | 1.299 | 5.891 | 446 | 202 | 1172892 | 1303770 | 31 | 387352 |
| hlod | 1.507 | 5.489 | 447 | 208 | 1065814 | 1135754 | 37 | 280274 |
| proxy | 1.207 | 5.301 | 433 | 194 | 796044 | 1135754 | 23 | 10504 |

### Court

| Mode | Render CPU ms | GPU ms | Draws | Shadow draws | Shadow primitives | Main primitives | Town tree shadow draws | Town tree shadow primitives |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| base | 1.167 | 5.717 | 278 | 163 | 1900548 | 1540596 | 26 | 1334440 |
| cells | 1.104 | 4.711 | 273 | 162 | 787020 | 925068 | 25 | 220912 |
| hlod | 1.131 | 4.627 | 277 | 166 | 709192 | 915840 | 29 | 143084 |
| proxy | 1.135 | 4.372 | 270 | 159 | 575368 | 915840 | 22 | 9260 |

### Bridge

| Mode | Render CPU ms | GPU ms | Draws | Shadow draws | Shadow primitives | Main primitives | Town tree shadow draws | Town tree shadow primitives |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| base | 1.379 | 7.093 | 527 | 214 | 1583246 | 2172582 | 18 | 706104 |
| cells | 1.399 | 6.612 | 558 | 223 | 1145174 | 1921758 | 27 | 268032 |
| hlod | 1.462 | 5.925 | 564 | 225 | 992274 | 1610880 | 29 | 115132 |
| proxy | 1.290 | 5.862 | 564 | 225 | 888942 | 1610880 | 29 | 11800 |

## Image check

Temporary board entry `性能调试/20261225-162321-城镇树木HLOD`. Compared with v1, the following percentages of pixels changed by at least 16/255 on average across RGB. Top left 385 × 285 and bottom left 310 × 110 excluded for HUD. These include temporal variation and do not quantify perceived quality.

| View | v2 cells | v3 HLOD | v4 proxy |
| --- | ---: | ---: | ---: |
| Gate 000 | 0.000 | 0.030 | 3.404 |
| Street 010 | 0.000 | 0.011 | 2.525 |
| Court 020 | 0.000 | 0.008 | 4.006 |
| Bridge 030 | 0.000 | 0.494 | 0.705 |

## Raw readings

Only the clean rerun is included. The first attempt reported a missing hero1_prebuilt.gd dependency at hero1.gd line 32 and was discarded. LEVEL lists tree counts by detail level 0–4. TREE lists the removed shadow draws and shadow primitives for town trees only.

```text
INFO (1920, 1080) forward_plus distance=30.0 mode=1 split=0.27000001072884 fade=0.80000001192093
INFO trees=41 cells=16 resolution=(1920, 1080)
COLUMNS view pass mode cpu_ms gpu_ms draws shadow_draws shadow_primitives main_primitives
LEVEL gate [8, 18, 13, 2, 0]
TREE gate base 24 1206908
TREE gate cells 37 499936
TREE gate hlod 42 258398
TREE gate proxy 30 14148
DATA gate 0 base 2.213 12.560 504 209 1828376 1789000
DATA gate 0 cells 1.872 10.815 535 222 1121404 1557394
DATA gate 0 proxy 2.156 6.631 533 215 635616 1296878
DATA gate 0 hlod 1.893 6.331 545 227 879866 1296878
DATA gate 1 cells 1.869 6.879 535 222 1121404 1557394
DATA gate 1 hlod 1.661 6.315 545 227 879866 1296878
DATA gate 1 base 1.513 7.320 504 209 1828376 1789000
DATA gate 1 proxy 1.728 6.069 533 215 635616 1296878
DATA gate 2 hlod 1.504 6.258 545 227 879866 1296878
DATA gate 2 proxy 1.474 6.072 533 215 635616 1296878
DATA gate 2 cells 1.389 6.785 535 222 1121404 1557394
DATA gate 2 base 1.444 7.267 504 209 1828376 1789000
DATA gate 3 proxy 1.597 6.052 533 215 635616 1296878
DATA gate 3 base 1.542 7.298 504 209 1828376 1789000
DATA gate 3 hlod 1.609 6.271 545 227 879866 1296878
DATA gate 3 cells 1.522 6.855 535 222 1121404 1557394
LEVEL street [15, 16, 10, 0, 0]
TREE street base 22 1124736
TREE street cells 31 387352
TREE street hlod 37 280274
TREE street proxy 23 10504
DATA street 0 base 1.105 6.702 432 193 1910276 1756442
DATA street 0 cells 1.190 5.850 446 202 1172892 1303770
DATA street 0 proxy 1.148 5.266 433 194 796044 1135754
DATA street 0 hlod 1.557 5.432 447 208 1065814 1135754
DATA street 1 cells 1.260 5.829 446 202 1172892 1303770
DATA street 1 hlod 1.695 5.496 447 208 1065814 1135754
DATA street 1 base 1.501 6.867 432 193 1910276 1756442
DATA street 1 proxy 1.491 5.298 433 194 796044 1135754
DATA street 2 hlod 1.457 5.485 447 208 1065814 1135754
DATA street 2 proxy 1.172 5.303 433 194 796044 1135754
DATA street 2 cells 1.446 5.935 446 202 1172892 1303770
DATA street 2 base 1.404 6.849 432 193 1910276 1756442
DATA street 3 proxy 1.242 5.304 433 194 796044 1135754
DATA street 3 base 1.347 6.815 432 193 1910276 1756442
DATA street 3 hlod 1.255 5.492 447 208 1065814 1135754
DATA street 3 cells 1.338 5.932 446 202 1172892 1303770
LEVEL court [13, 15, 12, 1, 0]
TREE court base 26 1334440
TREE court cells 25 220912
TREE court hlod 29 143084
TREE court proxy 22 9260
DATA court 0 base 1.201 5.711 278 163 1900548 1540596
DATA court 0 cells 1.102 4.678 273 162 787020 925068
DATA court 0 proxy 1.148 4.376 270 159 575368 915840
DATA court 0 hlod 1.194 4.672 277 166 709192 915840
DATA court 1 cells 1.237 4.699 273 162 787020 925068
DATA court 1 hlod 1.661 4.630 277 166 709192 915840
DATA court 1 base 1.134 5.714 278 163 1900548 1540596
DATA court 1 proxy 1.263 4.371 270 159 575368 915840
DATA court 2 hlod 1.069 4.624 277 166 709192 915840
DATA court 2 proxy 1.123 4.372 270 159 575368 915840
DATA court 2 cells 1.005 4.723 273 162 787020 925068
DATA court 2 base 1.111 5.720 278 163 1900548 1540596
DATA court 3 proxy 1.112 4.359 270 159 575368 915840
DATA court 3 base 1.250 5.743 278 163 1900548 1540596
DATA court 3 hlod 1.027 4.623 277 166 709192 915840
DATA court 3 cells 1.106 4.724 273 162 787020 925068
LEVEL bridge [0, 17, 16, 8, 0]
TREE bridge base 18 706104
TREE bridge cells 27 268032
TREE bridge hlod 29 115132
TREE bridge proxy 29 11800
DATA bridge 0 base 1.486 7.093 527 214 1583246 2172582
DATA bridge 0 cells 1.477 6.607 558 223 1145174 1921758
DATA bridge 0 proxy 1.415 5.866 564 225 888942 1610880
DATA bridge 0 hlod 1.308 5.919 564 225 992274 1610880
DATA bridge 1 cells 1.543 6.614 558 223 1145174 1921758
DATA bridge 1 hlod 1.511 5.928 564 225 992274 1610880
DATA bridge 1 base 1.267 7.100 527 214 1583246 2172582
DATA bridge 1 proxy 1.176 5.865 564 225 888942 1610880
DATA bridge 2 hlod 1.457 5.922 564 225 992274 1610880
DATA bridge 2 proxy 1.384 5.860 564 225 888942 1610880
DATA bridge 2 cells 1.282 6.612 558 223 1145174 1921758
DATA bridge 2 base 1.434 7.091 527 214 1583246 2172582
DATA bridge 3 proxy 1.196 5.857 564 225 888942 1610880
DATA bridge 3 base 1.323 7.092 527 214 1583246 2172582
DATA bridge 3 hlod 1.468 5.932 564 225 992274 1610880
DATA bridge 3 cells 1.320 6.612 558 223 1145174 1921758
```
