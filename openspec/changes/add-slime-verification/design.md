## Context

[Windows verification](../../../docs/ai/windows.md) already supplies hidden runs, engine discovery and focused checks through `verify.ps1`. [The runner](../../../tests/run.py) owns timing, batching and assertion assessment. [Godot process handling](../../../tools/godot_process.py) owns child lifetime and output limits. Keep these responsibilities together.

## Goals and scope

A fresh agent should be able to select a player action, check prerequisites, run it, inspect the result and give a reviewer a command to repeat it. Start with one fresh hidden Godot process per selected journey. This keeps the existing test fixtures independent and avoids attaching to the player's editor. Startup costs more than sharing a session.

A persistent interactive driver, arbitrary scene inspection, cloud execution, a daily audit and full feature coverage are later decisions. Add controls only when a concrete journey needs them. Existing visual capture and player acceptance procedures remain separate.

## Ownership and interfaces

| Owner | Responsibility |
| --- | --- |
| `.agents/skills/verify-slime/SKILL.md` | Short instructions for launch, diagnosis, driving, evidence, cleanup and maintenance. Load only the relevant map entry. |
| Feature map | One source for each journey's player steps, setup, driver, observable checks, caveats and links to the maintained tests. Link to product rules in their existing homes. |
| Verification CLI | Expose discoverable operations equivalent to `list`, `doctor` and `run <journey>`. Provide help and structured JSON. Resolve the route against the map and delegate to the project runner. |
| Test and process helpers | Keep existing timing, resolution, failure and timeout contracts. Record observations at the action boundary where current output is insufficient. |
| Reviewer | Evaluate presentation and game feel separately from automated evidence. |

The command spelling and file layout can follow the smallest extension of existing tools. Keep the skill thin and avoid a second registry or another assertion parser.

## Initial feature map

| Player question | Existing driver and observations | Limits to disclose |
| --- | --- | --- |
| Does a charged jump rise higher than a tap? | [movement](../../../tests/test_movement.gd) drives movement and jump actions and measures both rises. | Controlled test room and action injection. Physical bindings and perceived feel remain untested. |
| Can I place a building and cancel preview? | [build_menu](../../../tests/test_build_menu.gd) opens the menu, confirms Enter leaves placement unchanged, sends a left click and cancels with a right click. | The fixture provides resources and chooses a valid position. Later direct placements do not prove pointer input. |
| Does switching language preserve the active selection? | [language](../../../tests/test_language.gd) checks translated panel text, selected recipe and F10 switching. | The button signal is emitted directly. Record the keyboard route separately. A pointer hit test would need separate evidence. |

## Run and evidence lifecycle

1. Diagnose local prerequisites without importing assets or changing settings. Check the selected engine, required runtime dependencies, project discovery and route availability. Report corrective steps for missing prerequisites.
2. Launch only the selected driver. Give each run separate scratch state and evidence paths. Establish readiness through a scenario-specific observation such as an open menu before exercising its controls.
3. Record the action and its outcome, including measured values when available. Separate fixture setup from actual inputs. Use the runner's existing failure assessment and require the mapped evidence to be present.
4. Keep a concise manifest and relevant output under a unique persistent location such as `output/verification/<run-id>/`. Include the journey, rerun command, engine, relevant preset or seed when applicable, result, diagnostic details and artifact paths. Report any evidence write failure.
5. Release owned processes and scratch state on success, failure or timeout. Confirm retained evidence is readable after teardown. Never clean by process name.

## Maintenance and rollout

Follow the map from a cold start and compare expected outcomes with focused source and live runs. Fix stale instructions or driver gaps in their owners and rerun the affected journey. Report product failures independently. Missing prerequisites leave coverage blocked. Expand after reviewing the pilot's usefulness, startup cost and evidence size.
