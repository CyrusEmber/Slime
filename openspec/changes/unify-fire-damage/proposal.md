# Unify fire damage across live flames

## Why

A player should be able to predict the danger of a kiln or a burning companion from a campfire encounter. HeatField already samples external contacts, but the family campfire coordinates targets and OilReaction owns even dry contact injury. A new vulnerable object should need neither a family role nor oil digestion.

## What Changes

- Give every gameplay flame one way to expose nearby receivers to heat. Let each receiver decide vulnerability, loss and ignition.
- Preserve current thresholds, strongest contact, finite oil burns and Water rescue. See [火与受热](../../../docs/design/world/fire.md).
- Defer new material reactions, environmental spread, enemy AI and elemental resistance systems.

## Capabilities

### New Capabilities

- `fire-damage` — shared fire contact, injury and transfer between receivers.

### Modified Capabilities

None. The pending oil-digestion change retains ownership of film, fuel and recovery.

## Impact

Touches heat sampling, family simulation, oil reactions and focused gameplay checks. No scene, input or save format changes planned.
