# Valley ForestHLOD partition experiment

Run `./tools/profile-forest-cells.ps1` from the project root. Append `-Gallery screenshots/temporary/性能调试/<timestamp>-<label>` for matched views and clips. The experiment changes only the disposable play process. The reference path and all alternatives reuse the [ForestHLOD](../../../scripts/pcg/forest_hlod.gd) controller, meshes, tree transforms, existing LOD thresholds, materials, and one selector per original 64 m cell.

## Policies

- A uses the current key selection. For LOD0–2 a 64 m cell containing at least 48 trees splits into 32 m quadrants. LOD3–4 share the 64 m parent.
- B assigns all five levels to fixed 32 m quadrants.
- C assigns all five levels to fixed 16 m squares.
- D starts with A. In dense parent cells, 32 m quadrants with at least 20 trees split again for LOD0–1. LOD2 stays at 32 m there. LOD3–4 always use the 64 m parent.

A retains the original all-LOD0 local batch fallback. The other policies use the partitioned LOD0 meshes in that case to preserve their requested cell sizes. All programs use precomputed partition IDs. B–D add a small script override for key selection. There is no per-frame spatial tree construction. City trees are untouched.

## Protocol

Play seed 2485, weather seed 5821, sunset preset at 14:00, Forward+, 1920 × 1080, native occlusion and Balanced two-cascade sun shadows at 30 m. A 300-frame warm-up precedes frozen gameplay. Each view uses four cycles in a balanced order. Each run reconstructs fresh controllers over the same data before settling for 28 frames. The benchmark checks initial per-tree LOD assignments across modes and counts one visible trunk and one crown per tree at both ends of each route.

Each visit samples 25 fixed frames and 60 moving frames at a fixed 60 Hz simulation step. The camera travels 7–9 m and rotates while following ground height. Each motion starts with the static view's batches, including allocations on first use of new LOD and cell combinations. The scripted sample excludes initial partition construction, collision, gameplay, streaming and forest discovery.

CPU and GPU measure root viewport rendering. Forest CPU separately measures wall time around one direct call to each controller's normal camera update, including selection and submitting changes. It excludes engine dispatch and subsequent renderer work. These are not whole-frame measurements. The video is a replay at 10 fps, taking every sixth simulation frame. Capture occurs outside timing.

For every view and mode take the median across four visits of their upper-middle frame times, and likewise the median of visit update P95s. Counts use arithmetic means. The summary weights the four views equally. Moving GPU counters may trail camera input by a few frames. Treat small timing differences as noise.

## Findings

The sampled map has 1,406 trees in 39 forest cells. Eleven cells trigger the first split and 15 quadrants qualify for 16 m refinement. All passes matched both starting and ending per-tree LOD assignments and tree counts.

D is the preferred candidate for a gameplay test. Relative to A it trades about 44 extra moving draws for 24% fewer shadow primitives and 0.53 ms less GPU time. The moving camera update median rises about 0.02 ms. In the dense forest D saves 1.13 ms GPU and on the road 0.90 ms, with little change at the edge or summit. C has the lowest GPU median but adds about 283 draws over D. At the summit C reaches 2,234 draws and 4.89 ms viewport CPU, versus D at 1,538 draws and 3.41 ms. CPU timing varies across visits. In particular the first dense A motion recorded 7.225 ms viewport CPU versus 2.856 ms on the last visit. The lower D moving viewport CPU mean does not establish a general CPU speedup.

The initial attempt exhausted shader instance uniform storage and is excluded. All four reported policies use 262,144 slots via an isolated temporary config. Hidden reference batches coexist with the instrumented ones. This experiment does not identify a single offending mode or prove that a production implementation needs the larger pool. Batches allocated per route reached 798 in A, 1,064 in B, 1,840 in C and 896 in D. Check the shipped buffer under real traversal before adoption.

Media entry `性能调试/20261225-164920-野外森林分区` has four PNGs and one 40-frame clip per version. Frames 000, 010, 020 and 030 show dense forest, forest edge, summit and road. Comparing each version against A, the share of pixels differing by at least 16/255 on average across RGB rounded to 0.000% in each still, excluding 385 × 285 at upper left and 310 × 110 at lower left. This threshold check and a short replay do not rule out intermittent issues on other routes.

