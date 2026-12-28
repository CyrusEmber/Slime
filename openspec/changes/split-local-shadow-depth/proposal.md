## Why

At spawn a moving gel invalidates the bench lamp's cubemap, replaying about 243 draws even when the room stays fixed.

## What Changes

Reuse static depth for opted-in laboratory cube lights and draw dynamic casters with the original shader and filter. Keep directional shadows unchanged.

## Impact

Forward+ engine overlay, generated laboratory lights, 4K regression and frame timing checks.
