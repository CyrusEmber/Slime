SurfaceImpacts publishes supported contacts with shape, position, size and motion.
SnowTracks retains a bounded world-space history with separate player and crowd
budgets. It rasterizes oriented stamps into a camera-local GPU texture. Each
receiver checks its own height and retained snow before shading compressed
centres and displaced edges. Stamps age in simulation time. Snowfall accelerates
burial and complete thaw clears history. No trail connects airborne samples.

The 1024 × 1024 HDR texture covers 25.6 m around the camera. Each stamp stores
compression, a raised edge and elevation relative to the current coverage area.
The player keeps 256 contacts and nearby AI share 768. Oldest samples expire
after 45 simulation seconds without fresh snow or 9 seconds at full snowfall.
The texture is created on first use. It does not change collision geometry.

Merge both queues by contact sequence before drawing. Each pixel identifies
the winning stamp. A small table caps its snow depth per receiving material
at the minimum since contact, so new snow cannot reveal a previously bare
patch. The receiver applies its local slope and grain to that depth. Reject
submerged and sheltered contacts before recording. The last supported player
position updates independently of the spacing between sliding marks.

Run `./verify.ps1 snow_tracks grass_contacts puddle_contacts movement pounce weather_timeline material_wetness`.
Run `tools/check_snow_tracks.gd` on the GPU to check shape coverage, elevation,
the empty flight interval, camera movement and thaw.
