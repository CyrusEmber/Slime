## Why

The soft-body hero is the most visible reflective surface. The current ray reflection prototype includes rigid town pieces and armor, while the deformed slime only keeps its analytic Fresnel and environment response.

## What Changes

Add an opt-in screen-space reflection pass inside the slime material. It will use the current frame's depth, color and deformed surface normal, with roughness-aware samples and an environment fallback. The implementation stays independent from the hardware RT switch.
