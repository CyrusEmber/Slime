# Kingdom, sacred landmarks and eclipsed sky

## Ownership

A owns changes to `scripts/gen/kingdom.gd`, `kingdom_surface.gd`, `kingdom_parts.gd` and `kingdom_motion.gd` in that directory, new `scripts/pcg/ember/`, `assets/shaders/ember/`, `data/ember/`, `tests/test_kingdom_ember*.gd` and this change. Keep existing public kingdom calls, gate, bridge, weather cover, crypt access, lighting and tour working. Reuse the abbey where appropriate. A owns the church even in a village. B owns the surrounding lot, village, roads and all calls from the two entries.

Use the existing kingdom build path exactly once. The new landmark layer augments it. Any mainland-only changes to the existing city must be opt-in. Keep the real sky lighting, weather, time, player controller and global materials under their current owners.

## Shared contract v1

This section defines the interface between the landmark provider (A) and the mainland planner (B, `add-mainland-pcg`). Agree changes in both task lists before changing signatures. All values below are in memory. Use Godot world metres, Y up, XZ ground plane, integer IDs and unscaled world coordinates. No Node references in planning data.

A provides `res://scripts/pcg/ember/ember_landmarks.gd` extending Node3D. Planning calls are pure and work headless without a scene tree. Inputs and outputs are treated as read-only.

1. `static func describe(capital: Dictionary) -> Dictionary`. B supplies the selected full-size kingdom's existing `region_id: int`, `seed: int`, `center: Vector3`, `bounds: Rect2` and `gate: Vector3`. Center is the raw plan center. A accounts for `Surface.LIFT` exactly once when deriving the elevated skyline and corona. B keeps the existing city placement convention. Return `version: 1`, `skyline: PackedVector3Array` of recognizable tower targets, `corona_center: Vector3`, `corona_radius: float` and `lots: Dictionary` keyed by `chapel` and `cathedral`. Each lot gives `half_xz: Vector2` enclosing all geometry and clearances in local XZ, `height: float` above grade and `door: Vector3` at its walkable boundary. Reserve for all supported variants. The capital's own church stays inside its existing footprint.
2. B passes back that descriptor as `profile` and an array of external church sites. Each site has `id: int` unique within the external array, `kind: String` matching a lot, `seed: int`, `frame: Transform3D` with level, orthonormal yaw basis and origin at graded lot center. Local +Z faces the approach. B connects to `frame * door`. A derives the actual emitter from the built roof. Capital sources are internal to A.
3. B adds one identity-world-transform instance per active mainland world and calls `func rebuild(profile: Dictionary, sites: Array[Dictionary], library: RefCounted, weather: RefCounted, playable: bool) -> bool`. Supply the same material library and weather state as the kingdom. Return true on success. Replace previous batches, sources and collisions, including removed sites. Reject malformed data with diagnostics and no partial replacement. B removes the layer on leaving mainland mode. Preview omits gameplay physics.
4. B calls `func play_resonance(body: Node3D) -> void` once when the active camera clears the cave and can see the player core, the full solar disc and at least one skyline target together. The 18:00 alignment sets the composition. [Visibility](verification.md#opening-checks) determines when the response begins. A starts both visual responses on the same frame using a local effect on the current body. Clear transient effects on body replacement or teardown. B owns the camera and retains the once-per-run flag across landmark rebuilds. A never triggers on its own.
5. The v1 center and radius remain survey proxies. At runtime the rig binds the layer's solar_effects to the daylight direction, using the cave exit axis as west. The rig supplies its own emitter-free sphere for worlds without landmarks. Visibility uses the actual sky sphere. After sunset the key stays below the horizon and fades to zero. Night uses ambient starlight and local lights.

## Independent development

A can build a local fixture from the existing kingdom plan and generated test lots, without loading B's scripts. Publish the pure descriptor and callable surface first. A tests bounds, determinism and rendering. B tests its consumer with a test double and runs the final integrated checks. Synthetic fixtures stay in tests. No production fallback coordinates, duplicate cities or changes to the scene files.

## Capital expansion after v1

The sacred center outranks the crown. Center the great cathedral on the city axis, with a 250 m nave-and-apse building length overall and a 250 m main spire height measured from cathedral grade. Step down through five concentric rings, in order, for clergy, crown and nobility, commerce and civic life, commoners, then industry and storage. Keep the palace below the sacred precinct. Use major stairs and terraces to express the rise. Break long climbs into useful local routes. Ring radii, rise per ring, gate count and travel time remain open pending playtests.

The existing abbey and external cathedral lot retain their v1 meanings. Do not scale the current city, shrink the new cathedral to fit, or place it in an external lot. Before enabling the new capital, A and B must agree on revised bounds, gate and bridge approaches, terrain transitions, skyline, corona and opening sightlines. Recheck the depths connections at the new elevations.

## Commoners' block prototype

Use an isolated generated fixture under A's tests. Start with a 36 × 30 m parcel, six to eight homes, a shared courtyard around 10 × 8 m and three or four street entrances. These are trial dimensions. Vary frontage and setbacks around the reserved walking space. Fit later parcels to the curvature of the fourth ring.

1. Connect street entrances through the courtyard on supported ground. Reserve a return route before placing houses. Try 2.5–3.5 m main lanes and 1.3–1.6 m side passages measured between final colliders. Keep mandatory lips at or below 0.08 m initially. Use the existing stair treatment for larger rises.
2. Fit homes, yards and an accessible porch along those routes. Connect a stair, balcony, shed roof and second descent into a short overlook loop. Bridge wide alleys. Let a missed optional jump land in a reachable yard.
3. Place a cellar entrance and a drain near the courtyard. Use existing Water traversal only for optional constrictions. Keep a dry way back. Dress the block last, reserving landing space, sightlines and camera clearance. No new movement abilities or resource types.
4. Verify the finished collision layout with the actual controller. Retry only the failed connection or omit an optional branch. Reject a disconnected block with its seed and failed endpoints. Keep local variation deterministic.

### Preliminary movement evidence

Temporary 60 Hz headless trials used unloaded Primitive at volume ratio 1.0 on flat boxes. Resting width and height were about 1.01 and 0.95 m. Directional jumps with 3, 21 and 40 held ticks reached about 0.20, 0.45 and 0.67 m of belly clearance. Full charge takes 0.65 s. At 21 ticks, starting 0.5, 0.6 and 0.7 m from a flush riser, the body stayed up on a 0.20 m rise at the first two distances, on 0.25 m only at the middle distance and on neither 0.30 nor 0.35 m at any distance. At 40 ticks all three trials on 0.25 m returned below. These single trials do not establish guaranteed reach. Measure approaches, landing depth, recovery, volume and cargo before promoting any jump to a required edge.

## Visual decisions

Keep the spherical corona distinct from the crafted missing-quarter crest. Depth-test spark trajectories against actual scenery. Vary emission cadence by building size, keep individual points legible, and use independent seeded streams per source. Do not resolve the mystery with an exposed central object, permanent beam or extra sun. Clock, colour groups and rendering quality stay intact. Apply the project's visual review rules before visible work.

Keep the editable Blender arcs separate from the reduced game mesh. Check both broken ends, closed surfaces and the silhouette at gameplay and close viewing distances after reduction. Simplify the generated sphere at source. Use the emission map and animated strands to carry fine detail. Project the same moving cloud field on the solar meshes and sky. The post effect follows the active camera and solar bearing, with no solar scattering at night. Use surface shading for paving relief and canopy transmission without adding geometry or moving roads and trees.
