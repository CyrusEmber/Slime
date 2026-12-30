# Enforce world boundaries in gameplay

## Why

An invalid output can close an order without producing an item. A carrier can change worlds before delivery and two worlds can exchange heat through SceneTree groups. AI-written gameplay needs checked entry points and tests that detect these mistakes.

## What Changes

- Guard production settlement, carrier authority, storage consumption and heat dispatch.
- Separate input from pickup ownership, share wild berry eligibility and use one floating pickup rest distance.
- Add focused runtime regressions and static checks to the existing verification routes. Document the interfaces in the required AI guide.

## Capabilities

### New Capabilities

- `world-boundaries` — checked transitions and executable rules for shared world services.

### Modified Capabilities

None. This complements the pending world management and simulation work.

## Impact

Resources, home care, valley sites, regional orders, animal food selection, thermal sampling, native pickup refresh, tests and developer guidance. Preserve save formats, action order, existing thresholds, scene generation and default feature switches.
