## Context

Find a springboard near grazing deer while a fox stalks a rabbit. Use the same temperate mainland field as meadow, forest, river wetland and lake. Crossing a boundary preserves climate, carried state and actor identity.

## Goals / Non-Goals

Make 青翠草甸 recognizable at slime height. Keep three tree entries, three animal species and one monster species. Variants share a species slot. This change excludes world progression, new player forms and boss encounters.

## Decisions

### Terrain and traversal

Prefer the dry, gently rolling remainder outside coast, wet banks, uplands and closed canopy. Rank grass hollows by open landing space then shrub-edge proximity. Scatter flowers, boulders and solitary trees outside the opening lane. Preserve the burrow, food and chase line.

Use stable world-space ranking after all required clearances. Return a reason for an omitted candidate. Bind moving contacts to the generated owner so unloading releases riders, holds and pending hits.

### Tree silhouettes and contact

- **White oak (白橡树)** — Low fork and broad crown at isolated slope breaks. Leave a hollow shelter in shade and shed acorns on branch shake.
- **Apple (苹果树)** — Compact layered fruit crown on sunny edges. A qualifying impact drops a ripe apple once and leaves a visible gap until regrowth.
- **Silver birch (白桦树)** — Pale marked stems in loose dry groups. Flutter and shed fine leaves in gusts. Expose peelable bark on mature trunks.

### Creature models, actions and reactions

#### Rabbit (野兔) · animal

Reuse the long-eared forager. Sniff, swivel ears, rear, nibble, turn, bound, dive and peek. Familiar feeding may shorten observation without changing flight thresholds. Separate small visitor tunnels from the protected refuge.

When danger interrupts a bite on a legal loose berry, the rabbit abandons the bite and reaches cover, leaving the berry available and protected cargo untouched.

#### Red fox (赤狐) · animal

Reuse the brush tail and low stance. Patrol, scent, crouch, pounce, search, shake and curl up. Inspect small visitors at a safe distance, avoid flame and carry loose food when idle.

When a player closes in during a rabbit stalk, the fox breaks pursuit and never completes the old strike after retreat.

#### Sika deer (梅花鹿) · animal

Retain the spotted fawn. Add an antlered adult with mobile ears. Graze, drink, flick, bound, guide young and lower antlers before a defensive nudge.

When a light rider clings to the adult and jumps clear, it travels with the deer until release and the next stride no longer drags it.

#### Bounce mushroom (蹦蹦菇) · sole monster

Broad spotted cap and two springy feet. Breathe, hop, compress under load, launch, wobble upright and hide. Repeated stomps warn with a wobble before a stronger return.

When a falling body loads the cap and lands again after separating, the cap releases one upward impulse per landing with no repeated boost at rest or on side contact.

### Parallel ownership

The `meadow` owner edits only its [regional paths](../../../docs/design/world/biome-roster.md#parallel). Submit `meadow` records and tests against read-only world samples. Shared changes are serialized by the integrator. Keep independently posed instances, movement from measured travel and interruptible recovery as described in the [creature guide](../../../docs/design/creature-production.md).

## Risks / Trade-offs

Rock walls enclose the only landing or it lies in the arrival reserve. In that case, skip the cap and keep the original road and berries accessible. Prefer a sparse legal range over a forced showcase spawn. Review the actual route from the player camera before adoption.
