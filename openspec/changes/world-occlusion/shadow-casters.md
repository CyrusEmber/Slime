# Shadow caster attribution in the playable capital

Run `./tools/profile-shadow-casters.ps1` from the project root. No runtime changes. This is a measurement of the four existing capital viewpoints, not a map-wide budget.

## Method

Use Forward+ at 1920 × 1080, native occlusion, Balanced 30 m directional shadows with two cascades, the play scene with seed 2485 and weather seed 5821, sunset preset at 14:00. The camera follows the previous P0 positions. After 420 warm-up frames, each camera settles for 90 frames. Pause simulation, retain main-view rendering and change only the original cast_shadow flags. Restore the flags before changing camera. The separate building, road, tree and actor groups are based on actual node ownership and render batches. City kit batches include attached decor, stalls and some procedural figures. NPC counts include separate encounter objects. Rock refers to landscape stones and crags, excluding masonry. Small vegetation includes flowers, reeds, ferns and hedges.

Measure subgroups by subtraction from the shadow draw and primitive counters after five frames. Confirm their sum equals the unmodified baseline at every view and that disabling every caster leaves zero. A shadow primitive can be submitted to both cascades. These counters are not unique world triangles. A 30 m shadow range does not clip every caster to a 30 m sphere.

For each nonempty category measure five rounds, reversing order each round. Each configuration settles for 12 frames before 21 samples. For each observation subtract its median viewport GPU time from the mean of the two adjacent baseline medians. Take the median of five differences per view. Weight the four views equally. A zero-count group skips timing if it submits neither draws nor primitives. Differences include changes in shadow sampling and shading, are noisy, and do not add linearly. The all-casters test leaves the directional light and shadow settings enabled. It differs from switching off directional shadows in the P0 test.

## Findings

The four views average 1,806,391 shadow primitives, 1.7% below the earlier P0 mean of 1,838,210. This benchmark freezes after a different warm-up. Use its own denominators. Town trees alone contribute 1,093,047 primitives, with an additional 42,026 from shoreline palms. Valley forest HLOD did not submit shadow primitives in these shots. The geometry-heavy group is distinct from the draw-heavy group. Buildings account for 142 of 197.25 shadow calls. Removing their shadows entirely saves about 0.28 ms GPU on average and 0.54 ms in the street. A proxy retains part of this cost.

