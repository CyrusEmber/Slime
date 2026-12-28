## Context

Read movement under a dense canopy and steer a charging boar into a fruiting tree. Use the same temperate mainland field as meadow, forest, river wetland and lake. Crossing a boundary preserves climate, carried state and actor identity.

## Goals / Non-Goals

Make 古老森林 recognizable at slime height. Keep three tree entries, three animal species and one monster species. Variants share a species slot. This change excludes world progression, new player forms and boss encounters.

## Decisions

### Terrain and traversal

Prefer contiguous high woodland density on drained inland ground. Rank by connected understory and gaps between buttresses. Follow ravines with fallen logs, moss and bracket fungi. Leave light wells for landings and a walkable route around trunks. Thin the canopy toward meadow edges.

Use stable world-space ranking after all required clearances. Return a reason for an omitted candidate. Bind moving contacts to the generated owner so unloading releases riders, holds and pending hits.

### Tree silhouettes and contact

- **Ancient oak (巨型古橡树)** — Massive buttresses, moss, hollow trunk and horizontal limbs. Offer a climbable fork and a passable root shelter.
- **Beech (山毛榉)** — Smooth grey column and overlapping parasol crowns. Shade dry leaf litter and leave pools of light.
- **Chestnut (栗树)** — Twisted stem, pointed foliage and spiny husks at light wells. Only attached ripe nuts detach on impact.

### Creature models, actions and reactions

#### Red squirrel (赤松鼠) · animal

Reuse the plume tail and grasping paws. Carry, climb, look down, leap between supported branches, dig, cache and eat.

When a squirrel carries a loose nut to soil, the same nut enters a discoverable cache without duplication or taking stored food.

#### Wild boar (野猪) · animal

Heavy shoulders, mobile snout and tusks. Root for tubers, paw, lower head, charge straight, skid and stagger. Break eligible weak obstacles on impact.

When the player sidesteps a charge lined up with a ripe chestnut, the boar keeps its committed line, stops at the trunk and knocks down available fruit once before recovery.

#### Brown bear (棕熊) · animal

Round ears, heavy torso and large paws. Walk, sit, sniff upright, scratch, swipe, dash and sleep in shelter. Warn before a knockback.

When sweet food becomes reachable before a swipe commits, the bear diverts to the food and cancels the hit, ignoring lures behind solid roots.

#### Root sprite (树根精) · sole monster

Split bark face, sapling crown and four articulated roots. Root, blink, uproot, waddle, reach, bind and settle.

When a root grabs a slime and the sprite encounters water or fire, the hold ends, the wet sprite settles or the threatened sprite flees and no old root keeps pulling.

### Parallel ownership

The `forest` owner edits only its [regional paths](../../../docs/design/world/biome-roster.md#parallel). Submit `forest` records and tests against read-only world samples. Shared changes are serialized by the integrator. Keep independently posed instances, movement from measured travel and interruptible recovery as described in the [creature guide](../../../docs/design/creature-production.md).

## Risks / Trade-offs

A root arch blocks the only walkable gap. In that case, reject the arch and retain the path. Prefer a sparse legal range over a forced showcase spawn. Review the actual route from the player camera before adoption.
