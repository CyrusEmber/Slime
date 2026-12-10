# Diorama delta pass — plan

> Baseline: `screenshots/islet/after_cloud_review/`. Reference: `ref/ref.png`, `ref/grass.png`, `ref/Water.png`.
> Success signal: `delta_hue_hist` 0.70 → <0.45, `shadow_hue_deg` 156 → 200–250,
> sand reads faceted with a warm dry band, water reads as a depth-graded lagoon.

## Deltas

| # | Delta | Files | Change | Why |
| --- | --- | --- | --- | --- |
| D1 | Faceted, banded land | `scripts/env/islet_graybox.gd`, new `assets/shaders/env/islet_sand.gdshader` | Per-face normals instead of `generate_normals()`; ring jitter; per-vertex contact AO under grass patches; altitude/slope banded sand shader replacing per-ring vertex colors | Land is the largest surface in frame and currently a smooth cream sheet with a hard brown ring |
| D2 | Sunset light response | `scripts/render/islet_sunset.gd`, `data/render.json` | Sun angular diameter 0.78° → 3.0°, shadow blur 2.0, fill 0.59 → 0.72, exposure 0.90 → 1.02, saturation 1.06, contrast 1.10, glow threshold 0.95 / intensity 0.30, sky radiance 256 | Hard shadows and no bloom are what make the current frame read as cheap mobile |
| D3 | Lagoon water | `assets/shaders/env/islet_water.gdshader` | Screen-texture bed sample, per-channel Beer absorption, refractive offset, caustic webbing, hard foam lip + eroded second arc, low roughness for sun glints | Current water is a flat alpha sheet with one tint |
| D4 | Grass and flowers | `scripts/env/islet_assets.gd`, new `assets/shaders/env/islet_grass.gdshader`, `islet_graybox.gd` | 12 blades/tuft, taller, brighter two-tone, `BACKLIGHT` shader, per-instance hue jitter, warmer flower palette, palm fronds on the same backlit shader | Grass silhouettes are spiky and plastic; no translucency, all tufts identical |
| D5 | Post grade | `assets/shaders/render/islet_post.gdshader`, `project.godot` | Shadow tint 8% → 13% cool, highlight 6% → 9% warm, MSAA 4x in project settings | Closes most of the hue-distance metric |

## Result (executed)

Final capture: `screenshots/islet/delta_final4/` (hero, beach, reef re-shot after the wet-band
lift; `delta_final3/` holds the full ten-shot set and `compare.png`).

| View | delta_hue_hist | saturation | unique colours |
| --- | --- | --- | --- |
| hero | 0.62 → 0.56 | 0.32 → 0.47 | 1041 → 1517 |
| beach | 0.70 → 0.44 | 0.34 → 0.51 | 1039 → 1522 |
| along_shore | 0.73 → 0.54 | 0.34 → 0.50 | 1001 → 1516 |
| reef | 0.74 → 0.66 | 0.25 → 0.41 | 685 → 898 |
| wall_detail | 0.96 → 0.53 | 0.25 → 0.45 | 772 → 1215 |
| islet_overview | 1.11 → 1.01 | 0.37 → 0.27 | 870 → 1168 |

Frame cost 1.7 → 2.3 ms, primitives 489k → 679k on the beach view (12-blade tufts, sub-ringed land).

### Defects found and fixed while iterating

- Per-vertex ring jitter corrugated the vertex normals into radial spokes; replaced with smooth
  angular functions and a spacing-proportional amplitude.
- Sun angular diameter 2.5° plus 256 radiance put a hot bloom ring on the overview; settled at 1.2°.
- Water `SPECULAR 0.45 / ROUGHNESS 0.055` mirrored the cloud noise as white blobs; cut to 0.14 / 0.14.
- Depth fog on an opaque water plane washed the far sea to beige; the material now opts out of fog
  and applies its own distance haze.
- Open-water `crest` foam read as scattered white spots; removed (foam is shore-only now).

### Still short of the reference

- Sand has no ripple or mottling at play distance; the wet band is one constant-width strip.
- Grass reads uniform mid-green; the reference has strong value separation between clumps.
- No props (dock, boat, crates), no god rays, no floating particulate.

## Order and verification

Every round is checked with the shoot tools before the next one starts:

```
set GODOT=E:\Godot\Godot_v4.7.2-stable_mono_win64_console.exe
%GODOT% --path e:\Slime --script res://tools/shoot.gd -- <label>
python tools/measure_islet.py screenshots/islet/<label> screenshots/islet/<label>/metrics.json --reference ref/ref.png
python tools/compare_islet.py screenshots/islet/delta_base screenshots/islet/<label> screenshots/islet/<label>/compare.png --shots hero beach reef grass_detail --diff --reference ref/ref.png
```

0. Baseline → `delta_base` (current HEAD, all ten shots).
1. D1 + D2 → `delta_d1`; inspect `hero`, `beach`, `islet_overview`; `shadow_hue_deg` should rise.
2. D3 water → `delta_d3`; check `reef` `water_depth_span`, `foam_contrast` and lagoon hue.
3. D4 grass → `delta_d4`; check `grass_detail`, `palm_detail`, primitives < 900k.
4. D5 grade → `delta_d5`; `delta_hue_hist` against baseline.

Camera settings in `data/render.json` stay fixed so `compare_islet.py` and the reef transect
calibration stay valid. MSAA is already 4x inside `shoot.gd`; D5 only touches the grade.
Each step is independently revertible; no file outside the table is touched.
