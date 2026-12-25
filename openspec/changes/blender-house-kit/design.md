# Residential components

Blender owns component geometry, named finishes, material charts and seams.
Export indexed faces in local metres, +Z facing the street. The game sizes
structural members to the lot, recomputes metric charts after fitting and
instances rigid joinery without stretching the fittings. Group triangles
by finish and lot. Keep the structural silhouette at distance.

The surface builder owns wall openings, eaves and frame transforms. Parcel
continues to own porch, loft and stair support. Furniture keeps the same
contact order. Use the structural geometry for collisions and the existing
continuous stair support for traversal. Keep the lamp cage. Do not change
camera or controller parameters. Test UVs, physical openings, route sweeps
and matching pre/post images before handoff.

## Results

Blender 5.3.1 generated 20 components. The source is the versioned builder
and the local draft is `production/.local/architecture/houses/20261225-014548/house-kit.blend`.
The world preset selects detail 3346989536. Both scene entries produced
5 street houses and 8 courtyard houses. The audit checked 146 through
openings from both sides. The 13 shells use 39 material surfaces, 197900
near triangles and 82544 far triangles. The largest relative UV edge or
area error was 0.000024785 or less. Counts exclude separate furnishings,
lamps, plants and ground batches.

The empty return out of the east cottage exposed a 0.307 m release step.
The camera now sweeps its final return step. The sequential 2485 route
also exposed a 20.92 degree turn at the north porch. When a combined yaw
and pitch change is blocked, try directions within the same angular limit
before falling back to the clear arm. That route now peaks at 4.31 degrees
or less there. The original thresholds and camera profile are unchanged.

The four world recipe route checks observed 45375 samples with zero
obstruction, offscreen or cropped frames. The separate extended route
also passed the drain and recovery checks. The release spike reproduced
in headless physics. The paired GPU recordings did not show that exact
spike. Review `20261225-014920-inn-camera-release` covers the unloaded
turn. Review `20261225-014548-house-joinery` uses identical scripted
camera paths, with some street views blocked by surrounding geometry.
The facades folder isolates the final building meshes and furniture.
Manual acceptance remains open.
