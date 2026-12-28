## Decisions
Use site-local ground surfaces and deck spans, with static barriers from the same PCG solids as collision. Build indexed polygons directly. Use an isolated NavigationServer3D map for cold path queries so overlapping local frames cannot connect. Retain only value data in the checksummed world cache. Wait for map synchronization before querying and reject partial paths. Route playback still uses NightRoute.

## Scope
Only missing ground-floor bed routes are planned. Authored routes own their berths. No runtime baking or search during gameplay. Changed layout, claims, or navigation settings invalidate cached paths.
