## Why

Changing how a fish flees or who may take a branch currently requires synchronizing engine and script code. Inventory observers can see incomplete rewards. A delayed action can outlive its authority.

## What Changes

- Keep species decisions and resource eligibility in scripts, with one rule shared by live and fallback paths.
- Complete domain effects before notifications, preserve branch identity on restore and reject stale actions.
- Retain native ordered queries, validation and motion primitives. Retire redundant experiments and unused transport.

## Capabilities

### New Capabilities

- `script-gameplay-ownership` covers script decisions, checked delivery and stale requests.

## Impact

The lake processor interface and pickup queries change together with their callers. Rebuild the custom engine once. Existing checkpoints remain readable. Preserve generated scenes, thresholds and the production movement default.
