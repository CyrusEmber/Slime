## Why

Slime has many checks but a contributor working on a player action must still read drivers to find the right checks and understand their limits. The [pilot](../add-slime-verification/proposal.md) maps three journeys. A file count cannot tell us whether a player can reach a feature or which checks guard it.

## What Changes

Apply [Poteto's verification guide](https://x.com/poteto/status/2094457600259842065) in four stages.

1. Inventory and run the existing suite before refactoring. Deliver a baseline report with outcomes, costs, failure diagnoses and a decision for each check.
2. Repair confirmed harness defects and refactor existing drivers based on measured problems. Demonstrate retained coverage and failure detection.
3. Apply Build the Lever to proven gaps. Connect the Verification Skill, Feature Map and Control CLI to the revised drivers and their Evidence.
4. Repeat the baseline workloads, publish comparable results and establish Maintenance through audits and fresh-session replays.

## Implementation status

See the [measured results](verification.md) and [task checklist](tasks.md). Both independent sweeps completed. Full verification remains blocked and the coverage review is open.

## Capabilities

### Modified Capabilities

- `verification-tools` gains measured baselines, evidence-driven test refactoring, feature-based selection, reusable controls, comparative reporting and drift detection.

## Impact

Affects test drivers, runner, verification helpers, project skill and reports. Preserve pilot commands, [Windows workflow](../../../docs/ai/windows.md), runner contracts and visual requirements. Track gameplay defects separately. Test retirement requires separate review. No scheduled jobs, cloud infrastructure or automatic deletion of evidence. Pilot acceptance remains independent.
