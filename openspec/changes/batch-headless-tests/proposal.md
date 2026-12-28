## Why

The suite starts Godot 195 times. Even ten small checks took 31.6 seconds locally.

## What Changes

Reuse one headless process for compatible checks. Preserve standalone invocation,
explicit failure codes, time limits, test counts and isolation for other checks.

## Impact

Only the test harness, opted-in fixtures and verification instructions change.
