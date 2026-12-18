## Context

The [play design](../../../docs/design/slime/xpbd.md) supplies the intended feel and low-roof fixture. This proposal supersedes its independent solver architecture for this experiment. [Bundled Jolt](https://github.com/godotengine/godot/blob/4.7.2-stable/thirdparty/jolt_physics/Jolt/Physics/SoftBody/SoftBodyMotionProperties.cpp#L147) filters out soft candidates. Its [iteration loop](https://github.com/godotengine/godot/blob/4.7.2-stable/thirdparty/jolt_physics/Jolt/Physics/SoftBody/SoftBodyMotionProperties.cpp#L1085-L1108) advances each body independently. A per-body callback alone cannot safely update a second body's vertices.

## Goals / Non-Goals

First prove reciprocal contact between two tetrahedral Jolt bodies while both interact with one native RigidBody3D. Then test controlled deformation and rendering. Capes, clothing, self-collision, topology changes, full locomotion, fluid coupling and a production renderer are deferred.

## Decisions

### Keep patches reproducible

Pin Godot 4.7.2 Mono and its bundled Jolt revision. Compile the external module via `custom_modules`. It owns node bindings, mesh assets, space registration, lifetime and rendering. Use Godot's Jolt space ownership, collision filters, user data and teardown rules. Keep stock SoftBody3D and generated entries unchanged. Isolate any necessary registration hook in a documented patch.

Keep new native algorithms in dedicated extension files. Limit patches to the required state, candidate collection, job dependencies and calls into these files. Record patch order, upstream hashes, build flags and applicable license notices. Test clean application and reversal. Never run CustomUpdate alongside automatic simulation.

### Coordinate soft bodies in Jolt jobs

Collect opt-in tetrahedral pairs using swept bounds and layer filters. Canonicalize by body ID, wake sleeping partners before scheduling and build connected sets from candidate pairs. Use a common substep count per set, initially the maximum requested by its members. Unrelated bodies retain their native schedule. Run disconnected sets concurrently.

Within each set, finish native internal constraint groups for every participant before projecting soft contacts. Give one job exclusive access to the set's contact corrections initially. Process pairs in stable order, then let native rigid collision and velocity updates complete for every member before any enters the next substep. Express dependencies as job continuations so workers never spin waiting for peers. Trace body IDs, substeps, writers and phase boundaries. Keep pair state scoped to its world and discard stale handles on removal.

Jolt owns rigid velocity writeback. Verify that contributions to a shared block are merged safely and applied once, including when the two slimes touch only the block. Check feedback against a wall because native rigid and soft phases still run separately. No module-side rigid replay or second integrator.

### Resolve reciprocal contacts

Use [PositionBasedDynamics detection](https://github.com/InteractiveComputerGraphics/PositionBasedDynamics/blob/master/Simulation/DistanceFieldCollisionDetection.cpp#L157-L172) and [particle–tet response](https://github.com/InteractiveComputerGraphics/PositionBasedDynamics/blob/master/Simulation/Constraints.cpp#L2191-L2320) as references. Record revisions and preserve MIT notices for any adapted code.

Cull separated bounds, then test surface samples in both directions against candidate cells of the other body. Deduplicate shared-face hits. Map a sample into the undeformed reference geometry with barycentric coordinates. For the spherical fixture, query its reference sphere, map the boundary point back through its containing cell and transform the normal by the inverse transpose. Measure separation in world units. Ensure the cage covers the sampled surface. Reject singular mappings with diagnostics. An internal cell face is never an exterior collision surface.

For contact normal n and boundary weights w, use gradients n on the sample and −wᵢ n on each supporting particle. Clamp the accumulated normal multiplier to nonnegative values. Bound tangential response by friction and normal load. Test both body orderings. Fast crossings and edge-only contacts can escape discrete vertex tests. Include thin-obstacle and glancing cases before claiming coverage.

### Drive the native cage

Use Jolt integration, edge and volume constraints. Validate positive rest orientation and track signed cell volume independently because Jolt uses absolute volume. Fail on inversion. Evaluate an opt-in signed constraint if the squeeze test fails.

Keep reference edges immutable and map them to optimized constraint indices. Store dynamic lengths and compliance per instance. For reference edge e, target length is ‖A e‖. Smooth positive axial stretch s with transverse stretches 1/√s. Update only dirty targets at a safe step boundary, wake the body and limit actuation rate and work. Preserve the native path for unmodified bodies.

### Bind and measure separately

For explicit tetrahedra, orient cells and cancel paired interior faces. Remap the exterior onto a compact mesh and retain its source indices. Use the containing cell for material coordinates and search exterior triangles for the nearest reference contact, including on concave boundaries.

Precompute triangle attachments on the boundary with zero weight at the opposite fourth vertex. Preserve shared positions at UV seams. Keep CPU reconstruction for comparison. In Forward+, upload the boundary positions and evaluate skin offsets, normals and tangent frames in the vertex shader. Update culling bounds on the host. Swapping skins must leave simulation state intact.

## Risks / Trade-offs

Contact synchronization may reduce parallelism. Compare single and multiple workers across disconnected pairs, a dense group and a shared rigid block. Measure native step time, contact jobs, waiting, rigid response and skin updates separately. Trace missed pairs, double impulses and deadlocks. Fail the first experiment on unsafe scheduling or unstable rigid feedback.

## Migration Plan

Run explicit probes only. Reapply patches on a clean pinned checkout and repeat contact and teardown checks after upgrades. Roll back by using the stock build and original player. Record owner acceptance separately before any migration.

## Open Questions

Can shared rigid feedback remain stable at the project tick rate? Which cage density and substep count preserve traversal? Is the additional synchronization cost acceptable under dense contact?
