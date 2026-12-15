# Resist sharp creases in the playable water slime

## Why

The lighter shell can tuck into itself on flat ground. A crease can remain after the player releases Ctrl. Raising pressure alone also changes how the whole body squashes and passes through openings.

## What Changes

- Resist sharp local bends while retaining broad, smooth deformation.
- Check the playable mesh during rest, charge, landing, moving squeeze and recovery.
- Keep the existing collision geometry, solver precision, input and camera behavior.

## Capabilities

### New Capabilities

- `water-slime-deformation` covers local fold resistance and recovery.

## Impact

The water form and its shared soft-body controller gain a local response. Existing test-room bodies retain their original behavior. No new runtime meshes or scene entries are needed.