The settlement tree path in [mesh_batch.gd](../../../scripts/environment/mesh_batch.gd#L20) groups by mesh, material and LOD group within the host. It sends the original mesh to the renderer. The last LOD there supplies trunk collision. This path does not use the valley's ForestHLOD spatial subdivision. The first 14-tree group uses 7,422 trunk and 11,076 crown triangles per tree, totalling 258,972 triangles per full group submission. The crown bounds span 45.27 × 29.53 m horizontally. Other submissions, including separate shadow cascades, can multiply the cost. A 12-tree group of the same complexity spans 45.60 × 32.60 m. These are mesh capacities, not a claim that every group reaches every cascade.

Test spatial subdivision and simpler shadow casters for settlement trees before committing to building proxies. Keep buildings as a candidate for reducing draw submissions in dense streets. Do not generalize zero counts for the sampled grass or distant forest to other parts of the map.

## Equal-weight means

| Category | Shadow calls | Shadow primitives | Share | GPU ms saved | CPU render ms saved |
| --- | ---: | ---: | ---: | ---: | ---: |
| building | 142 | 508367 | 28.14% | 0.283 | 0.065 |
| roads | 4 | 26710 | 1.48% | 0.057 | 0.039 |
| terrain | 2.25 | 89984 | 4.98% | 0.149 | 0.019 |
| tree | 24.5 | 1135073 | 62.84% | 0.575 | 0.051 |
| grass | 0 | 0 | 0.00% | 0.000 | 0.000 |
| rock | 2.5 | 39972 | 2.21% | -0.007 | 0.002 |
| actor | 22 | 6284.5 | 0.35% | -0.007 | -0.024 |
| water | 0 | 0 | 0.00% | 0.000 | 0.000 |
| other | 0 | 0 | 0.00% | 0.000 | 0.000 |
| all | 197.25 | 1806390.5 | 100.00% | 1.123 | 0.142 |

Negative small values reflect measurement noise. Gate rocks had draw calls but no counted primitives. The other group had zero counted primitives in every view. For groups with no work the reported zero is inferred from counts, not a measured time difference.

## Shadow primitives and paired GPU ms saved by view

| Category | Gate | Street | Court | Bridge |
| --- | ---: | ---: | ---: | ---: |
| building | 502300 / 0.124 | 638992 / 0.537 | 474964 / 0.255 | 417212 / 0.217 |
| roads | 19340 / 0.019 | 48656 / 0.136 | 216 / 0.004 | 38628 / 0.070 |
| terrain | 87936 / 0.109 | 96128 / 0.080 | 87936 / 0.110 | 87936 / 0.300 |
| tree | 1206908 / 0.577 | 1124736 / 0.602 | 1334440 / 0.741 | 874208 / 0.383 |
| grass | 0 / 0.000 | 0 / 0.000 | 0 / 0.000 | 0 / 0.000 |
| rock | 0 / -0.075 | 1764 / 0.015 | 0 / 0.000 | 158124 / 0.034 |
| actor | 11892 / -0.069 | 0 / 0.000 | 6108 / 0.011 | 7138 / 0.029 |
| water | 0 / 0.000 | 0 / 0.000 | 0 / 0.000 | 0 / 0.000 |
| other | 0 / 0.000 | 0 / 0.000 | 0 / 0.000 | 0 / 0.000 |
| all | 1828376 / 1.119 | 1910276 / 1.397 | 1903664 / 1.108 | 1583246 / 0.867 |

## Subgroup shadow primitives

| Batch | Gate | Street | Court | Bridge |
| --- | ---: | ---: | ---: | ---: |
| house | 58840 | 204884 | 98744 | 68712 |
| kit | 203644 | 193560 | 193928 | 139728 |
| blocks | 112068 | 111496 | 84172 | 97768 |
| boxes | 94380 | 83304 | 58620 | 69732 |
| furniture | 33368 | 45748 | 39500 | 41272 |
| bridge | 0 | 10552 | 0 | 19288 |
| paving | 19340 | 38104 | 216 | 19340 |
| ground | 87936 | 96128 | 87936 | 87936 |
| forest | 0 | 0 | 0 | 0 |
| town_bark | 527372 | 487236 | 598192 | 323952 |
| town_crown | 679536 | 637500 | 736248 | 382152 |
| town_tree | 0 | 0 | 0 | 0 |
| palm_bark | 0 | 0 | 0 | 42264 |
| palm_crown | 0 | 0 | 0 | 125840 |
| sedge | 0 | 0 | 0 | 0 |
| blades | 0 | 0 | 0 | 0 |
| bloom | 0 | 0 | 0 | 0 |
| reed | 0 | 0 | 0 | 0 |
| fern | 0 | 0 | 0 | 0 |
| hedge | 0 | 0 | 0 | 0 |
| shore_stone | 0 | 1764 | 0 | 158124 |
| stones | 0 | 0 | 0 | 0 |
| scree | 0 | 0 | 0 | 0 |
| crag | 0 | 0 | 0 | 0 |
| hero | 0 | 0 | 0 | 0 |
| npc | 8236 | 0 | 6108 | 5006 |
| gel | 3656 | 0 | 0 | 2132 |
| water | 0 | 0 | 0 | 0 |
| other | 0 | 0 | 0 | 0 |

## Raw capture

PART columns give view, family, subgroup, eligible nodes, removed shadow calls and removed shadow primitives. TREE rows list original node, subgroup, instance count, triangle count per mesh and local bounding size. Identical TREE rows for later views are omitted. DATA gives absolute readings with the named family muted, except base which leaves every caster intact.

```text
TREE /root/Main/Islet/Kingdom6/Surface/Trees/@MultiMeshInstance3D@1750 town_bark 14 7422 (44.68083, 6.136837, 29.11011)
TREE /root/Main/Islet/Kingdom6/Surface/Trees/@MultiMeshInstance3D@1793 town_crown 14 11076 (45.27158, 5.758163, 29.52533)
TREE /root/Main/Islet/Kingdom6/Surface/Trees/@MultiMeshInstance3D@1794 town_bark 12 7422 (44.91833, 5.632218, 32.06836)
TREE /root/Main/Islet/Kingdom6/Surface/Trees/@MultiMeshInstance3D@1831 town_crown 12 11076 (45.60482, 5.270512, 32.5993)
TREE /root/Main/Islet/Kingdom6/Surface/Trees/@MultiMeshInstance3D@1832 town_bark 1 11796 (2.669957, 4.094249, 2.640524)
TREE /root/Main/Islet/Kingdom6/Surface/Trees/@MultiMeshInstance3D@1836 town_crown 1 2268 (6.982154, 3.681651, 6.918929)
TREE /root/Main/Islet/Kingdom6/Surface/Trees/@MultiMeshInstance3D@1837 town_bark 2 5224 (14.16198, 5.761761, 26.27329)
TREE /root/Main/Islet/Kingdom6/Surface/Trees/@MultiMeshInstance3D@1842 town_crown 2 4704 (15.8077, 4.512575, 27.95995)
TREE /root/Main/Islet/Kingdom6/Surface/Courtyard/Trees/@MultiMeshInstance3D@1866 town_bark 2 11796 (32.94581, 5.464603, 3.66888)
TREE /root/Main/Islet/Kingdom6/Surface/Courtyard/Trees/@MultiMeshInstance3D@1873 town_crown 2 2268 (38.20771, 5.26757, 9.063054)
TREE /root/Main/Islet/Kingdom6/Surface/Courtyard/Trees/@MultiMeshInstance3D@1874 town_bark 3 11796 (32.93116, 4.814117, 13.4822)
TREE /root/Main/Islet/Kingdom6/Surface/Courtyard/Trees/@MultiMeshInstance3D@1884 town_crown 3 2268 (37.95451, 4.493376, 18.04831)
TREE /root/Main/Islet/Kingdom6/Surface/Courtyard/Trees/@MultiMeshInstance3D@1885 town_bark 1 5224 (8.42956, 6.42979, 8.316793)
TREE /root/Main/Islet/Kingdom6/Surface/Courtyard/Trees/@MultiMeshInstance3D@1888 town_crown 1 4704 (10.40035, 4.588328, 10.31302)
TREE /root/Main/Islet/Kingdom6/Surface/Courtyard/Trees/@MultiMeshInstance3D@1889 town_bark 4 7422 (11.91443, 5.895843, 23.60802)
TREE /root/Main/Islet/Kingdom6/Surface/Courtyard/Trees/@MultiMeshInstance3D@1902 town_crown 4 11076 (12.81396, 5.385292, 24.4776)
TREE /root/Main/Islet/Kingdom6/Surface/Courtyard/Trees/@MultiMeshInstance3D@1903 town_bark 2 7422 (0.762509, 5.540611, 23.57756)
TREE /root/Main/Islet/Kingdom6/Surface/Courtyard/Trees/@MultiMeshInstance3D@1910 town_crown 2 11076 (1.628782, 4.963644, 24.43249)
TREE /root/Main/Islet/Valley/Mill_7/Trees/@MultiMeshInstance3D@10780 town_bark 1 7422 (0.746604, 5.148851, 0.747079)
TREE /root/Main/Islet/Valley/Mill_7/Trees/@MultiMeshInstance3D@10784 town_crown 1 11076 (1.655161, 4.572672, 1.565558)
TREE /root/Main/Islet/Valley/Mill_7/Trees/@MultiMeshInstance3D@10785 town_bark 1 7422 (0.616307, 4.478266, 0.638168)
TREE /root/Main/Islet/Valley/Mill_7/Trees/@MultiMeshInstance3D@10789 town_crown 1 11076 (1.316483, 4.000188, 1.340762)
TREE /root/Main/Islet/Valley/Mill_7/Trees/@MultiMeshInstance3D@10790 town_bark 1 11796 (3.264595, 5.129059, 3.223781)
TREE /root/Main/Islet/Valley/Mill_7/Trees/@MultiMeshInstance3D@10794 town_crown 1 2268 (8.53605, 4.612177, 8.448376)
TREE /root/Main/Islet/Valley/Timber_8/Trees/@MultiMeshInstance3D@11122 town_bark 4 7422 (24.74018, 6.381804, 16.98696)
TREE /root/Main/Islet/Valley/Timber_8/Trees/@MultiMeshInstance3D@11135 town_crown 4 11076 (25.66416, 5.853776, 17.73591)
TREE /root/Main/Islet/Valley/Timber_8/Trees/@MultiMeshInstance3D@11136 town_bark 1 11796 (3.040648, 5.129059, 2.99088)
TREE /root/Main/Islet/Valley/Timber_8/Trees/@MultiMeshInstance3D@11140 town_crown 1 2268 (7.94773, 4.612177, 7.840819)
TREE /root/Main/Islet/Valley/Pottery_9/Trees/@MultiMeshInstance3D@11466 town_bark 2 7422 (0.723821, 5.259487, 8.410135)
TREE /root/Main/Islet/Valley/Pottery_9/Trees/@MultiMeshInstance3D@11473 town_crown 2 11076 (1.54614, 4.760909, 9.174829)
TREE /root/Main/Islet/Valley/Pottery_9/Trees/@MultiMeshInstance3D@11474 town_bark 1 11796 (3.451636, 5.129059, 3.421016)
TREE /root/Main/Islet/Valley/Pottery_9/Trees/@MultiMeshInstance3D@11478 town_crown 1 2268 (9.028056, 4.612177, 8.96228)
INFO (1920, 1080) forward_plus distance=30.0 mode=1 split=0.27000001072884 fade=0.80000001192093
COLUMNS view pass mode cpu_ms gpu_ms draws shadow_draws shadow_primitives
PART gate building house 80 38 58840
PART gate building kit 131 40 203644
PART gate building blocks 18 8 112068
PART gate building boxes 67 30 94380
PART gate building furniture 95 29 33368
PART gate roads bridge 34 0 0
PART gate roads paving 6 2 19340
PART gate terrain ground 168 2 87936
PART gate tree forest 404 0 0
PART gate tree town_bark 16 12 527372
PART gate tree town_crown 16 12 679536
PART gate tree town_tree 0 0 0
PART gate tree palm_bark 10 0 0
PART gate tree palm_crown 10 0 0
PART gate grass sedge 0 0 0
PART gate grass blades 41 0 0
PART gate grass bloom 39 0 0
PART gate grass reed 15 0 0
PART gate grass fern 29 0 0
PART gate grass hedge 39 0 0
PART gate rock shore_stone 26 2 0
PART gate rock stones 36 0 0
PART gate rock scree 19 0 0
PART gate rock crag 16 0 0
PART gate actor hero 147 0 0
PART gate actor npc 401 31 8236
PART gate actor gel 49 3 3656
PART gate water water 0 0 0
PART gate other other 62 0 0
CHECK gate base=(209, 1828376) sum=(209, 1828376) residual=(0, 0)
DATA gate 0 base 2.067 7.493 504 209 1828376
DATA gate 0 building 1.511 7.074 359 64 1326076
DATA gate 0 base 1.546 7.232 504 209 1828376
DATA gate 0 roads 1.867 8.488 502 207 1809036
DATA gate 0 base 1.466 7.280 504 209 1828376
DATA gate 0 terrain 1.515 7.168 502 207 1740440
DATA gate 0 base 1.450 7.274 504 209 1828376
DATA gate 0 tree 1.498 6.721 480 185 621468
DATA gate 0 base 1.632 7.647 504 209 1828376
DATA gate 0 rock 1.791 7.577 502 207 1828376
DATA gate 0 base 1.551 7.252 504 209 1828376
DATA gate 0 actor 1.575 7.495 470 175 1816484
DATA gate 0 base 1.537 7.600 504 209 1828376
DATA gate 0 all 1.428 6.193 295 0 0
DATA gate 0 base 1.448 7.215 504 209 1828376
DATA gate 1 base 1.409 7.683 504 209 1828376
DATA gate 1 all 1.481 6.140 295 0 0
DATA gate 1 base 1.590 7.219 504 209 1828376
DATA gate 1 actor 1.577 7.214 470 175 1816484
DATA gate 1 base 1.626 7.205 504 209 1828376
DATA gate 1 rock 1.471 7.252 502 207 1828376
DATA gate 1 base 1.521 7.264 504 209 1828376
DATA gate 1 tree 1.531 6.711 480 185 621468
DATA gate 1 base 1.551 7.230 504 209 1828376
DATA gate 1 terrain 1.481 7.132 502 207 1740440
DATA gate 1 base 1.661 7.260 504 209 1828376
DATA gate 1 roads 1.550 7.212 502 207 1809036
DATA gate 1 base 1.629 7.214 504 209 1828376
DATA gate 1 building 1.608 7.104 359 64 1326076
DATA gate 1 base 1.698 7.242 504 209 1828376
DATA gate 2 base 1.778 7.277 504 209 1828376
DATA gate 2 building 1.719 7.117 359 64 1326076
DATA gate 2 base 1.642 7.255 504 209 1828376
DATA gate 2 roads 1.499 7.245 502 207 1809036
DATA gate 2 base 1.644 7.650 504 209 1828376
DATA gate 2 terrain 1.693 7.430 502 207 1740440
DATA gate 2 base 1.505 7.237 504 209 1828376
DATA gate 2 tree 1.681 6.730 480 185 621468
DATA gate 2 base 1.587 7.274 504 209 1828376
DATA gate 2 rock 1.656 7.280 502 207 1828376
DATA gate 2 base 1.601 7.282 504 209 1828376
DATA gate 2 actor 1.640 7.616 470 175 1816484
DATA gate 2 base 1.663 7.279 504 209 1828376
DATA gate 2 all 1.461 6.684 295 0 0
DATA gate 2 base 1.779 7.319 504 209 1828376
DATA gate 3 base 1.624 7.278 504 209 1828376
DATA gate 3 all 1.366 6.446 295 0 0
DATA gate 3 base 1.648 7.601 504 209 1828376
DATA gate 3 actor 1.478 7.277 470 175 1816484
DATA gate 3 base 1.625 7.702 504 209 1828376
DATA gate 3 rock 1.548 7.573 502 207 1828376
DATA gate 3 base 1.644 7.294 504 209 1828376
DATA gate 3 tree 1.443 6.711 480 185 621468
DATA gate 3 base 1.451 7.282 504 209 1828376
DATA gate 3 terrain 1.513 7.197 502 207 1740440
DATA gate 3 base 1.347 7.281 504 209 1828376
DATA gate 3 roads 1.547 7.281 502 207 1809036
DATA gate 3 base 1.640 7.302 504 209 1828376
DATA gate 3 building 1.573 7.186 359 64 1326076
DATA gate 3 base 1.538 7.313 504 209 1828376
DATA gate 4 base 1.466 7.280 504 209 1828376
DATA gate 4 building 1.595 7.569 359 64 1326076
DATA gate 4 base 1.534 7.275 504 209 1828376
DATA gate 4 roads 1.430 7.247 502 207 1809036
DATA gate 4 base 1.203 7.257 504 209 1828376
DATA gate 4 terrain 1.543 7.152 502 207 1740440
DATA gate 4 base 1.681 7.617 504 209 1828376
DATA gate 4 tree 1.460 6.716 480 185 621468
DATA gate 4 base 1.517 7.765 504 209 1828376
DATA gate 4 rock 1.641 7.761 502 207 1828376
DATA gate 4 base 1.534 7.303 504 209 1828376
DATA gate 4 actor 1.331 7.710 470 175 1816484
DATA gate 4 base 1.565 7.635 504 209 1828376
DATA gate 4 all 1.438 6.596 295 0 0
DATA gate 4 base 1.592 7.795 504 209 1828376
PART street building house 80 56 204884
PART street building kit 131 37 193560
PART street building blocks 18 7 111496
PART street building boxes 67 21 83304
PART street building furniture 95 39 45748
PART street roads bridge 34 4 10552
PART street roads paving 6 2 38104
PART street terrain ground 168 3 96128
PART street tree forest 393 0 0
PART street tree town_bark 16 10 487236
PART street tree town_crown 16 12 637500
PART street tree town_tree 0 0 0
PART street tree palm_bark 10 0 0
PART street tree palm_crown 10 0 0
PART street grass sedge 0 0 0
PART street grass blades 41 0 0
PART street grass bloom 39 0 0
PART street grass reed 15 0 0
PART street grass fern 29 0 0
PART street grass hedge 39 0 0
PART street rock shore_stone 26 2 1764
PART street rock stones 36 0 0
PART street rock scree 19 0 0
PART street rock crag 16 0 0
PART street actor hero 147 0 0
PART street actor npc 401 0 0
PART street actor gel 48 0 0
PART street water water 0 0 0
PART street other other 62 0 0
CHECK street base=(193, 1910276) sum=(193, 1910276) residual=(0, 0)
DATA street 0 base 1.773 7.156 432 193 1910276
DATA street 0 building 1.491 6.505 272 33 1271284
DATA street 0 base 1.477 6.755 432 193 1910276
DATA street 0 roads 1.270 6.750 426 187 1861620
DATA street 0 base 1.546 6.763 432 193 1910276
DATA street 0 terrain 1.411 7.074 429 190 1814148
DATA street 0 base 1.418 6.761 432 193 1910276
DATA street 0 tree 1.345 6.560 410 171 785540
DATA street 0 base 1.674 7.203 432 193 1910276
DATA street 0 rock 1.303 7.090 430 191 1908512
DATA street 0 base 1.452 7.412 432 193 1910276
DATA street 0 all 1.348 5.810 239 0 0
DATA street 0 base 1.323 6.760 432 193 1910276
DATA street 1 base 1.420 7.305 432 193 1910276
DATA street 1 all 1.345 5.432 239 0 0
DATA street 1 base 1.449 7.307 432 193 1910276
DATA street 1 rock 1.975 7.344 430 191 1908512
DATA street 1 base 1.426 7.227 432 193 1910276
DATA street 1 tree 1.652 6.734 410 171 785540
DATA street 1 base 1.399 6.760 432 193 1910276
DATA street 1 terrain 1.411 6.692 429 190 1814148
DATA street 1 base 1.381 6.765 432 193 1910276
DATA street 1 roads 1.434 6.757 426 187 1861620
DATA street 1 base 1.357 6.764 432 193 1910276
DATA street 1 building 1.364 6.233 272 33 1271284
DATA street 1 base 1.366 6.774 432 193 1910276
DATA street 2 base 1.401 6.751 432 193 1910276
DATA street 2 building 1.401 6.231 272 33 1271284
DATA street 2 base 1.551 7.008 432 193 1910276
DATA street 2 roads 1.508 6.748 426 187 1861620
DATA street 2 base 1.956 6.786 432 193 1910276
DATA street 2 terrain 1.596 6.708 429 190 1814148
DATA street 2 base 1.693 6.789 432 193 1910276
DATA street 2 tree 1.437 6.182 410 171 785540
DATA street 2 base 1.480 6.778 432 193 1910276
DATA street 2 rock 1.300 6.765 430 191 1908512
DATA street 2 base 1.445 6.782 432 193 1910276
DATA street 2 all 1.413 5.441 239 0 0
DATA street 2 base 1.281 7.066 432 193 1910276
DATA street 3 base 1.394 6.776 432 193 1910276
DATA street 3 all 1.391 5.446 239 0 0
DATA street 3 base 1.326 6.759 432 193 1910276
DATA street 3 rock 1.415 6.994 430 191 1908512
DATA street 3 base 1.565 6.771 432 193 1910276
DATA street 3 tree 1.478 6.187 410 171 785540
DATA street 3 base 1.433 7.013 432 193 1910276
DATA street 3 terrain 1.385 6.716 429 190 1814148
DATA street 3 base 1.500 6.788 432 193 1910276
DATA street 3 roads 1.408 6.763 426 187 1861620
DATA street 3 base 1.425 7.009 432 193 1910276
DATA street 3 building 1.740 6.282 272 33 1271284
DATA street 3 base 1.253 6.791 432 193 1910276
DATA street 4 base 1.378 6.793 432 193 1910276
DATA street 4 building 1.344 6.265 272 33 1271284
DATA street 4 base 1.465 6.812 432 193 1910276
DATA street 4 roads 1.501 6.784 426 187 1861620
DATA street 4 base 1.585 7.061 432 193 1910276
DATA street 4 terrain 1.450 6.686 429 190 1814148
DATA street 4 base 1.289 6.789 432 193 1910276
DATA street 4 tree 1.309 6.201 410 171 785540
DATA street 4 base 1.535 7.121 432 193 1910276
DATA street 4 rock 1.363 6.772 430 191 1908512
DATA street 4 base 1.415 7.030 432 193 1910276
DATA street 4 all 1.370 5.515 239 0 0
DATA street 4 base 1.525 6.795 432 193 1910276
PART court building house 80 31 98744
PART court building kit 131 35 193928
PART court building blocks 18 5 84172
PART court building boxes 67 23 58620
PART court building furniture 95 26 39500
PART court roads bridge 34 0 0
PART court roads paving 6 1 216
PART court terrain ground 168 2 87936
PART court tree forest 406 0 0
PART court tree town_bark 16 13 598192
PART court tree town_crown 16 13 736248
PART court tree town_tree 0 0 0
PART court tree palm_bark 10 0 0
PART court tree palm_crown 10 0 0
PART court grass sedge 0 0 0
PART court grass blades 41 0 0
PART court grass bloom 39 0 0
PART court grass reed 15 0 0
PART court grass fern 29 0 0
PART court grass hedge 39 0 0
PART court rock shore_stone 26 0 0
PART court rock stones 36 0 0
PART court rock scree 19 0 0
PART court rock crag 16 0 0
PART court actor hero 147 0 0
PART court actor npc 392 24 6108
PART court actor gel 48 0 0
PART court water water 0 0 0
PART court other other 62 0 0
CHECK court base=(173, 1903664) sum=(173, 1903664) residual=(0, 0)
DATA court 0 base 1.327 5.772 288 173 1903664
DATA court 0 building 1.349 5.496 168 53 1428700
DATA court 0 base 1.011 5.764 288 173 1903664
DATA court 0 roads 1.246 5.787 287 172 1903448
DATA court 0 base 1.248 5.818 288 173 1903664
DATA court 0 terrain 1.300 5.983 286 171 1815728
DATA court 0 base 1.050 5.767 288 173 1903664
DATA court 0 tree 1.029 5.036 262 147 569224
DATA court 0 base 0.950 5.805 288 173 1903664
DATA court 0 actor 1.111 5.787 264 149 1897556
DATA court 0 base 0.970 5.791 288 173 1903664
DATA court 0 all 0.940 4.663 115 0 0
DATA court 0 base 0.994 5.768 288 173 1903664
DATA court 1 base 0.986 5.776 288 173 1903664
DATA court 1 all 0.908 4.680 115 0 0
DATA court 1 base 1.090 5.783 288 173 1903664
DATA court 1 actor 1.188 5.780 264 149 1897556
DATA court 1 base 1.271 6.041 288 173 1903664
DATA court 1 tree 1.079 5.102 262 147 569224
DATA court 1 base 1.264 6.204 288 173 1903664
DATA court 1 terrain 1.187 5.677 286 171 1815728
DATA court 1 base 1.316 5.777 288 173 1903664
DATA court 1 roads 1.182 5.789 287 172 1903448
DATA court 1 base 1.186 5.793 288 173 1903664
DATA court 1 building 1.111 5.527 168 53 1428700
DATA court 1 base 1.075 5.785 288 173 1903664
DATA court 2 base 1.180 5.787 288 173 1903664
DATA court 2 building 1.105 5.526 168 53 1428700
DATA court 2 base 1.274 5.775 288 173 1903664
DATA court 2 roads 1.079 5.804 287 172 1903448
DATA court 2 base 1.032 5.795 288 173 1903664
DATA court 2 terrain 0.983 5.714 286 171 1815728
DATA court 2 base 0.994 5.784 288 173 1903664
DATA court 2 tree 1.023 5.066 262 147 569224
DATA court 2 base 1.022 5.800 288 173 1903664
DATA court 2 actor 1.020 5.808 264 149 1897556
DATA court 2 base 0.952 5.770 288 173 1903664
DATA court 2 all 0.910 4.673 115 0 0
DATA court 2 base 1.157 5.792 288 173 1903664
DATA court 3 base 1.118 5.817 288 173 1903664
DATA court 3 all 1.021 4.720 115 0 0
DATA court 3 base 1.121 5.812 288 173 1903664
DATA court 3 actor 1.113 5.781 264 149 1897556
DATA court 3 base 1.072 5.782 288 173 1903664
DATA court 3 tree 1.052 5.055 262 147 569224
DATA court 3 base 1.170 5.809 288 173 1903664
DATA court 3 terrain 1.180 5.700 286 171 1815728
DATA court 3 base 1.375 5.810 288 173 1903664
DATA court 3 roads 1.243 5.804 287 172 1903448
DATA court 3 base 1.100 5.808 288 173 1903664
DATA court 3 building 1.262 5.561 168 53 1428700
DATA court 3 base 1.110 5.808 288 173 1903664
DATA court 4 base 1.261 5.772 288 173 1903664
DATA court 4 building 1.077 5.529 168 53 1428700
DATA court 4 base 1.110 5.776 288 173 1903664
DATA court 4 roads 1.043 5.792 287 172 1903448
DATA court 4 base 1.185 5.819 288 173 1903664
DATA court 4 terrain 1.119 5.683 286 171 1815728
DATA court 4 base 1.045 5.816 288 173 1903664
DATA court 4 tree 1.364 5.067 262 147 569224
DATA court 4 base 1.191 5.769 288 173 1903664
DATA court 4 actor 1.148 5.777 264 149 1897556
DATA court 4 base 1.120 5.779 288 173 1903664
DATA court 4 all 1.066 4.672 115 0 0
DATA court 4 base 1.285 5.791 288 173 1903664
PART bridge building house 80 42 68712
PART bridge building kit 131 34 139728
PART bridge building blocks 18 8 97768
PART bridge building boxes 67 26 69732
PART bridge building furniture 95 33 41272
PART bridge roads bridge 34 5 19288
PART bridge roads paving 6 2 19340
PART bridge terrain ground 168 2 87936
PART bridge tree forest 408 0 0
PART bridge tree town_bark 16 9 323952
PART bridge tree town_crown 16 9 382152
PART bridge tree town_tree 0 0 0
PART bridge tree palm_bark 10 3 42264
PART bridge tree palm_crown 10 5 125840
PART bridge grass sedge 0 0 0
PART bridge grass blades 41 0 0
PART bridge grass bloom 39 0 0
PART bridge grass reed 15 0 0
PART bridge grass fern 29 0 0
PART bridge grass hedge 39 0 0
PART bridge rock shore_stone 26 6 158124
PART bridge rock stones 36 0 0
PART bridge rock scree 19 0 0
PART bridge rock crag 16 0 0
PART bridge actor hero 147 0 0
PART bridge actor npc 392 27 5006
PART bridge actor gel 48 3 2132
PART bridge water water 0 0 0
PART bridge other other 62 0 0
CHECK bridge base=(214, 1583246) sum=(214, 1583246) residual=(0, 0)
DATA bridge 0 base 1.232 7.097 527 214 1583246
DATA bridge 0 building 1.174 6.872 384 71 1166034
DATA bridge 0 base 1.424 7.106 527 214 1583246
DATA bridge 0 roads 1.404 7.081 520 207 1544618
DATA bridge 0 base 1.389 7.388 527 214 1583246
DATA bridge 0 terrain 1.435 6.989 525 212 1495310
DATA bridge 0 base 1.532 7.190 527 214 1583246
DATA bridge 0 tree 1.642 6.820 501 188 709038
DATA bridge 0 base 1.900 7.188 527 214 1583246
DATA bridge 0 rock 2.701 7.165 521 208 1425122
DATA bridge 0 base 3.018 7.484 527 214 1583246
DATA bridge 0 actor 2.898 7.125 497 184 1576108
DATA bridge 0 base 2.801 7.455 527 214 1583246
DATA bridge 0 all 1.681 6.247 313 0 0
DATA bridge 0 base 1.839 7.406 527 214 1583246
DATA bridge 1 base 1.723 7.134 527 214 1583246
DATA bridge 1 all 1.718 6.461 313 0 0
DATA bridge 1 base 1.495 7.152 527 214 1583246
DATA bridge 1 actor 1.781 7.179 497 184 1576108
DATA bridge 1 base 1.349 7.128 527 214 1583246
DATA bridge 1 rock 1.211 7.105 521 208 1425122
DATA bridge 1 base 1.328 7.092 527 214 1583246
DATA bridge 1 tree 1.153 6.715 501 188 709038
DATA bridge 1 base 1.392 7.113 527 214 1583246
DATA bridge 1 terrain 1.254 6.944 525 212 1495310
DATA bridge 1 base 1.467 7.170 527 214 1583246
DATA bridge 1 roads 1.371 7.126 520 207 1544618
DATA bridge 1 base 1.444 7.223 527 214 1583246
DATA bridge 1 building 1.283 6.998 384 71 1166034
DATA bridge 1 base 1.495 7.211 527 214 1583246
DATA bridge 2 base 1.276 7.221 527 214 1583246
DATA bridge 2 building 1.227 7.005 384 71 1166034
DATA bridge 2 base 1.205 7.223 527 214 1583246
DATA bridge 2 roads 1.232 7.171 520 207 1544618
DATA bridge 2 base 1.335 7.252 527 214 1583246
DATA bridge 2 terrain 1.238 7.100 525 212 1495310
DATA bridge 2 base 1.307 7.559 527 214 1583246
DATA bridge 2 tree 1.432 7.123 501 188 709038
DATA bridge 2 base 1.278 7.190 527 214 1583246
DATA bridge 2 rock 1.369 7.156 521 208 1425122
DATA bridge 2 base 1.378 7.226 527 214 1583246
DATA bridge 2 actor 1.457 7.192 497 184 1576108
DATA bridge 2 base 1.318 7.216 527 214 1583246
DATA bridge 2 all 1.273 6.309 313 0 0
DATA bridge 2 base 1.391 7.136 527 214 1583246
DATA bridge 3 base 1.473 7.092 527 214 1583246
DATA bridge 3 all 1.104 6.271 313 0 0
DATA bridge 3 base 1.266 7.141 527 214 1583246
DATA bridge 3 actor 1.079 7.123 497 184 1576108
DATA bridge 3 base 1.362 7.097 527 214 1583246
DATA bridge 3 rock 1.291 7.084 521 208 1425122
DATA bridge 3 base 1.247 7.138 527 214 1583246
DATA bridge 3 tree 1.341 6.760 501 188 709038
DATA bridge 3 base 1.378 7.147 527 214 1583246
DATA bridge 3 terrain 1.362 6.961 525 212 1495310
DATA bridge 3 base 1.498 7.137 527 214 1583246
DATA bridge 3 roads 1.292 7.111 520 207 1544618
DATA bridge 3 base 1.308 7.137 527 214 1583246
DATA bridge 3 building 1.243 6.935 384 71 1166034
DATA bridge 3 base 1.478 7.113 527 214 1583246
DATA bridge 4 base 1.332 7.112 527 214 1583246
DATA bridge 4 building 1.304 6.956 384 71 1166034
DATA bridge 4 base 1.257 7.139 527 214 1583246
DATA bridge 4 roads 1.198 7.111 520 207 1544618
DATA bridge 4 base 1.341 7.366 527 214 1583246
DATA bridge 4 terrain 1.347 6.974 525 212 1495310
DATA bridge 4 base 1.418 7.182 527 214 1583246
DATA bridge 4 tree 1.276 6.764 501 188 709038
DATA bridge 4 base 1.586 7.546 527 214 1583246
DATA bridge 4 rock 1.463 7.524 521 208 1425122
DATA bridge 4 base 1.228 7.206 527 214 1583246
DATA bridge 4 actor 1.503 7.181 497 184 1576108
DATA bridge 4 base 1.266 7.283 527 214 1583246
DATA bridge 4 all 1.141 6.346 313 0 0
DATA bridge 4 base 1.531 7.340 527 214 1583246
```
