## Why

Players should recognize a travelling companion through the way light bends and the way she catches up after a jump. Test that relationship before adding inventory interactions.

## What Changes

- Introduce one hovering space slime in `play_test` with gradual acceleration and braking.
- Render her as a breathing lens with brief rainbow arcs and occasional points of focused light.
- Keep her with the player through respawn. The silver backpack, storage progression and waiting at the death site remain [future design](../../../../docs/design/inventory/space-slime.md).

## Capabilities

### New Capabilities

- `space-slime-follower` covers continuous flight, recovery and optical appearance.

### Modified Capabilities

None.

## Impact

The play runtime owns one visual companion and its shader. Existing colony companions, physics, inventory, generated scenes and PCG review retain their behavior.
