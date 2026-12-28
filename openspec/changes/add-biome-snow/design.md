## Context

Read a climb from ibex tracks and use a growing snowball for the descent. The shared planner must supply a dedicated alpine terrain profile and a reachable return path. Until then return no sites on ordinary terrain. Test with a generated profile fixture before enabling distribution.

## Goals / Non-Goals

Make 极寒雪山 recognizable at slime height. Keep three tree entries, three animal species and one monster species. Variants share a species slot. This change excludes world progression, new player forms and boss encounters.

## Decisions

### Terrain and traversal

Require an explicitly cold highland envelope, persistent snow support and exposed relief. Rank connected ridges with stepped ledges, a bypass and a safe runout. Cross from sheltered conifers through bent scrub to bare ice, wind-scoured rock and snow bowls. Reserve ice shelves and crevasses away from the sole ascent. Ordinary high hills and temporary snowfall are insufficient.

Use stable world-space ranking after all required clearances. Return a reason for an omitted candidate. Bind moving contacts to the generated owner so unloading releases riders, holds and pending hits.

### Tree silhouettes and contact

- **Spruce (云杉)** — Pointed crown, drooping snow shelves and heavy lower branches at the forest edge. A trunk strike sheds the attached snow once.
- **Fir (冷杉)** — Tall upright leader and flat branch tiers on sheltered benches. Preserve a dry refuge underneath.
- **Dwarf mountain pine (高山矮松)** — Stunted twisted stems along the windward rock line. Leave a lee pocket below the treeless limit.

### Creature models, actions and reactions

#### Arctic fox (雪狐) · animal

Adapt fox gait to short ears, thick coat and broad tail. Listen, trot, leap, dive nose-first into snow, shake and curl up.

When a hidden visitor moves beneath supported snow, the fox listens and dives toward the last cue, then emerges and shakes clear without clipping rock.

#### Ibex (岩羊) · animal

Curved horns and compact sure-footed legs. Test a ledge, leap, scrape, back up, butt and spar.

When an ibex leads a clinging rider to a ledge whose landing becomes occupied before takeoff, it waits or reroutes with the rider and never launches toward an invalid landing.

#### Snow wolf (雪狼) · animal

High shoulders, neck ruff and long legs. Scent tracks, stalk, growl, howl, flank, pounce and retreat. Allow sliding turns on ice.

When a pack tracks a visitor until open flame interrupts the approach, wolves abandon their committed approach and disengage without striking from the previous target position.

#### Snowball spirit (雪球精) · sole monster

Soft round coat with tucked feet and black eyes. Shiver, hop, curl, roll, collect loose snow, break apart and regroup.

When a player pushes and mounts the spirit on snow before rolling across rock toward heat, it gains bounded size only over fresh snow, carries the rider downhill and releases safely on breakup as heat shrinks it.

### Parallel ownership

The `snow` owner edits only its [regional paths](../../../docs/design/world/biome-roster.md#parallel). Submit `snow` records and tests against read-only world samples. Shared changes are serialized by the integrator. Keep independently posed instances, movement from measured travel and interruptible recovery as described in the [creature guide](../../../docs/design/creature-production.md).

## Risks / Trade-offs

A chute runs into a void or the slope belongs to a temperate hill. In that case, omit the roll start or the entire alpine assignment respectively. Prefer a sparse legal range over a forced showcase spawn. Review the actual route from the player camera before adoption.
