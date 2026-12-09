---
owner_files:
  - scripts/gen/terrain_field.gd
  - scripts/gen/vegetation.gd
  - scripts/gen/props.gd
  - scripts/gen/islet.gd
  - data/env.json
---

# Islet environment (terrain, water, vegetation, props)

## 1. One-line role

Builds the island world: terrain height + colour bands, water, grass clumps, flowers, rocks, reef, palms, shore wall.

## 2. Entry and interface

- Orchestrator: `scripts/gen/islet.gd` — loads `data/env.json` + `data/render.json`, builds env then render.
- Terrain API: `height_at(x, z)` used by tests and spawn logic.
- Water consumes a 512×512 depth bake written by `terrain_field.gd` in `build()`.

## 3. Invariants

- One normal per terrain face; vertices not shared; face normal written before commit (faceting is the look, not a bug).
- Vertex colour computed only from height and slope; transitions are 0.10–0.15 m `smoothstep`, never noise.
- Wet-sand band survives with water disabled (it is painted by height, not by the water plane).
- Palette hue-group count is fixed; colour variation only via lightness/saturation ramps.

## 4. Tunables (data/env.json)

| Key group | Controls | Metric affected |
|---|---|---|
| `terrain` | world size, grid, noise octaves, seabed/ridge heights | `edge_density`, `green_share` |
| `water` | plane subdiv, swell | `blue_share`, `water_depth_span` |
| `grass` | clump count, density, gap size | `green_share`, `primitives` |
| `props` | rocks, reef clusters, palms | `draw_calls`, `edge_density` |

Height-band table (terrain colour):

```
y <  -0.20         seabed sand   #8FA98F tinted blue
-0.20 .. 0.25      wet sand      #A87A50
 0.25 .. 0.45      dry sand      #F0DCB4
 0.45 .. 0.90      sand->grass   blend
 y > 0.90 slope<30 grass         #6E8F3C
 slope > 40        rock           #8A8578
```

## 5. How to verify

```
python tools/round.py <label> <baseline> islet_overview grass_detail reef
```

Pass line: all `docs/contract.md` metrics in range.

## 6. Known traps

- Smooth interpolated heightfield (old `terrain_field.gd` 320×320) gives guaranteed mush — flat faces are the point.
- Continuous 45k-instance sward reads as turf; the reference grows in clumps.
- `terrain_blend.gdshader` noise mixing breaks palette discipline — height bands only.
