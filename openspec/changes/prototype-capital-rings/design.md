# Survey model

Use local metres with the main approach on +Z and the outer gate at grade zero. Place the cathedral on a separate central plaza. Trial plaza radius is 164 m. The five rings add 72, 88, 80, 92 and 84 m, descending 20 m each. Try eight radial avenues with two flights and a landing per transition. Reserve a continuous circumferential street at the outside of each ring before subdividing sectors. Test four avenues as an alternative.

Use the kingdom's lot frames, batched masonry, timber, roof shapes, stairs, rose and heraldry. Size each district by frontage, with fourth-ring compounds based on the 36 × 30 m residential trial. Show the hierarchy with rooflines and massing. The cathedral has its own nave, apse, transept and crossing dimensions. Preserve the small external church recipe.

The fixture owns the camera and verification. The generator owns local geometry only. No activation, world coordinates, collision, room layout, road connection to mainland or change to v1. Trial dimensions require player and terrain review before integration.

## Inspection

Run this from the repository root for the interactive survey.

```powershell
& (./tools/godot-path.ps1 -Console) --path . --script res://tests/test_kingdom_ember_rings.gd -- --inspect
```

Keys 1–5 recall plan, gate approach, overview, cathedral and portal. Left and right orbit, up and down change distance and Esc closes the preview.

Seed 173 produces a 580 m wall radius, excluding the projecting gate approaches. The plaza stands 100 m above the gates. The built portal and apse end at +125 and −125 m along Z. The main finial stands 250 m above the plaza. The survey uses 10 mesh/material batches.

| District | Outer radius (m) | Grade (m) | Parcels |
| --- | ---: | ---: | ---: |
| Clergy | 236 | 80 | 16 |
| Crown and nobility, including one palace | 324 | 60 | 24 |
| Commerce and civic life | 404 | 40 | 96 |
| Commoners | 496 | 20 | 112 |
| Industry and storage | 580 | 0 | 128 |

Run `./verify.ps1 kingdom_ember_rings kingdom_ember kingdom kingdom_stairs kingdom_depths -Spec prototype-capital-rings`. The survey checks lots, actual roof and tower extents, street reserves, flight axes, seed replay, the skyline and a four-gate variant. Geometry checks do not establish walking speed or camera clearance. The smaller houses represent the eight-home layout only. Their interiors and the depths are outside this model.

## Visual evidence

The two local 自定义对比 entries under `screenshots/review` share the same cameras and lighting. Each version has five 3840 × 2160 PNGs and a four-second 24 fps orbit. Both pairs decoded at frames 0, 47 and 95.

- `20261224-235900-capital-rings` compares the existing full-scale kingdom with the first ring model. The old city occupies very little of the frame at this scale. The first gate was hard to distinguish from the exposed base.
- `20261225-000300-capital-avenues` reuses that first ring model as v1. The gate apron now projects beyond the base. Paved crosses distinguish the commoners' courts. The plaza paths continue the avenues between the pools. The open ends of the approaches await terrain planning.
