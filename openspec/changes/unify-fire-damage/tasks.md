## 1. Implementation

- [x] 1.1 Gather active sources and sample participating receivers once per physics step using HeatField.
- [x] 1.2 Separate contact injury from oil digestion and connect Primitive, home and follower loss paths. Preserve Fire immunity and existing values.
- [x] 1.3 Resolve ignition, transfer, fuel expiry, form changes and Water rescue without double loss.

## 2. Verification

- [x] 2.1 Exercise every source, inactive and overlapping contacts, self exclusion, cooling and an independent test receiver.
- [x] 2.2 Check dry and oily actors, reversed update order, pause, body rebuild, removal and rescue. Run existing oil and water combat checks.

## 3. Acceptance

- [ ] 3.1 Review matched before and after captures of dry separation and burning transfer. Confirm the player can predict when fleeing stops damage and when rescue is needed.
- [ ] 3.2 Record owner acceptance before archiving.

Review evidence: `screenshots/review/20261218-180855-fire-damage` (v1 and v2). Both runs stabilized at 0.88 volume after separation and showed transfer. Player interpretation awaits playtest.
