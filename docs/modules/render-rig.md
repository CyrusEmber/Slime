---
owner_files:
  - scripts/render/islet_sunset.gd
  - data/render.json
  - assets/shaders/post.gdshader
---

# Render rig (lighting, sky, post-process, camera presets)

## 1. One-line role

Controls how the frame looks: sunset key light, sky + clouds, Environment settings, fullscreen grade, and all fixed-camera presets.

## 2. Entry and interface

- `scripts/render/islet_sunset.gd` — receives a built scene, applies `data/render.json`.
- Camera presets live in `data/render.json` under `shots`; `tools/shoot.gd` reads them. **Never change preset transforms between rounds in the same review.**

## 3. Invariants

- One directional key light. No second shadow-casting light.
- No `volumetric_fog`. Depth fog only (`#FFD9A8`, density 0.004).
- One fullscreen post pass (`assets/shaders/post.gdshader`). If a look needs two passes, it belongs upstream in the material shaders.
- Clouds and water phases are frozen during capture (deterministic screenshots).

## 4. Tunables (data/render.json)

| Key | Range / value | Metric |
|---|---|---|
| `light.elevation_deg` | 10–14 | `shadow_hue_deg`, `luma_p50` |
| `light.energy` | ~2.0 | `luma_p50`, `clip_high` |
| `light.angular_distance` | 3.5 deg | shadow softness |
| `ambient.color` | `#7C93B8` | `shadow_hue_deg` |
| `ambient.energy` | ~0.60 | `clip_low` |
| `tonemap_white` | ~2.4 | `clip_high`, `luma_p50` |
| `glow.threshold` | ~1.30 | water sparkle only |
| `post.vignette` | 0.35 | framing |
| `camera.pitch_deg` | 50 | composition |
| `camera.distance_m` | 9 | composition |
| `camera.fov_deg` | 28 | depth compression |

## 5. How to verify

```
python tools/round.py <label> <baseline> hero beach cloud_bank
```

Pass line: `shadow_hue_deg` 190–260, `luma_p50` 0.42–0.62, `clip_high` < 0.005.

## 6. Known traps

- Low-angle sun (`elevation_deg` < 10) clips terrain highlights — watch `clip_high`.
- High `tonemap_white` (> 3.0) flattens the sunset warmth.
- Camera `fov_deg` > 40 loses the diorama compression; < 20 starts to look like a telephoto photo.
