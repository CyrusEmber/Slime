# ForestHLOD moving selection · 2026-12-25

## Cold-start verification

The current runner takes control before the first automatic process tick. It requires all production levels to be unselected, initializes its own history to -1, checks the first selection, then warms up with automatic forest processing disabled. It continues the independent history across all six paths. The cache now checks pose, projection and viewport height even within one frame.

The follow-up run checked all 1,458 initial levels in 44 controllers and 1,602,342 levels overall with zero differences. The 1,080 timed steps averaged 0.420 ms (P50 0.370, P95 0.888). Road P95 was 1.043 ms and summit P95 was 0.971 ms. This is a standalone verification run. Earlier measurements below used the previous warm-up protocol.

## Production single-pass guard

Production now uses the tight motion bound. A full traversal projects each tree once. An interior depth margin over 0.002 m certifies the existing level. Otherwise use the exact pixel comparisons, then compute the margin against the resulting level. Keep the smallest margin and radial lead across the cell. A skip preserves the anchor. Orthographic and non-rigid views clear the guard.

### Same-process road and summit comparison (ms)

After a warm-up visit on each route, run three ABBA blocks (A single pass, B previous tight implementation). Each timed visit has 60 moving frames. Reset the motion bound at the starting pose, using the same live batches, level history and independent reference. Pool 360 samples per implementation per route.

| Selector | Route | Mean | P50 | P95 | Below 0.5 ms |
| --- | --- | ---: | ---: | ---: | ---: |
| Two passes | summit | 0.462 | 0.424 | 0.742 | 237/360 |
| Two passes | road | 0.658 | 0.665 | 1.091 | 117/360 |
| Single pass | summit | 0.478 | 0.453 | 0.761 | 219/360 |
| Single pass | road | 0.648 | 0.654 | 0.985 | 116/360 |

Road P95 fell 9.7%. Summit P95 rose 0.019 ms (2.6%), so this comparison does not show a summit gain. The two selectors shared a temporary benchmark subclass. The previous variant ran its original early-exit scan and fallback. The single-pass variant called production. The paired check covered 2,312,388 levels including warm-up and resets. Both capture runs checked 2,125,764 each and both standalone runs checked 1,600,884 each. All five runs matched the strict reference at every step. No difference above the mean RGB threshold of 16/255 was apparent outside the HUD in six matched screenshots (rounded to 0.001% of pixels).

### Separate six-route runs (ms)

| Selector | Route | Mean | P50 | P95 | Below 0.5 ms |
| --- | --- | ---: | ---: | ---: | ---: |
| P0 with captures | all | 0.803 | 0.833 | 1.198 | 185/1080 |
| P0 with captures | wild | 0.862 | 0.890 | 1.268 | 77/720 |
| P0 with captures | summit | 0.804 | 0.871 | 1.167 | 25/180 |
| P0 with captures | road | 0.956 | 0.971 | 1.352 | 6/180 |
| Fused with captures | all | 0.388 | 0.348 | 0.791 | 813/1080 |
| Fused with captures | wild | 0.473 | 0.434 | 0.842 | 454/720 |
| Fused with captures | summit | 0.460 | 0.423 | 0.834 | 110/180 |
| Fused with captures | road | 0.571 | 0.567 | 0.920 | 75/180 |
| Two-pass without captures | all | 0.417 | 0.340 | 0.887 | 786/1080 |
| Two-pass without captures | wild | 0.492 | 0.423 | 0.944 | 436/720 |
| Two-pass without captures | summit | 0.532 | 0.472 | 0.987 | 100/180 |
| Two-pass without captures | road | 0.646 | 0.659 | 1.071 | 56/180 |
| Fused without captures | all | 0.455 | 0.383 | 0.934 | 748/1080 |
| Fused without captures | wild | 0.532 | 0.464 | 1.004 | 405/720 |
| Fused without captures | summit | 0.536 | 0.477 | 1.119 | 95/180 |
| Fused without captures | road | 0.705 | 0.728 | 1.084 | 47/180 |

The first pair compares the previous game with the new game. Media passes occur between routes, outside the timer. The second pair compares the prior experimental guard and integrated selector in separate processes. Host load varies between runs. Use the interleaved comparison above to isolate the traversal change. The 0.5 ms target is not a P95 guarantee.

Gallery `screenshots/temporary/性能调试/20261225-174100-森林单遍选档` compares v1-base with v2-fused.

