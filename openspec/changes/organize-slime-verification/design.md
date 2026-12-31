## Context and decisions

Use the existing [pilot map](../../../.agents/skills/verify-slime/feature_map.json) as the maintained source for intent and coverage. Generate the inventory from current files and entry points. Join the two by stable driver references. A separate hand-maintained test catalog would duplicate runner decisions and drift when files move.

## Delivery and ownership

| Stage | Owner | Hand-off and exit check |
| --- | --- | --- |
| 1. Measure | Verification helpers and existing entry points | Reconcile discovery and publish a baseline with a decision for every check. |
| 2. Refactor | Runner and driver maintainers | Deliver tested changes linked to findings, with preserved behavior and negative cases. |
| 3. Integrate | Skill, CLI and evidence owners | Connect the revised checks to actions, verify both directions and compare direct and routed results. |
| 4. Compare and maintain | Suite and skill maintainers | Publish matched results, demonstrate independent use and detect a deliberately stale entry. |

The CLI owns selection and presentation. Drivers own actions and assertions. The runner owns timing, grouping and verdicts. The process helper owns child lifetime. Existing capture and performance tools own measurements and artifacts. Product rules and thresholds remain with their current owners.

## Measurement and refactoring decisions

Capture the working revision and relevant local changes, engine, machine, commands, scenario inputs, cache state, timing and resolution before editing drivers. Run Quick and full verification through the documented entry points. If a prerequisite stops discovery or execution, preserve that failure and run independent checks separately where supported. Record standalone and grouped costs separately. Repeat suspect cases under matched conditions and retain every attempt.

Join results to inventory IDs. For each check record the finding, supporting run, decision and expected benefit. Keep stable checks. Repair faulty fixtures, split unrelated responsibilities, share duplicated setup, rewrite misleading interactions, remove measured overhead or add missing observations as warranted. Preserve distinct input paths when sharing code. Require a coverage comparison before consolidation and separate review before retirement.

Use the pilot observations as starting hypotheses. Reproduce them on the current tree.

| Path | Experiment and decision |
| --- | --- |
| Runner timeout | Raise a timeout at the process boundary with partial output. Verify both single-case callers preserve the diagnostic and return failure without an unpacking exception. |
| Language | Check isolated settings write and reload before attributing downstream failures. Test persistence, signal, F10 and selection separately. Keep unexplained failures open. |
| Build menu | Measure a focused placement path against the integrated route including startup. Preserve storage and menu transitions in the full route. Compare diagnostic precision and total launches before retaining a split. |
| Movement | Extract both jump rises and existing verdicts from the same run. Compare structured values against raw output and reject incomplete proof. |

For each change map old observations to new checks, rerun the affected paths and exercise an isolated failure. Compare equivalent workloads separately from newly added coverage. Report regressions and inconclusive results alongside improvements. A shorter run that omitted checks cannot establish a speedup.

## Inventory and Feature Map

Start with the named and full discovery paths in [tests/run.py](../../../tests/run.py), Python discovery, [verify.ps1](../../../verify.ps1) and documented verification entry points under tools and engine. Record scope, exclusions, helpers, standalone probes and unresolved candidates. Compare working-tree discovery with tracked paths so local-only inputs remain visible. Count files, runnable cases and mapped actions separately. Previous counts are observations, never targets.

Group the map by body and movement, life and evolution, survival and interaction, construction and production, animals and ecology, world and saves, presentation and controls, and technical systems. Cross-check maintained product guides for missing actions. Support many-to-many links. Each entry gives a stable ID, searchable names, rule link, starting state, player steps, shortcuts taken by the fixture, driver and observation references, related checks and limits. Mark partial, manual, blocked and uncovered paths explicitly. Keep last-run verdicts in reports.

For example, building placement and storage can share one driver. A failure in storage keeps the driver red even when placement succeeded. Record the successful click independently. A direct language signal provides no evidence of pointer hit testing.

## Verification Skill and Control CLI

Keep the skill short. Load only relevant entries. Explain when to choose Quick, focused checks, related regressions, a player journey or full verification. Route visual and performance questions to their own tools. Expose inventory, search, plan, run, compare and audit through discoverable operations with help and JSON. Preserve list, doctor and run by journey ID. Preview resolves prerequisites, reasons and exact commands without launching Godot. Deduplicate only identical invocations with equivalent setup and isolation. Preserve route order and fresh-process requirements.

## Evidence and Maintenance

Preserve per-run pilot records. Ordinary checks can retain their existing summaries. Link raw logs, measurements with units, screenshots, recordings or traces when relevant. Compare recorded baseline and candidate under matching conditions. Keep failed attempts and blocked paths visible. No automatic promotion or cleanup of retained evidence.

Run a read-only audit on demand and during relevant changes. Reconcile paths mechanically and review semantics by replaying affected journeys from a fresh start. A valid file path alone cannot establish working input. Rank gaps by player impact, frequency and cost. Extend existing drivers first. For example, if confirmed missing, test a pointer click at the visible language button and observe the active recipe. Keep controls inside owned hidden fixtures. Avoid a general interactive service.

## Risks and rollout

Inventory can miss dynamic routes. Report unresolved entries for review. Broad regression plans can be costly. Show scope before execution and keep GPU work explicit. Compare representative routes with direct commands at each stage. Existing direct commands remain available if a new route fails. Review proposed merges or removals separately.
