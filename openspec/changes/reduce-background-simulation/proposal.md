## Why

Sheltered spawn still spends physics time scanning dormant animals, polling dry pickups and checking already ripe plots.

## What Changes

Reuse actor distance and visibility for presentation, prune impossible encounter candidates, skip redundant dry pickup work, and track growing crops separately from stable harvests.

## Impact

Meadow AI and encounters, passive pickup water queries and crop lifecycle. No changes to simulation frequency, interaction ranges, wildlife survey or save data.
