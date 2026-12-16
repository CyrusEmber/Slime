# Trial 3 — Directional short waves

Pending playtest. Compare `opt2_b` and `opt3_d` on the same sunset and moving-camera swim sequences as [trial 2](trial-2.md).

## Spectrum

The shading waves use a band-limited approximation of the short-wave branch of [Elfouhaily et al.](https://doi.org/10.1029/97JC00467). There is no wind-speed or fetch calibration. The original swell continues to move the mesh. Use a fixed seed, wavelengths of 0.018–0.48 m and four equal intervals in log wavenumber. Within each interval, stratify three wavenumbers and pair them with three 60° sectors centered on the wind and ±60°. Preserve the longest short wave's heading to keep trial 2's patches in place.

For k in rad/m, phase speed c in m/s follows `c² = g/k + 0.000074 k`. The minimum occurs at `km = sqrt(g / 0.000074)`. In log k, slope variance is weighted by the curvature spectrum. Use the relative short-wave weight `exp(-0.25 (k/km - 1)²) / c` and a fixed directional weight `1 + 0.30 cos(2θ)` at each sector center. Equal cell widths cancel in the normalization. Convert each cell's variance v to amplitude `sqrt(2v) / k` in metres. The sum of pre-gust slope variances changed from 0.001753195 to 0.001753200 at full strength.

The initial spectrum produced a visible lattice around the sun. Changing headings alone left repeated crossings. The selected version reduces the length scale of the existing phase distortion from 11.8 to 4.8 cm and its coefficient from 5.5 to 3.5 cm. It keeps the 24 shader components, sample count and texture memory unchanged. The same resolved slopes and residual variance feed reflection and roughness.

## Matched observations

For the foreground, measure the vertical first difference of display luma at x 720–1189 and y 420–679 across 41 sunset frames. Average the product at each horizontal pixel separation and divide by the zero-lag mean square. The first lag below 0.5 estimates horizontal streak length. Use the trial 2 masks for the other measurements.

| Measurement | Trial 2 | Trial 3 |
|---|---:|---:|
| Foreground half-correlation lag, px | 7 | 5 |
| Foreground correlation at 20 px | 0.101 | 0.052 |
| Distant frame change P99 | 36.05 | 35.00 |
| Median water luma outside the sun path | 101.60 | 102.04 |
| Same-row detail ratio | 2.68 | 2.80 |
| Beach and rock sample span, m | 0.11946 | 0.11946 |
| Reef depth span / foam contrast | 0.2952 / 0.1972 | 0.2896 / 0.1958 |
| 35° mirror off / auto / on, ms | 6.03 / 9.15 / 8.48 | 5.29 / 9.10 / 9.02 |
| 50° mirror off / auto / on, ms | 5.48 / 5.58 / 8.11 | 4.60 / 5.15 / 8.04 |

The far metric includes wave motion and JPEG noise. The reduction is small. The sun path still has a broad white center. Island draw counts were unchanged and both rounds missed the same 20 shot targets. Frame timings varied between runs. No speedup is claimed.

The planar gate and cruise passed. The release probe still fails in both rounds. The crest reached 19.89 mm by tick 93 against a 20 mm requirement, then 21.18 mm later. The visible rim rose 4.64 px. The thresholds and gameplay physics are unchanged.