## Stationary

| View | Policy | Render CPU ms | GPU ms | Draw calls | Main primitives | Shadow primitives | Forest CPU ms | Forest P95 ms |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Mean | base | 2.451 | 13.196 | 1078.9 | 5330381 | 1331048 | 0.113 | 0.159 |
| Mean | fixed32 | 2.823 | 12.951 | 1166.0 | 5284383 | 1309559 | 0.118 | 0.172 |
| Mean | fixed16 | 3.294 | 12.620 | 1401.0 | 5081685 | 943613 | 0.117 | 0.166 |
| Mean | adaptive | 2.566 | 12.919 | 1121.0 | 5190607 | 1035484 | 0.114 | 0.157 |
| Dense | base | 2.970 | 17.643 | 1632.8 | 8478397 | 1924310 | 0.111 | 0.168 |
| Dense | fixed32 | 4.221 | 17.243 | 1637.0 | 8478406 | 1924310 | 0.127 | 0.185 |
| Dense | fixed16 | 4.102 | 16.558 | 1718.0 | 8129974 | 1170102 | 0.121 | 0.163 |
| Dense | adaptive | 3.201 | 16.797 | 1693.0 | 8129974 | 1184894 | 0.115 | 0.157 |
| Edge | base | 1.243 | 10.154 | 342.0 | 2217570 | 1156754 | 0.107 | 0.153 |
| Edge | fixed32 | 1.262 | 10.130 | 342.0 | 2206778 | 1156754 | 0.115 | 0.184 |
| Edge | fixed16 | 1.440 | 10.069 | 447.0 | 2159962 | 959980 | 0.117 | 0.159 |
| Edge | adaptive | 1.337 | 10.140 | 427.0 | 2214196 | 1042936 | 0.110 | 0.164 |
| Summit | base | 3.292 | 12.579 | 1493.8 | 7084243 | 460061 | 0.115 | 0.154 |
| Summit | fixed32 | 3.330 | 12.447 | 1713.0 | 6966638 | 396545 | 0.112 | 0.142 |
| Summit | fixed16 | 4.582 | 12.288 | 2131.0 | 6846892 | 276399 | 0.114 | 0.160 |
| Summit | adaptive | 3.294 | 12.480 | 1504.0 | 7050512 | 398315 | 0.113 | 0.159 |
| Road | base | 2.299 | 12.408 | 847.0 | 3541312 | 1783066 | 0.117 | 0.159 |
| Road | fixed32 | 2.478 | 11.985 | 972.0 | 3485710 | 1760628 | 0.118 | 0.177 |
| Road | fixed16 | 3.053 | 11.563 | 1308.0 | 3189910 | 1367970 | 0.116 | 0.181 |
| Road | adaptive | 2.429 | 12.259 | 860.0 | 3367744 | 1515790 | 0.119 | 0.150 |

## Moving

