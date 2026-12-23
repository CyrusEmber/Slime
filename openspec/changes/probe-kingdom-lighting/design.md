## Scope

The architecture generator owns fixture transforms. The surface owns local lights and inherits its cutaway visibility. The island sky provides the recorded dusk level. Do not add a shadow caster or move geometry. Forward+ must work without hardware RT.

## Experiment

Use the existing play entry and a static snapshot of kingdom triangles. Compare native clustered lights at increasing counts and independently evaluate direct-light reservoir sampling with shadow rays against an exhaustive reference. Keep the normal resolution. Report complete frame and isolated dispatch timings separately. Use a fixed view for temporal history and invalidate it between configurations. No third-party engine or SDK code is required.
