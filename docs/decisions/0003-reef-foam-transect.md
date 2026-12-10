# 0003 — Recalibrate the reef foam transect window

> date: 2026-12-09
> status: decided

## Context

`tools/measure_islet.py` reads a fixed reef transect: column band `140:189` of
`reef.png`, water rows `24:294`, foam rows `297:321`. The foam window was hand
fitted against `screenshots/islet/final_islet/reef.png`.

Commit `68d28d5` (tune: rebake sand, water and grass) changed two things under
that window:

- `_build_land()` gained per-vertex `sway` (≤ 0.035 m horizontal) and `lift`
  (≤ 0.022 m vertical), so the waterline ring is no longer exactly at `y = 0`.
- The land material moved from vertex colour to `islet_sand.gdshader`, which
  redefines the wet-sand band.

`bed_height` is baked from the analytic `height_at()` and did not change, so the
water shader still draws foam in the same place; what moved is the rendered land
mesh and the brightness of the sand next to it.

Measured luma peak of the foam band along the transect:

| capture | geometry / shader | foam peak rows | old window 297:321 | new window 318:342 |
|---|---|---|---|---|
| `final_islet` | pre-`68d28d5` / original | 306–309 | 0.1287 | 0.0997 |
| `water_base` | current / original | 324–330 | 0.0212 | 0.1980 |
| `water_l7` | current / rebuilt | 324–327 | 0.0099 | 0.2202 |

`water_base` is the decisive row: the original shader under current geometry
already measured 0.0212, so the drift is not caused by the water rebuild.

Camera settings are identical in all three captures (`eye`, `target_xz`, `fov_deg`
match), so the shift is geometric and material, not a framing change. The shift is
about 18 px, or roughly 6 cm at the reef camera's 8 m distance and 50° pitch.

## Options considered

- **A** — move the window to `318:342`, taken from the current geometry.
- **B** — leave the window and mark the foam check as blocked indefinitely.
- **C** — revert the `sway`/`lift` jitter so the waterline returns to `y = 0`.

## Decision

A. The window is a calibration constant, not a pass threshold: the metric still
requires `foam_contrast ≥ 0.13`, and `water_l7` reaches 0.2202 on its own merits.
B would leave a dead measurement in the harness. C discards terrain detail that
was tuned on purpose.

`297:321` was fitted to a capture that no longer exists in the tree
(`screenshots/islet/` is untracked; `final_islet` was removed in `a06f8dc`).
Keeping a window fitted to a deleted image is the drift the harness exists to
prevent.

## Consequences

- `foam_contrast` is no longer comparable to rounds recorded before this change.
  Reef baselines must use `water_base` (commit `9e0c97c`), not `final_islet`.
- `water_depth_span` (`24:294`) is unchanged, so water comparisons stay valid.
- Any future change to `RINGS`, the waterline ring, or the sand shader must
  re-check the foam peak row and re-calibrate this window.

## Reopen when

The reef camera moves, the coast profile changes, or a fourth land ring is added
near the waterline.
