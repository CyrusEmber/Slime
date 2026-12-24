## Context

The island already has a continuous ring mesh, a high resolution shallow water domain, playable cities and an editor. Changing the scale of those assets would also scale jump distances, seed banks and the underground route. Keep the northern island in metres and connect a mainland on its southern side. Treat the river as a lowland tidal estuary sharing the sea's datum. Keep the ocean travel samples outside construction footprints.

## Interfaces and ownership

- P0. The region plan owns serialization, region rolls and lock semantics. The valley plan owns the world bounds, independent terrain seed, deterministic named random streams, 64 m cells, and generation dependencies. Persist authored inputs only. Old drafts without a valley must remain usable. Only a change in geographic inputs rebuilds the base height field.
- P1. The field owns drainage, banks, elevation, ground sampling and habitat classification. Render and Jolt sample the same triangulation in world space. Water consumes a separate bed feed. Preserve the original island bed, beach and river solver resolutions. Build from global samples before cutting tile borders.
- P2. Resolve requested sites against the field, masks and other footprints. Plan paths before scatter, follow dry terrain and bridge channels. Reserve approach space before placing vegetation. Keep functional entrances, weather cover, collision and pickups in agreement with preview landmarks.
- P3 and P4. Architecture consumes local footprints and independent site seeds, retaining complete structural collision pieces. Add visual production clues, old flood works and alternate passages usable by a slime. Existing combat, movement, building and inventory rules remain authoritative.
- Crest uses the existing island mirror plane for the entire estuary. The mainland batches share the shore camera layer. Isolate the clipping code for reflective wood and masonry in two library variants so the island's existing architecture keeps its original shader. Register both before the fixed weather samples are created.
- F7 and play share generation. Draw planning overlays only in the editor. Rebuild dependent content on edit without accumulating old batches or leaking resources across F7. A scene switch retains the in-memory plan, including edits not yet saved.
- Cache each preview's packed road channels independently of the next survey, including wear and paving. The editor publishes immutable bed snapshots on changes to grading. On the render thread replace only the reserved mainland slice in Crest's map buffer. Leave island depth, foam and the other examples intact.
- Store the selected region and atlas coordinates in memory on the outgoing editor. Pass them with the plan across ordinary play, site trials and restarts. Do not put transient camera state in the draft. Keep the normal gate start and the original den-based survival checks distinct.
- Use the access point at the end of the dry road as the trial checkpoint. At flooded ruins, shape a small level landing there after solving the path. The sloped approach must still lead down to the unchanged waterline. Keep the ordinary gravity, grip, controls and landing height.
- The existing seed button rerolls regional content. A separate field in the atlas applies a terrain seed on submit. Construct the replacement from a copy of the authored draft and transfer the active selection and viewport. This lets a designer compare a coastline under the same exclusions without a file round trip. No input automatically overwrites the saved draft.

## Performance and tradeoffs

Keep expensive meshing out of per-frame code. Tile terrain and group repeated scenery spatially for culling. Preserve complete near geometry, numerical contact thresholds and all existing render settings. Check remote views and the original gate and shallow bank. Large sparse collision compounds, changes to the existing coast and a per-frame scan of every grass blade are unacceptable.

The 4K comparison also exposed a regression shared by the control and the valley. A conditional atomic write to the sun history buffers kept occluded fragments expensive even with denoising disabled. Use an existing Forward+ specialization word to expose history availability to the compiler. Keep the per-view and per-frame guards, the ubershader fallback, PCSS sample locations, filtering, MSAA and history generation rules. The project engine overlay owns the change. No generated engine files are source edits.

At the chia shallows the original island is a single continuous 43,968-triangle mesh. Jolt chooses one closest triangle per mesh for each movable particle. Cutting the mesh at cell boundaries could change that choice. Keep both the original mesh and its full search. Use the existing Jolt simulation workers to claim disjoint vertex ranges on large cages, and transfer the complete group to one solver only after every range finishes. Sensors, response, FEM and writeback keep their original ordering.

At shutdown a released script can also release its parent. The engine overlay lets GDScript detach the current entry and start again at the live list head after releasing its reference. A small isolated inheritance fixture catches leaked scripts and invalid iteration without changing the game lifecycle.

## Validation

Exercise both entries, seeded plans, independent rerolls, old drafts, blocked placements, borders, real ray contacts, roads and bridges, submerged features, and scene switching. Record paired 4K evidence on the working tree before and after. Keep visual acceptance separate.
