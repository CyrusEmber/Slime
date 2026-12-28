## Why
Each settlement currently starts its own physics ray search on entry. The resulting fixed walks are lost on reload.

## What Changes
- Generate local NavigationMesh polygons from PCG settlement geometry and cache geometry and night paths with WorldCache.
- Resolve missing night routes during loading. Preserve authored walks, night movement, and exclusive bed claims.

## Impact
PCG supplies site geometry, settlement AI owns claims, and WorldLoad waits for navigation. Patrol, combat and animal movement remain unchanged.
