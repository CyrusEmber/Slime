# Trial 2 — Local short waves

Pending playtest. The baseline is `opt1_b`. The candidate is `opt2_b`. The first experiment (`opt2_a_sunset`) left large smooth pools. The candidate uses smaller patches with a residual ripple in quiet water. The pattern moves at 0.38 m/s with the longest short wave's heading. The local slope multiplier ranges from 0.24 to 1.14 and tends to one in the distance. The multiplier acts before both the resolved and unresolved slope calculations. Wave inputs, lighting, optics and interaction code are unchanged.

## Matched motion

Use the 41 sunset samples at 50 ms intervals from [trial 1](trial-1.md) and the same camera for the candidate. Exclude the direct sun path. Sample x 40–359 and 720–1199 at y 320–679. Split each strip into 80 × 40 px cells. Measure mean absolute display luma change across two vertical pixels inside each cell. For each row and frame divide the 90th percentile of this measure by the 10th percentile. Larger ratios indicate more variation at comparable distances.

| Measurement | Trial 1 | Trial 2 |
|---|---:|---:|
| Median luma outside the sun path, 0–255 | 101.82 | 101.60 |
| Median ratio within a row | 1.86 | 2.68 |
| Local variation P10 / P90 | 3.22 / 9.96 | 1.77 / 8.72 |
| Distant frame change P99, same region as trial 1 | 36.42 | 36.05 |
| Reef depth span / foam contrast | 0.2963 / 0.1958 | 0.2952 / 0.1972 |

At y 360–399 in the first frame, detail in the cell starting at x 800 falls from 13.07 to 4.31. The cell at x 1120 stays near 7.3. After 1.5 seconds the first matches the control at 6.09 and the second falls from 6.91 to 2.20. The visible difference comes mainly from quieter patches. The direct highlight can still form a broad band.

## Checks and limitations

- Compare `opt2_control_pan` to `opt2_b_pan` in the local `opt2_b/water.html` viewer. The temporary control bypassed only the new multiplier, keeping the current slime setup in both runs. The bow and wake remain visible as the camera pans.
- The five focused tests, cruise and reflection gate passed. Both release runs failed the existing 20 mm check through tick 93. Both reached 19.89 mm in that window and 21.18 mm later. The visible rim rose 4.64 px in both. The slime setup changed since the original trial 1 capture. Leave the physics and thresholds unchanged.
- Both rounds missed the same 20 island shot targets. No new misses. Standard candidate frame times were 5.44–7.11 ms. Repeated planar timings were noisy. At 35° auto the control and candidate measured 9.72 and 8.43 ms respectively. At 50° auto they measured 9.99 and 5.38 ms. These runs do not establish a performance improvement.
