## Why
One terrain body can contain several surfaces. Body-wide audio tags cannot distinguish the contact point or shapes in a compound collider.

## What Changes
Add a shared world contact query for generated terrain, props, structures and bodies. Expose support samples and route impact audio through the same resolver.

## Impact
Keep collision geometry, physics settings, damage, rendering and the existing sound library. Jump sound changes are deferred.
