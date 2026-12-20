[Build, tolerances and source attribution](../../../engine/README.md) · [Measurements, comparison links and owner decisions](../../../engine/measurements.md)

## 1. Baseline and engine build

- [x] 1.1 Pin Godot 4.7.2 Mono and bundled Jolt. Record tolerances, timeout, worker counts, fixtures and existing traversal thresholds before measuring.
- [x] 1.2 Capture current workspace screenshots and motion.mp4 in a fresh screenshots/review/<timestamp>-xpbd-slime/v1 before visual changes. Label unsupported interactions.
- [x] 1.3 Build the external module and native patch series from a clean checkout. Verify reversal, stock entries and repeated world teardown.

## 2. First experiment — native contact and scheduling

- [x] 2.1 Register two passive tetrahedral Jolt soft bodies and a native RigidBody3D in one PhysicsSystem. Verify layer filtering, lifetime and single integration.
- [x] 2.2 Collect and deduplicate soft pairs, wake partners and coordinate connected groups through Jolt job dependencies. Trace substep order and write ownership.
- [x] 2.3 Implement reciprocal particle–tetrahedron projection after internal constraints and before native collision response. Apply bounded friction after Jolt reconstructs velocities. Record reference revisions and notices.
- [x] 2.4 Compare single-worker and parallel runs with both slimes pushing one block, with and without mutual contact. Check linear and angular reactions, phase order and timeout.
- [x] 2.5 Test reversed registration, glancing contact, sliding, sleep, separation, a wall-backed block and dense groups. Verify failures exit nonzero. Resolve unsafe scheduling or unstable reactions before proceeding.

## 3. Active body and independent skin

- [x] 3.1 Add instance-local target lengths and compliance. Test shared topology, repeated shape cycles, momentum, wake-up and unchanged native bodies.
- [x] 3.2 Test signed cell volumes, degenerate input, low-roof release, thin terrain and moving support. Reject inversion and non-finite state.
- [x] 3.3 Bind two skin resolutions and update shading and bounds. Verify mid-contact replacement preserves seams and simulation state.
- [x] 3.4 Accept explicit indexed tetrahedra and verify winding, invalid inputs, multiple interior points, concavity and boundary-only soft contact.
- [x] 3.5 Move skin updates to a persistent GPU mesh. Compare CPU submission time and matched Forward+ replays for water and explicit meshes.

## 4. Verification and acceptance

- [x] 4.1 Run ./verify.ps1 water_folds phase_one_slot tunnel_camera phase_three_loop tunnel_side on the control. Repeat applicable checks on the prototype and report gaps.
- [x] 4.2 Compare stock and patched native controls, isolated and grouped slimes, one and multiple workers. Report substeps, contact counts, synchronization, skin and total median and P95 costs.
- [x] 4.3 Capture matched Forward+ PNGs and motion.mp4 in v2. Check the paired images, board discovery under 自定义对比, synchronized playback and seeking.
- [x] 4.4 Record measured limitations, comparison links and separate owner playtest decisions. Preserve default play and archive only after acceptance.

The [owner decision record](../../../engine/measurements.md#owner-decisions) is pending. Completing the technical checks grants no approval to migrate the player, publish or archive this change.
