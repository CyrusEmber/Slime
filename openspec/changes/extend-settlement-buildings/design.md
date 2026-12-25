# Building and room ownership

- Blender owns metric profiles, joinery and glazing. Flat, arched and regional
  windows share a 720 × 960 mm rough opening and a solid 12 mm pane. Use a
  single visible surface from either side and retain clear sight at far LOD.
- The lot recipe owns its outline, exterior directions, door and window bays.
  Emit wall pieces between apertures. Keep party walls blind and separate
  decorative elements from the transparent material. Use segmented radial
  bays on round buildings. Preserve the original trim, rooflines and moving
  parts where those belong to a landmark.
- The site owns the seed, ground transform and a reusable furniture pool.
  Reserve the door, turn and interaction volumes first. Place the primary
  furniture by role and add small objects only on valid supports. Furnishing
  must not advance the site's decoration stream.
- Preview and play consume one assembly. Render by house and material family,
  use the source triangles for the shell, panes and each furnishing in play,
  and keep pedestrian route grids separate from player collision.
- Validate the lot and its surroundings. Walk from the approach to the room
  and back with the production camera, including turns, stairs, the mill
  pantry and the original capital routes. Keep the existing thresholds.
- Keep the camera's angular limit active while it retracts past a tight
  obstacle. A direction probe must cover at least the body radius before a
  path can be discarded. Limit the resulting travel to the free distance.
- The street above the abbey ramp sets the headroom. Keep the main descent
  low and finish with a gentler section that meets the sanctuary platform.
  The platform course dimensions and vault scale determine the endpoint.
- The activity system owns deck combat. Use the generated door frame to
  approach an occupied threshold at one side, preserving reach and damage.
  Keep narrow work bays and the granary's open drain in the site recipe.
- A gatehouse backs onto the walled deck's curtain wall. The same aperture
  cuts the brick courses, dark backing and collision boxes. Each brick keeps
  its original random draw even when the opening splits it. Stone reveals
  join the two wall layers. The optical check extends through both layers.
- A deck porch's board pitch, drip rail and rain map share one cross section.
  Ground patrols favour cells away from landings, without removing links in
  narrow streets. Project blocked patrol stops to free cells at build time.
  Keep combat on its original grid. The courtyard sends its porch footprints
  and turning clearance to resident placement, including the capsule radius
  when choosing a break position.
- Compare local transforms and materials exactly between the two entries.
  Check site transforms separately because island play lifts the capital by
  4.25 metres over its vault. Mainland landmarks already supply that lift to
  the editor. Render the longest clear lower window in every room separately
  from the moving follow-camera tests.
- A fixed framing radius misses Water elongating at a slit or spreading
  over the ground. Use the current and previous surface samples to balance
  the view along the opening, then lift with the width as the body clears.
  Limit this adjustment to constrained crawling in Water form. Verify the
  actual projected vertices separately, with four sight probes at 99.5% of
  the distance from the centre to the silhouette to avoid floor contacts.
- Keep the player's movement basis independent of the camera correction.
  Probe in front of and behind the body for low beams and parallel walls.
  Retain a clear sightline as the player releases crawl. Keep the training
  roof in its existing exclusion list.
- The pantry worktop, shelves and side gap share the same dimensions as
  the garden exclusion. Check the decorative meshes as well as the physics
  surfaces. Reserve the loading end of the drain before selecting the free
  side of the market stall for the barrel.
