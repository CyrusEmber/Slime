# Sunset revision after trial 4

Pending playtest. Compare `opt4_d` to `opt5_e`. Exposure, resolution, camera settings in play, wave count, foam and buoyancy settings stayed fixed. Use the local `water.html` for a draggable still and three matched replays.

1. `opt5_a` reduces the sky fill and body scatter on deep water looking towards a low sun. A warm region follows the reflected direction around the key. The adjustment recedes under cloud and when looking down.
2. `opt5_b` adds a second harmonic to each displaced wave. For phase sine s, use `s + c (s² − 0.5)` with c below 0.5 to steepen the crest. The height cap remains 6 cm. A single sample towards the light estimates nearby swell masking. It cannot see distant wave occluders.
3. `opt5_d` concentrates short slopes on convex faces and adds a brighter horizontal region around the sun. Its broad reflection still looked soft. `opt5_e` steepens the edge of the resolved highlight and adds a filtered second harmonic to fine ripples. Pixel-scale normal variance softens the response in the distance. No screen sharpening or depth of field was added.

## Close-ups

Start with the [trial 1](trial-1.md) sunset setup at phase 1.75. Rotate the horizontal sun heading by −0.038 radians about Y, then add the downward component before aiming. Use camera heights 0.65 and 0.42 m, downward components 0.31 and 0.30 and vertical FOVs 12° and 10°. The heights below identify these two views.

Use display luma on x 160–839, y 200–519. In each column find local peaks above 135. Use the higher of the two minima within 15 pixels either side as the local base. Require prominence over 45. Report median pixel count above half prominence and median interpolated 90% to 10% edge distance across both sides. The detected peaks vary between images.

| Width / edge distance in px | 0.65 m | 0.42 m |
|---|---:|---:|
| Trial 4 | 7 / 3.96 | 16 / 6.77 |
| Sunset fill | 8 / 4.72 | 16 / 6.89 |
| Crest shape and masking | 8 / 4.51 | 15 / 6.79 |
| Initial detail pass | 5 / 4.19 | 14 / 7.79 |
| Revised detail | 3 / 3.47 | 12 / 4.26 |

On the initial detail pass, disabling either mirror blur or glow left both median widths unchanged. A much narrower reflection produced one-pixel outlines at 0.65 m. The retained version keeps broader cores with a steeper falloff.

## Motion and regression checks

Use [trial 4](trial-4.md) masks and sampling. Off-path luma in the [trial 2](trial-2.md) sunset strips fell from 99.13 to 47.38. Distant P99 change fell from 34.35 to 22.05. Sun path P99 change rose from 106.58 to 128.06 at rest and 113.69 to 129.68 with the swimmer. No isolated bright pixels met the trial 4 test. Check the stronger sparkle in motion.

Weather and five water checks, planar switching, cruise and release passed. Beach and rock sample spans changed from 0.11946 to 0.11438 m. Reef depth span and foam contrast measured 0.2910 and 0.1994. At 35° the mirror off, auto and on timings were 4.78, 9.21 and 8.15 ms. At 50° they were 3.91, 1.55 and 3.19 ms. Timings varied between runs. Both rounds missed the same 20 island reference targets.
