# Sheltered spawn measurements

Godot 4.7.2 Forward+, RTX 5070, 3840 × 2160. The hidden test used the opening follow camera in `test_mainland_play.gd --real --lip`, seed 2485. The player settled at approximately (-218.05, 0.60, 83.02). The earlier HUD screenshot at (-89.79, 0.59, 132.77) is a different location.

Each run warmed up for 75 frames after setting the camera and timed 600 rendered frames with the normal simulation clock. The baseline loaded the previous versions of the affected scripts from a temporary resource pack while preserving other workspace changes. Physics priority markers bracketed the node callbacks. Each timing below is the median in milliseconds for one run. The physics interval starts at physics_frame and ends at process_frame. It includes engine and script work. The HUD uses a different reporting window.

| Run | FPS | Physics samples | Valley wildlife | Resources | Colony | Physics median | Physics P95 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Before 1 | 65.81 | 544 | 0.403 | 0.517 | 0.735 | 5.760 | 7.419 |
| After 1 | 63.57 | 566 | 0.370 | 0.475 | 0.543 | 5.478 | 7.969 |
| After 2 | 62.55 | 570 | 0.368 | 0.480 | 0.558 | 5.616 | 7.995 |
| Before 2 | 60.01 | 587 | 0.468 | 0.683 | 0.869 | 6.551 | 8.993 |

The mean of the two run medians fell from 0.436 to 0.369 ms for wildlife, 0.600 to 0.478 ms for resources and 0.802 to 0.551 ms for colony. Resources includes the inventory and interaction UI. Colony includes farming and other settlement logic. The physics P95 varied between runs. Other workloads shared this machine and the two baseline FPS measurements span both optimized runs. The measured 62.91 to 63.06 mean FPS change is inconclusive.

In a separate 60 Hz fixed-step diagnostic, 12 of 27 sleeping loose bodies were remote and above the conservative water bound. The others retained their probes. In the movement capture, 60 of 61 plots were ripe and 9 of 11 active meadow actors already slept under ActorLOD. The visual comparison uses the temporary board `渲染/20261226-224148-后台模拟`, with 4K stills and 1080p clips encoded from 4K captures.

Both captures followed the same positions at frames 0, 12, 24, 36 and 48. Outside the HUD and lower margin the largest per-channel difference was 3/255 in the two stills. The first capture recorded one shadow draw throughout. A repeat with the previous simulation scripts in the current workspace reproduced the newer capture's 1, 7, 7, 7, 7 shadow counts. The opening camera does not show the distant crops or animals directly.

## Regression checks

The focused background simulation check covers rising water, sleeping and moving probes, same-count item replacement, offscreen maturation, partial harvest, regrowth and pickup relocation. Wildlife checks compare the active groups against the original radius after crossing negative cell boundaries and teleporting.

Five broader integration tests failed. Loading the previous scripts in a temporary pack reproduced the same 33 failing assertions across the five tests. These remain open.

| Test | First failing check |
| --- | --- |
| chia_gel | natural_soak |
| homestead | mixed_substrate |
| foraging | six_plus_one |
| action_audio | swim_push |
| survival_transactions | oil_reached |
