## Why
Water queries cross the CPU and GPU boundary every active frame. Script loops repeatedly assemble requests, decode 192-byte records and calculate velocities.
## What Changes
Add a synchronous C++ batch helper at each existing phase. Retain GDScript reference paths, asynchronous completion and the current GPU solver.
## Impact
CrestPreview and the custom engine module. No changes to shader inputs, cadence, gameplay thresholds or probe counts.
