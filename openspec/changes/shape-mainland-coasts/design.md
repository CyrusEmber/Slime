## Decisions
ValleyField owns the coastline, elevation, ocean bed and cache key. Measure distance in grid metres from the seeded coast. Use the prevailing direction from the base weather profile shared by all current routes. Incoming wind against an exposed mountain face favours rock. Sheltered lowlands and mouths favour sand or sediment. Blend profiles across the waterline and back into the original hills and drainage. The existing terrain shader may reveal rock on steep wet faces. The solver consumes the resulting bed without any new parameters.

## Verification
Capture opposing coasts at the same latitude, hour and weather seed before and after generation changes. Check multiple seeds, river outlets, playable routes, pier clearance, terrain and bed agreement and depth continuity.
