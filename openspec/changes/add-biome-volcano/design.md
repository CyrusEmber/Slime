## Context

Read the cool route between vents and intercept drifting sparks with a water shot. The shared planner must supply a dedicated volcanic terrain profile and a reachable return path. Until then return no sites on ordinary terrain. Test with a generated profile fixture before enabling distribution.

## Goals / Non-Goals

Make 熔岩火山 recognizable at slime height. Keep three tree entries, three animal species and one monster species. Variants share a species slot. This change excludes world progression, new player forms and boss encounters.

## Decisions

### Terrain and traversal

Require an explicitly volcanic envelope with distinct cool rim, basalt shelves, fissures and a hot crater. Prefer continuous cool approaches across stepped columns to a viewpoint. Separate active lava, cooled crust, vents and sheltered cave ceilings. Preserve a return path outside gas jets. Exclude flowing water, protected routes and all ordinary temperate hills.

Use stable world-space ranking after all required clearances. Return a reason for an omitted candidate. Bind moving contacts to the generated owner so unloading releases riders, holds and pending hits.

### Tree silhouettes and contact

- **Volcanic black pine (火山黑松)** — Cracked dark bark and sparse wind-bent needles on the cool rim. Provide usable wood.
- **Dragon tree (龙血树)** — Forked trunk and flat umbrella crown on stable warm ledges. Expose collectible resin on mature forks.
- **Charred snag (炭化枯树)** — Bare twisted limbs and occasional ember seams at the burn boundary. A broken branch drops charcoal once and only eligible hot material can transmit fire.

### Creature models, actions and reactions

#### Rock lizard (岩蜥) · animal

Flat grey body, orange ridge and tapering tail. Bask, taste air, scurry, scale a rock and slip into a crack.

When Water approaches a basking lizard, it darts along safe warm stone into a fissure, giving the player a safe foothold cue.

#### Black scorpion (黑岩蝎) · animal

Glossy plates, paired claws and a segmented tail. Alternate eight feet, threaten, clamp, sting and burrow.

When a visitor jumps clear after the raised-tail warning, the strike misses at its committed position and any prior clamp clears before recovery.

#### Cave bat (洞穴蝙蝠) · animal

Large ears, grasping feet and folding membranes. Hang, unfold, launch, circle, skim and reattach.

When an impact or flame disturbs a roost, bats leave along a clear cave passage and settle only on supported ceilings after danger passes.

#### Spark spirit (火星精) · sole monster

Floating ember core and short trailing sparks. Bob, orbit heat, gather, dive, rebound, fall dark and rekindle. Fire-form visitors attract the group.

When a water projectile interrupts a dive toward eligible dry fuel, the cooled core falls without igniting fuel and can relight only at a valid heat source.

### Parallel ownership

The `volcano` owner edits only its [regional paths](../../../docs/design/world/biome-roster.md#parallel). Submit `volcano` records and tests against read-only world samples. Shared changes are serialized by the integrator. Keep independently posed instances, movement from measured travel and interruptible recovery as described in the [creature guide](../../../docs/design/creature-production.md).

## Risks / Trade-offs

All routes cross active lava or no cave surface exists. In that case, reject the unsafe route or omit the roost respectively, without treating open sky as a ceiling. Prefer a sparse legal range over a forced showcase spawn. Review the actual route from the player camera before adoption.