| View | Policy | Render CPU ms | GPU ms | Draw calls | Main primitives | Shadow primitives | Forest CPU ms | Forest P95 ms |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Mean | base | 2.874 | 13.466 | 1054.7 | 5097875 | 1389857 | 1.170 | 1.530 |
| Mean | fixed32 | 2.832 | 13.178 | 1146.5 | 5076168 | 1365552 | 1.188 | 1.617 |
| Mean | fixed16 | 3.178 | 12.770 | 1381.9 | 4928917 | 948658 | 1.231 | 1.655 |
| Mean | adaptive | 2.485 | 12.931 | 1098.7 | 4995356 | 1056012 | 1.191 | 1.579 |
| Dense | base | 3.874 | 17.320 | 1612.1 | 8402846 | 1972866 | 1.157 | 1.534 |
| Dense | fixed32 | 3.666 | 16.913 | 1615.3 | 8401186 | 1972866 | 1.132 | 1.516 |
| Dense | fixed16 | 3.264 | 16.077 | 1687.6 | 8061835 | 1127789 | 1.101 | 1.500 |
| Dense | adaptive | 2.951 | 16.188 | 1665.3 | 8067755 | 1138302 | 1.136 | 1.498 |
| Edge | base | 1.312 | 10.969 | 328.1 | 1957507 | 1296084 | 1.131 | 1.393 |
| Edge | fixed32 | 1.337 | 10.977 | 329.0 | 1921291 | 1296084 | 1.178 | 1.597 |
| Edge | fixed16 | 1.633 | 10.695 | 442.7 | 1886336 | 1062043 | 1.231 | 1.587 |
| Edge | adaptive | 1.379 | 10.921 | 416.7 | 1945523 | 1186054 | 1.140 | 1.490 |
| Summit | base | 3.698 | 12.793 | 1513.3 | 6942878 | 460079 | 1.163 | 1.498 |
| Summit | fixed32 | 4.073 | 12.799 | 1761.6 | 6953519 | 381105 | 1.211 | 1.595 |
| Summit | fixed16 | 4.889 | 12.633 | 2234.0 | 6981023 | 273242 | 1.206 | 1.551 |
| Summit | adaptive | 3.410 | 12.730 | 1537.7 | 6993696 | 404817 | 1.198 | 1.550 |
| Road | base | 2.611 | 12.782 | 765.5 | 3088269 | 1830400 | 1.231 | 1.694 |
| Road | fixed32 | 2.251 | 12.025 | 880.1 | 3028676 | 1812152 | 1.232 | 1.760 |
| Road | fixed16 | 2.924 | 11.676 | 1163.2 | 2786474 | 1331558 | 1.387 | 1.982 |
| Road | adaptive | 2.200 | 11.886 | 775.2 | 2974450 | 1494874 | 1.290 | 1.780 |

## Raw readings

INFO batches counts allocated draw batches after the first traversal, including inactive cached batches. Each DATA line is one visit.

