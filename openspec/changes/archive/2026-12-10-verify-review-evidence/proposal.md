## Why

A failed interaction phase can pass the suite. A failed comparison or measurement can produce a success message and an incomplete review. Promotion can recapture the scene and index it twice. A fresh checkout also lacks the original screenshot baselines.

## What Changes

- Define when named and full test runs may report success, and retain the existing physics acceptance limits.
- Document how to capture a baseline before editing. Protect baseline and completed captures from reuse of their labels.
- Require a successful, complete capture before indexing. Publish the evidence already reviewed and update its existing verdict.
- Refer visual acceptance to `docs/contract.md`. Report observations and target misses without retuning the scene as part of a tool fix.

## Capabilities

### New Capabilities

- `verification-tools` defines the exit status, evidence and publication behaviour of the existing test and round commands.

## Related changes

Document ownership, drift detection and migrated reference assets are covered by [repository maintenance](../maintain-repository/proposal.md). The [water-body change](../water-body/specs/water-immersion/spec.md) covers the density-to-float-height requirement. This change is for review before implementation.
