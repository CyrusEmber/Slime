## Why

Slime already has focused Godot checks. A new agent still has to trace test code to learn which player actions a check drives, what it sets up directly and which observations survive the run. The usual passing summary prints only one metric. A reviewer needs a reproducible path from a gameplay question to evidence.

## What Changes

- Add a project-local `verify-slime` skill with an on-demand feature map, starting with movement and jumping, building placement and live language switching.
- Expose a small control interface for discovery, read-only diagnostics and isolated headless journeys. Reuse the existing test runner, assertion policy and process lifetime controls.
- Preserve reproducible evidence for success and failure. Document how to distinguish an outdated map, a broken driver and a gameplay regression.

## Capabilities

### Modified Capabilities

- `verification-tools` gains player-facing discovery, readiness checks, journey evidence and maintenance scenarios.

## Impact

The proposed changes affect project skill files, verification helpers, focused tests and local evidence output. Existing verification commands and gameplay behavior stay compatible. No new scenes, game rules, permanent background services or scheduled jobs are proposed.

The approach adapts [pstack's verification guide](https://x.com/poteto/status/2094457600259842065) to Slime's existing Windows and Godot workflow.