```text
INFO (1920, 1080) forward_plus distance=30.0 mode=1 split=0.27000001072884 fade=0.80000001192093
INFO capacity=262144
INFO cells=39 trees=1406 dense=11 deep=15
COLUMNS view pass mode state render_cpu_ms gpu_ms draws main_primitives shadow_primitives update_ms update_p95_ms
INFO dense (-106.0, 3.999589, 194.0) (-98.0, 4.041347, 191.0)
DATA dense 0 base still 5.893 18.062 1632.00 8478371 1924310 0.147 0.169
DATA dense 0 base moving 7.225 18.252 1612.03 8402845 1972866 1.268 1.733
INFO batches dense base 777
DATA dense 0 fixed32 still 4.529 17.986 1637.00 8478406 1924310 0.135 0.202
DATA dense 0 fixed32 moving 4.327 17.238 1615.30 8401186 1972866 1.266 1.777
INFO batches dense fixed32 1038
DATA dense 0 adaptive still 2.500 16.491 1693.00 8129974 1184894 0.109 0.142
DATA dense 0 adaptive moving 2.879 16.235 1665.33 8067755 1138302 1.132 1.485
INFO batches dense adaptive 887
DATA dense 0 fixed16 still 4.366 16.516 1718.00 8129974 1170102 0.130 0.189
DATA dense 0 fixed16 moving 3.066 16.110 1687.60 8061835 1127789 1.117 1.481
INFO batches dense fixed16 1768
DATA dense 1 fixed32 still 3.086 17.365 1637.00 8478406 1924310 0.125 0.203
DATA dense 1 fixed32 moving 2.796 17.053 1615.30 8401186 1972866 1.131 1.384
DATA dense 1 fixed16 still 2.737 16.601 1718.00 8129974 1170102 0.115 0.164
DATA dense 1 fixed16 moving 2.934 16.044 1687.60 8061835 1127789 1.042 1.519
DATA dense 1 base still 2.594 17.419 1633.00 8478406 1924310 0.104 0.171
DATA dense 1 base moving 3.484 17.200 1612.07 8402846 1972866 1.169 1.573
DATA dense 1 adaptive still 2.971 16.661 1693.00 8129974 1184894 0.110 0.153
DATA dense 1 adaptive moving 3.024 16.141 1665.33 8067755 1138302 1.140 1.512
DATA dense 2 fixed16 still 4.450 16.922 1718.00 8129974 1170102 0.122 0.146
DATA dense 2 fixed16 moving 3.461 16.328 1687.60 8061835 1127789 1.084 1.407
DATA dense 2 adaptive still 3.432 17.084 1693.00 8129974 1184894 0.122 0.160
DATA dense 2 adaptive moving 3.634 17.350 1665.33 8067755 1138302 1.142 1.546
DATA dense 2 fixed32 still 3.913 17.121 1637.00 8478406 1924310 0.125 0.147
DATA dense 2 fixed32 moving 3.570 16.734 1615.30 8401186 1972866 1.133 1.465
DATA dense 2 base still 3.284 17.868 1633.00 8478406 1924310 0.117 0.166
DATA dense 2 base moving 4.265 17.440 1612.07 8402846 1972866 1.145 1.493
DATA dense 3 adaptive still 3.504 16.933 1693.00 8129974 1184894 0.119 0.171
DATA dense 3 adaptive moving 2.743 15.862 1665.33 8067755 1138302 1.085 1.438
DATA dense 3 base still 2.657 17.311 1633.00 8478406 1924310 0.099 0.166
DATA dense 3 base moving 2.856 16.798 1612.07 8402846 1972866 0.949 1.496
DATA dense 3 fixed16 still 3.838 16.257 1718.00 8129974 1170102 0.121 0.162
DATA dense 3 fixed16 moving 3.471 15.992 1687.60 8061835 1127789 1.205 1.618
DATA dense 3 fixed32 still 4.588 17.019 1637.00 8478406 1924310 0.129 0.168
DATA dense 3 fixed32 moving 3.762 16.773 1615.30 8401186 1972866 1.130 1.567
INFO edge (-129.0, 4.584991, 171.0) (-121.0, 4.513961, 172.0)
DATA edge 0 base still 1.416 11.332 342.00 2217570 1156754 0.126 0.191
DATA edge 0 base moving 1.532 12.246 328.12 1957507 1296084 1.226 1.567
INFO batches edge base 798
DATA edge 0 fixed32 still 1.214 10.095 342.00 2206778 1156754 0.116 0.192
DATA edge 0 fixed32 moving 1.252 11.026 328.98 1921291 1296084 1.103 1.617
INFO batches edge fixed32 1064
DATA edge 0 adaptive still 1.453 10.996 427.00 2214196 1042936 0.111 0.177
DATA edge 0 adaptive moving 1.368 11.037 416.72 1945523 1186054 1.096 1.496
INFO batches edge adaptive 896
DATA edge 0 fixed16 still 1.591 10.104 447.00 2159962 959980 0.120 0.161
DATA edge 0 fixed16 moving 1.714 10.704 442.72 1886336 1062043 1.256 1.574
INFO batches edge fixed16 1840
DATA edge 1 fixed32 still 1.310 10.123 342.00 2206778 1156754 0.107 0.216
DATA edge 1 fixed32 moving 1.421 10.746 328.98 1921291 1296084 1.282 1.676
DATA edge 1 fixed16 still 1.515 10.053 447.00 2159962 959980 0.122 0.157
DATA edge 1 fixed16 moving 1.553 10.666 442.72 1886336 1062043 1.206 1.601
DATA edge 1 base still 1.306 10.131 342.00 2217570 1156754 0.112 0.143
DATA edge 1 base moving 1.353 10.909 328.12 1957507 1296084 1.177 1.413
DATA edge 1 adaptive still 1.450 10.124 427.00 2214196 1042936 0.119 0.151
DATA edge 1 adaptive moving 1.491 10.957 416.72 1945523 1186054 1.184 1.526
DATA edge 2 fixed16 still 1.365 10.059 447.00 2159962 959980 0.111 0.142
DATA edge 2 fixed16 moving 1.318 10.687 442.72 1886336 1062043 0.922 1.364
DATA edge 2 adaptive still 1.225 10.141 427.00 2214196 1042936 0.108 0.178
DATA edge 2 adaptive moving 1.300 10.884 416.72 1945523 1186054 1.188 1.473
DATA edge 2 fixed32 still 1.092 10.137 342.00 2206778 1156754 0.114 0.166
DATA edge 2 fixed32 moving 1.237 10.968 328.98 1921291 1296084 1.038 1.492
DATA edge 2 base still 1.135 10.151 342.00 2217570 1156754 0.103 0.138
DATA edge 2 base moving 1.257 10.986 328.12 1957507 1296084 1.012 1.372
DATA edge 3 adaptive still 1.179 10.140 427.00 2214196 1042936 0.107 0.146
DATA edge 3 adaptive moving 1.390 10.876 416.72 1945523 1186054 1.091 1.483
DATA edge 3 base still 1.180 10.157 342.00 2217570 1156754 0.076 0.163
DATA edge 3 base moving 1.270 10.951 328.12 1957507 1296084 1.084 1.351
DATA edge 3 fixed16 still 1.349 10.079 447.00 2159962 959980 0.115 0.177
DATA edge 3 fixed16 moving 1.811 10.736 442.72 1886336 1062043 1.337 1.762
DATA edge 3 fixed32 still 1.357 10.157 342.00 2206778 1156754 0.120 0.176
DATA edge 3 fixed32 moving 1.565 10.986 328.98 1921291 1296084 1.253 1.576
INFO summit (-375.0, 44.0167, 204.0) (-368.0, 41.76788, 205.0)
DATA summit 0 base still 4.143 12.818 1493.00 7084217 460061 0.117 0.151
DATA summit 0 base moving 3.818 12.913 1507.18 6881879 460079 1.240 1.528
INFO batches summit base 617
DATA summit 0 fixed32 still 3.571 12.429 1713.00 6966638 396545 0.114 0.145
DATA summit 0 fixed32 moving 4.132 12.859 1760.88 7003246 381105 1.208 1.588
INFO batches summit fixed32 962
DATA summit 0 adaptive still 3.099 12.528 1504.00 7050512 398315 0.114 0.160
DATA summit 0 adaptive moving 3.212 12.561 1505.62 6866383 404817 1.232 1.436
INFO batches summit adaptive 665
DATA summit 0 fixed16 still 3.913 12.263 2131.00 6846892 276399 0.113 0.151
DATA summit 0 fixed16 moving 4.865 12.439 2284.20 7149730 273242 1.267 1.550
INFO batches summit fixed16 1682
DATA summit 1 fixed32 still 3.632 12.383 1713.00 6966638 396545 0.115 0.181
DATA summit 1 fixed32 moving 4.014 12.643 1749.35 6690041 381105 1.217 1.699
DATA summit 1 fixed16 still 4.742 12.243 2131.00 6846892 276399 0.117 0.181
DATA summit 1 fixed16 moving 4.491 12.826 2228.67 7046486 273242 1.188 1.552
DATA summit 1 base still 3.300 12.535 1494.00 7084252 460061 0.112 0.158
DATA summit 1 base moving 3.578 12.936 1536.08 7207142 460079 1.131 1.423
DATA summit 1 adaptive still 3.489 12.443 1504.00 7050512 398315 0.112 0.166
DATA summit 1 adaptive moving 3.332 12.806 1529.28 6985418 404817 1.192 1.549
DATA summit 2 fixed16 still 6.483 12.317 2131.00 6846892 276399 0.115 0.168
DATA summit 2 fixed16 moving 5.774 12.426 2194.32 6681391 273242 1.224 1.735
DATA summit 2 adaptive still 3.785 12.458 1504.00 7050512 398315 0.115 0.157
DATA summit 2 adaptive moving 4.126 12.655 1514.38 6845654 404817 1.203 1.550
DATA summit 2 fixed32 still 3.090 12.477 1713.00 6966638 396545 0.110 0.140
DATA summit 2 fixed32 moving 4.220 12.765 1760.88 7003246 381105 1.214 1.544
DATA summit 2 base still 3.262 12.579 1494.00 7084252 460061 0.117 0.198
DATA summit 2 base moving 3.492 12.672 1498.90 6902625 460079 1.107 1.469
DATA summit 3 adaptive still 2.894 12.503 1504.00 7050512 398315 0.109 0.131
DATA summit 3 adaptive moving 3.488 13.196 1601.60 7277330 404817 1.165 1.559
DATA summit 3 base still 3.283 12.580 1494.00 7084252 460061 0.113 0.145
DATA summit 3 base moving 3.867 12.622 1510.93 6779866 460079 1.195 1.569
DATA summit 3 fixed16 still 4.421 12.313 2131.00 6846892 276399 0.105 0.147
DATA summit 3 fixed16 moving 4.914 12.862 2228.67 7046486 273242 1.119 1.526
DATA summit 3 fixed32 still 2.921 12.464 1713.00 6966638 396545 0.086 0.112
DATA summit 3 fixed32 moving 3.831 12.833 1775.30 7117541 381105 1.087 1.603
INFO road (-178.0, 4.545794, 188.0) (-187.0, 4.39163, 188.0)
DATA road 0 base still 3.939 12.932 847.00 3541312 1783066 0.157 0.209
DATA road 0 base moving 3.332 13.018 765.78 3088283 1830400 1.303 1.788
INFO batches road base 791
DATA road 0 fixed32 still 3.329 12.586 972.00 3485710 1760628 0.119 0.179
DATA road 0 fixed32 moving 2.977 12.325 879.92 3028667 1812152 1.282 1.799
INFO batches road fixed32 1051
DATA road 0 adaptive still 2.517 12.940 860.00 3367744 1515790 0.111 0.144
DATA road 0 adaptive moving 2.209 11.737 774.97 2974439 1494874 1.221 1.592
INFO batches road adaptive 869
DATA road 0 fixed16 still 4.538 11.949 1308.00 3189910 1367970 0.132 0.160
DATA road 0 fixed16 moving 2.987 11.752 1163.72 2786587 1331558 1.373 1.945
INFO batches road fixed16 1816
DATA road 1 fixed32 still 2.323 11.982 972.00 3485710 1760628 0.121 0.185
DATA road 1 fixed32 moving 2.108 12.036 879.95 3028669 1812152 1.051 1.796
DATA road 1 fixed16 still 3.052 11.418 1308.00 3189910 1367970 0.109 0.195
DATA road 1 fixed16 moving 3.469 12.129 1163.05 2786426 1331558 1.416 2.020
DATA road 1 base still 2.055 12.773 847.00 3541312 1783066 0.108 0.138
DATA road 1 base moving 2.298 12.546 765.78 3088283 1830400 1.082 1.576
DATA road 1 adaptive still 2.342 11.952 860.00 3367744 1515790 0.127 0.154
DATA road 1 adaptive moving 2.053 11.698 774.93 2974438 1494874 1.314 1.702
DATA road 2 fixed16 still 3.054 11.681 1308.00 3189910 1367970 0.117 0.168
DATA road 2 fixed16 moving 2.860 11.600 1163.03 2786456 1331558 1.402 2.121
DATA road 2 adaptive still 3.061 12.567 860.00 3367744 1515790 0.140 0.192
DATA road 2 adaptive moving 3.423 12.337 775.48 2974465 1494874 1.369 1.859
DATA road 2 fixed32 still 2.632 11.976 972.00 3485710 1760628 0.117 0.142
DATA road 2 fixed32 moving 2.393 12.014 879.92 3028667 1812152 1.182 1.523
DATA road 2 base still 2.173 12.012 847.00 3541312 1783066 0.117 0.139
DATA road 2 base moving 2.018 12.086 765.27 3088257 1830400 1.255 1.627
DATA road 3 adaptive still 1.853 11.722 860.00 3367744 1515790 0.110 0.147
DATA road 3 adaptive moving 2.192 12.036 775.33 2974458 1494874 1.266 1.906
DATA road 3 base still 2.424 12.043 847.00 3541312 1783066 0.117 0.179
DATA road 3 base moving 2.923 13.330 765.18 3088253 1830400 1.207 1.762
DATA road 3 fixed16 still 2.921 11.446 1308.00 3189910 1367970 0.115 0.213
DATA road 3 fixed16 moving 2.833 11.473 1163.05 2786426 1331558 1.330 1.842
DATA road 3 fixed32 still 1.853 11.987 972.00 3485710 1760628 0.103 0.176
DATA road 3 fixed32 moving 2.104 11.977 880.58 3028700 1812152 1.298 1.724
```
