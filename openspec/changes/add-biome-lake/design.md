## Context

Follow a turtle across calm water and read a pulse warning below the surface. Use the same temperate mainland field as meadow, forest, river wetland and lake. Crossing a boundary preserves climate, carried state and actor identity.

## Goals / Non-Goals

Make 温带湖泊 recognizable at slime height. Keep three tree entries, three animal species and one monster species. Variants share a species slot. This change excludes world progression, new player forms and boss encounters.

## Decisions

### Terrain and traversal

Use surveyed inland lake basins, never the sea or a slow river reach. Rank shelf-to-deep transitions by submerged clearance and a reachable dry landing. Keep open reflections, rock perches and patches of underwater plants. Reserve open swimming space above the bed. Use existing islets and arches only where traversal fits. Preserve both inlet and outlet.

Use stable world-space ranking after all required clearances. Return a reason for an omitted candidate. Bind moving contacts to the generated owner so unloading releases riders, holds and pending hits.

### Tree silhouettes and contact

- **Lakeside birch (湖畔白桦)** — Reuse birch geometry with grouped inclined stems on bright dry shores. Keep sight lines between pale trunks.
- **Pond cypress (池杉)** — Flared bases and projecting knees in sheltered shallows. Leave swim gaps around submerged roots.
- **Shore pine (湖岸松)** — Asymmetric horizontal limbs on rocky ledges. Provide a supported takeoff above a clear plunge.

### Creature models, actions and reactions

#### Swan (天鹅) · animal

Long curved neck, folded wings and broad webbed feet. Glide in pairs, preen, dabble, raise wings, peck and run into flight.

When a player approaches a nest then retreats, the swan warns with open wings, repels a continuing approach and stops defending outside the nest area.

#### Koi (锦鲤) · animal

Orange-white, red-white and gold variants with fan tails. Undulate, school, surface feed, dart and breach.

When a slime splashes into a feeding school then approaches quietly in Water form, the school scatters from impact and regroups around floating food, allowing quiet approach.

#### Pond turtle (淡水龟) · animal

Use a flatter shell, striped head and webbed feet distinct from the land tortoise. Bask, crawl, retract, slide, paddle, dive and surface.

When a light rider boards and then exceeds carrying capacity, the turtle supports the light load, then submerges and releases the rider without pinning it underwater.

#### Crystal jellyfish (水晶水母) · sole monster

Faceted bell, luminous core and trailing flexible tentacles. Pulse, drift vertically, gather light, discharge and retract. Use local light for orientation.

When a submerged player leaves the lit reach during charge while a second target stays in range, only the exposed target suffers a brief movement interruption after the light cue and control fully returns.

### Parallel ownership

The `lake` owner edits only its [regional paths](../../../docs/design/world/biome-roster.md#parallel). Submit `lake` records and tests against read-only world samples. Shared changes are serialized by the integrator. Keep independently posed instances, movement from measured travel and interruptible recovery as described in the [creature guide](../../../docs/design/creature-production.md).

## Risks / Trade-offs

A basin has no clear deep volume. In that case, omit the deep encounter without pushing it to shore, river or sea. Prefer a sparse legal range over a forced showcase spawn. Review the actual route from the player camera before adoption.
