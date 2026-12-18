# Discover oil and fire through digestion and a family meal

## Why

A new player can recognize an oil film on their own body before they have offspring. A player who first notices it at dinner can test the same rule on themselves. The player can anticipate ignition and prevent it by toggling the site off before contact. See the [campfire design](../../../docs/design/slime/campfire.md) and [evolution hypotheses](../../../docs/design/slime/evolution.md).

## What Changes

- **BREAKING** Start a fresh island survival run in a distinct primitive gel body. Retain access to Water and the existing survival routes. Update the initial controls and tests that assume Water at spawn.
- Introduce a renewable oily fruit, visible timed digestion and a shared oil film reaction. Only contact with a live flame or spark can ignite the film. A finite burn shrinks the actor and leaves scorch until death or reset. Switching away from Primitive ends the player's burn. Submersion leaves the reaction unchanged. A direct Water whip or marble hit rinses an exposed or burning home companion.
- Let the player light a den campfire before the first split. Let a grown home companion bring back a meal, show its find, eat, warm itself and flee the heat if it catches fire.
- Keep experimentation repeatable. Burning grants no resistance, new form, inherited trait or progression credit.

## Capabilities

### New Capabilities

- `oil-digestion` — primitive birth, food ownership, visible digestion, contact, damage and recovery for either actor.
- `campfire-dinner` — player-lit fire, renewable food, a shared meal and two independent discovery paths.

### Modified Capabilities

- `island-ai` — home companion priorities, dinner claims, danger response and return to normal foraging.

## Impact

Use the existing survival catalog and homestead from `define-survival-data-tables`, the form table, inventory, LimboAI and island generator. Preserve Water learning gates and combat behavior. Coordinate shared catalog edits with that active change. Keep both generated entry scenes, existing physics limits, earlier courses, the space bag and the Fire preview. Implementation, automated checks and human acceptance are tracked separately in [tasks](tasks.md).

The first playable scope covers a temporary bodily reaction. Evolution recipes, inherited organs, a general nutrition simulation, a resource economy for switching forms, whole-island fire spread and a new day/night renderer remain outside this change.
