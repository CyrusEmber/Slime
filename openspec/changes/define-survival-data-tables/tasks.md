## 1. Catalog and reference migration

- [x] 1.1 Define the seven table contracts and ID validation. Verify duplicate IDs, references, ranges, model cardinality and error locations with invalid fixtures.
- [x] 1.2 Migrate Sunberry first. Compare physical values, label, yield, cooldown, inventory load and feeding before removing the inline definition.
- [x] 1.3 Verify that all intact berry views resolve the same model ID and tint in a fixture using existing placeholders.

## 2. Plants, harvest and ownership

- [x] 2.1 Add shared plant, harvest and habitat behavior. Check empty, ripe, depleted and regrown states with two independent instances.
- [x] 2.2 Configure the four proposed crops on the existing island. Verify access to wild mycelium and all starting ingredients without a built home.
- [x] 2.3 Verify reach, failed pickups, the rabbit race, adult delivery, original refill quotas and resonance delivery.

## 3. Natural processing

- [x] 3.1 Remove the prototype processing key requirement, pressing and flax from survival. Verify that ordinary movement alone can complete a batch.
- [x] 3.2 Implement batch ownership and atomic conversion. Test interrupted work, conflicting recipes, capacity failures and retained tools.
- [x] 3.3 Connect grinding to tool and ingredient motion. Replay berry and grain runs on the existing slope with stationary and tool-free controls.
- [x] 3.4 Connect soaking to medium and simulation time. Verify travel, pause, form switching and storage.
- [x] 3.5 Connect stirring to relative movement. Verify food mash, substrate and stationary controls.
- [x] 3.6 Verify that the current cargo view receives the intact, partial and settled states in order. Hand off those values to [model production](../produce-survival-models/tasks.md).

## 4. Home life

- [x] 4.1 Implement gel lining and independent improvements. Test the original split and bowl route without gel, failed payments and repeated use.
- [x] 4.2 Upgrade the bowl to a pool. Test existing food, partial final feeding, full pool rejection and visible fill.
- [x] 4.3 Add sac storage. Verify load, item identity, storage isolation and full-container handling.
- [x] 4.4 Connect the bed to wild harvest and mixing. Grow and pick two cycles, then feed the harvest.

## 5. Integration and verification

- [x] 5.1 Check that every visible type has one model binding and that multiple states reuse it. Verify the catalog can add an in-memory crop using an existing behavior and model.
- [x] 5.2 Update the inventory and survival guides to match actual behavior. Run `./verify.ps1 -Quick` and check both generated entries.
- [x] 5.3 Replace the experimental manual-processing assertions. Run `./verify.ps1 homestead foraging phase_three phase_three_loop phase_two_inventory phase_one_resources` and the new catalog checks.
- [x] 5.4 Run full verification before handoff. Record [matched views, regression results and balance changes](verification.md) separately from implementation.
- [x] 5.5 Replay the four paths with `tools/probe_survival.gd` using player inputs only. Verify intact ingredients at the top, products at the bottom, two natural bed cycles and a five-point balance after the final meal.

## 6. Player acceptance

- [ ] 6.1 Play all four paths in [the content plan](content.md) with no debug grants or teleportation. Record which actions the player discovers unaided.
- [ ] 6.2 Review crop choices, batch size, home costs and movement thresholds with the player. Confirm the same slope supports the intended orange pulp experience.
- [ ] 6.3 Validate strictly and archive only after explicit acceptance.
