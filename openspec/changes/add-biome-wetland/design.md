## Context

Use body mass against a frog tongue and wash off mud in flowing water. Use the same temperate mainland field as meadow, forest, river wetland and lake. Crossing a boundary preserves climate, carried state and actor identity.

## Goals / Non-Goals

Make 河流湿地 recognizable at slime height. Keep three tree entries, three animal species and one monster species. Variants share a species slot. This change excludes world progression, new player forms and boss encounters.

## Decisions

### Terrain and traversal

Follow main and tributary channels outside lake basins. Rank shallow bends by low mud, dry exits and clear downstream lanes. Alternate reed pockets, cattails, lily pads, bars and submerged logs. Keep spans and tidal channels clear. Amphibious homes need a continuous bank-to-swim path.

Use stable world-space ranking after all required clearances. Return a reason for an omitted candidate. Bind moving contacts to the generated owner so unloading releases riders, holds and pending hits.

### Tree silhouettes and contact

- **Weeping willow (垂柳)** — Leaning trunk, flexible hanging sprays and a low structural bough at bends. Pass through leaves or cling to the bough.
- **Dawn redwood (水杉)** — Tall straight trunk and tiers of fine foliage on firm banks. Groups trace the river upstream.
- **Alder (赤杨)** — Several stems and exposed roots beside slow shallows. Leave shelter reachable from land and water.

### Creature models, actions and reactions

#### Frog (青蛙) · animal

Bulging eyes, vocal sac, folded hind legs and extensible tongue. Call, blink, crouch, leap, latch, swim and dive away from heat.

When a tongue latches onto a light target and in another trial a heavier one, the lighter body moves farther toward its counterpart each time and the latch breaks on obstruction or retreat.

#### Mallard (绿头鸭) · animal

Green head, broad bill and paddling feet with a duckling variant. Waddle, paddle, dabble, peck, flap, skim and lead young.

When a visitor startles a feeding family by reeds, the parent splashes into open water and ducklings follow around cover.

#### Beaver (河狸) · animal

Large incisors, carrying paws and flat tail. Gnaw, drag, paddle, slap and lay sticks to form a small crossing. Keep the water solver unchanged.

When the player removes a targeted stick then supplies another, the beaver retargets and advances the pile only when it deposits one real stick.

#### Mud creature (泥巴怪) · sole monster

Asymmetric mud arms with twigs and leaves. Flatten, surface, lumber, lob, smother and reform. Ice arrests movement and heat cracks the crust.

When a mud hit coats the player and water washes it off, a visible coating adds temporary load and washing restores prior load exactly while preserving cargo.

### Parallel ownership

The `wetland` owner edits only its [regional paths](../../../docs/design/world/biome-roster.md#parallel). Submit `wetland` records and tests against read-only world samples. Shared changes are serialized by the integrator. Keep independently posed instances, movement from measured travel and interruptible recovery as described in the [creature guide](../../../docs/design/creature-production.md).

## Risks / Trade-offs

The exit is behind a steep lip or a wood pile would block a crossing. In that case, omit that home or pile and keep the waterway open. Prefer a sparse legal range over a forced showcase spawn. Review the actual route from the player camera before adoption.


## Regional implementation and integration

The regional owner exposes [survey.gd](../../../scripts/biomes/wetland/survey.gd) and [region.gd](../../../scripts/biomes/wetland/region.gd). These are draft components. They do not modify the two generated entries. The shared integrator owns the actual calls, final ownership arbitration and player camera checks.

```gdscript
var survey := preload("res://scripts/biomes/wetland/survey.gd").new()
var records := survey.build(plan, excluded)
var region := preload("res://scripts/biomes/wetland/region.gd").new()
generated_owner.add_child(region)
region.mount(records, plan.valley.field.height, clear_segment, playable)
if playable:
    region.attach_player(course.player_state, inventory)
```

- Generate once per terrain revision. The current adapter samples main and tributary centre lines, natural lake margins and final graded ground. Replace it with shared samples via `survey.rank(terrain_seed, samples)` when available. [banks.gd](../../../scripts/biomes/wetland/banks.gd) defines the input record. Its default headroom is unbounded. Supply actual overhead limits and final exclusions, including existing trees, food and the protected start corridor, before integration. `excluded(Vector2)` returns true for a blocked point. `clear_segment(Vector3, Vector3)` returns true for a clear line.
- Output arrays are `trees`, `homes`, `cover` and `omitted`. Example accepted key fields are `biome = wetland`, `species = mallard`, `variant = adult`, `layer = amphibious`. A home carries a bank, exit, swim and downstream polyline. A rejected candidate carries a nonempty `reason`. A rejected pile carries `pile_reason`. Resolve occupancy with other owners before mounting. The ten metre range spacing, frog mass of 1.2 kg and mud load of 0.75 kg are draft tuning values.
- Keep one world-space owner through boundary transitions. For play only, call `region.step(delta, flowing_water, retreat, sticks, temperature)` once per physics tick. The first two flags describe the player. Temperature returns local `hot` and `ice` booleans per actor. Transferable stick nodes carry metadata `kind = stick` and `protected = false`. Exclude quest, transport and nest stock. A held node retains its parent and a carrier claim until a deposit reparents it onto the local pile. The shared item service must honor or revoke that claim on pickup. No inventory resources or solver cells are created by a deposit.
- The [regional test](../../../tests/test_biome_wetland.gd) exercises real mainland fields with the test provider and scripted visitor contacts. It compares reversed sample order and mounted transforms in static and active modes. It checks all nine tree variants and the four species, competing claims, blocked lines, interrupted actions, repeated washing and unchanged water beds. The isolated silhouette review used a hidden 1280×720 Forward+ viewport. Shared-entry traversal, live pickup transfer, real creature/player physics and player-camera acceptance remain separate.

| Seed | Trees | Homes | Frog, mallard, beaver, mud contacts in scripted trials |
| --- | ---: | ---: | --- |
| 2485 | 20 | 28 | 2, 1, 4, 1 |
| 76 | 22 | 29 | 2, 1, 4, 1 |
