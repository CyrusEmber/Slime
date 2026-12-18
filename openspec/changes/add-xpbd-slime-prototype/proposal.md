## Why

Godot 4.7.2's bundled Jolt handles soft–rigid collisions but filters out soft–soft pairs. Two water slimes must be able to squeeze each other while pushing the same rigid object. Extending Jolt gives both bodies the engine's existing integration, collision and job system. The first experiment tests whether the added synchronization is safe and affordable.

## What Changes

- Build an external Godot C++ module and a small, versioned patch series for bundled Jolt. Keep upstream revisions reproducible and preserve the stock build.
- Run tetrahedral slimes in the active Jolt PhysicsSystem. Add reciprocal particle–tetrahedron contacts inside synchronized soft substeps and verify shared rigid reactions first.
- Add per-instance dynamic rest shapes and independent render skins after the contact experiment passes.
- Measure single-worker and parallel behavior, isolated-body overhead and total step cost.

## Capabilities

### New Capabilities

- `xpbd-slime-prototype` — Opt-in Jolt soft bodies with reciprocal contact, active deformation and independent skinning.

### Modified Capabilities

None. The adopted water-slime-deformation requirements remain in force.

## Impact

The experiment requires a custom Mono build, native Jolt patches, a probe and review evidence. Both generated entries retain their current defaults. Scope excludes cape and clothing simulation, self-collision, a second XPBD world, a full PositionBasedDynamics dependency and migration of the shipped player.