## Earlier P0 and experimental runs

The initial integration shipped two P0 changes. Precompute both inclusive stay limits in Float64 for the original 180/85/42/18 pixel cuts and 9% margin. Cache the active camera transform, projection scale, corner cosine and projection mode for the traversal. Each controller uses its own global transform. Repeated manual updates on the same controller refresh the sample.

## CPU per moving frame (ms)

| Scope | Variant | Mean | P50 | P95 | Below 0.5 ms |
| --- | --- | ---: | ---: | ---: | ---: |
| all | Original | 1.052 | 1.107 | 1.502 | 16/1080 |
| all | P0 | 0.822 | 0.851 | 1.274 | 197/1080 |
| all | P0 + broad guard | 0.657 | 0.592 | 1.233 | 408/1080 |
| all | P0 + tight guard | 0.453 | 0.382 | 0.916 | 768/1080 |
| all | Tight repeat | 0.471 | 0.401 | 0.960 | 726/1080 |
| wild | Original | 1.073 | 1.121 | 1.565 | 6/720 |
| wild | P0 | 0.904 | 0.907 | 1.334 | 59/720 |
| wild | P0 + broad guard | 0.751 | 0.673 | 1.285 | 178/720 |
| wild | P0 + tight guard | 0.534 | 0.461 | 1.008 | 415/720 |
| wild | Tight repeat | 0.557 | 0.476 | 1.018 | 381/720 |

| Route P50 | Original | P0 | P0 + broad guard | P0 + tight guard | Tight repeat |
| --- | ---: | ---: | ---: | ---: | ---: |
| dense | 1.121 | 0.900 | 0.505 | 0.376 | 0.415 |
| edge | 1.095 | 0.835 | 0.971 | 0.412 | 0.441 |
| summit | 1.104 | 0.929 | 0.872 | 0.506 | 0.504 |
| road | 1.216 | 1.025 | 0.723 | 0.726 | 0.700 |
| gate | 1.101 | 0.732 | 0.263 | 0.292 | 0.275 |
| court | 1.063 | 0.522 | 0.445 | 0.268 | 0.294 |

The road and summit are the main exceptions in the first tight run. A pooled median below 0.5 ms does not guarantee a frame budget. Compare the wild routes separately to avoid masking their cost with the cheaper town routes.

## Experiment

Both guards use the smallest depth margin to either hysteresis boundary across the trees in a controller. Keep the last complete scan as the anchor across skips. The broad variant bounds displacement by the cell center movement plus the matrix difference Frobenius norm times the local radius, requiring unchanged vertical scale. The retained tight variant bounds forward depth and radial distance separately, accounts for vertical scale changes and discounts the forward bound only by the minimum radial lead across the whole cell. It includes a numerical cushion. Uncertain cells require scanning. The original tight experiment repeated selection work near a threshold. Orthographic and non-rigid views bypass the tight path.

## Measurement and replay

Godot 4.7.2 Forward+, RTX 3060 Ti, 1920×1080, 30 m shadows. Play seed 2485, weather seed 5821, sunset preset at 14:00. Warm up 250 frames and pause simulation. Run 44 controllers with 1,458 trees. Each of six camera paths uses three visits, 22 settling frames and 60 timed moving steps per visit. Wild includes dense, edge, summit and road. Pool individual frames, using the upper middle sample for P50 and nearest rank for P95. Separate processes can vary with host load.

Time only the loop calling ForestHLOD._process, including batch changes. After timing, independently project every tree and advance its own reference history with the original strict comparisons. Each initial run checked 2,125,764 levels including resets and matched capture passes, with zero mismatches. The follow-up omits media passes and checked 1,600,884 levels with zero mismatches. Its guard skipped 186,468 of 266,814 tree visits on the road (69.9%) versus 259,699 of 266,814 in the court (97.3%), including resets.

Run the hidden GPU runner with `python tools/capture.py --fixed-fps 60 --quit-after 2600 --script res://tools/profile_forest_selection.gd` to test the integrated selector. Require 18 PROFILE rows, nonzero initial and total FOREST counts, and zero mismatches. The comparison variants and the former `--tight` switch have been retired. Gallery under `screenshots/temporary/性能调试/20261225-172313-森林选档CPU` contains v1-base, v2-p0, v3-p1 and v4-tight in table order.
