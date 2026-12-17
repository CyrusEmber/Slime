## Why

A part revision currently depends on directory names, prior renders and crop constants spread across Blender scripts and the browser. A change of camera or design can silently mix references. Repeatedly locating, cropping and capturing the same material also costs time on every AI-assisted revision. A reviewer needs to see which evidence supports a result and which work still needs a decision.

## What Changes

- Give each model a production workspace inside `assets/models/production/`, isolated from Godot import. Replace the model scripts' use of `output/` through an inventory, verified migration and reversible cutover.
- Extract a reusable spatial baseline from the original GLB. Preserve full sections, surface features, proportions, joint estimates, orientation, attachment constraints and corrections. Register original art once per design, part and view.
- Give the current coding assistant a local command to collect task-specific measurements, constraints and actual images before editing. Reuse matching captures and report missing, stale or ambiguous evidence.
- Share comparison and export logic between the CLI and the existing board. Keep the main review surface small, add video playback and separate production, checks and human acceptance.
- Pilot the workflow on the Ashen Dawn left greave and its knee and ankle interfaces. Check portability against Hero1's single mesh and asymmetric armor.

## Capabilities

### New Capabilities

- `model-production`: Model workspaces, spatial analysis, reference registration, revision lineage, assemblies and migration.
- `model-ai-context`: Local, reproducible retrieval of task-specific images and spatial evidence for the current assistant.
- `progress-review`: Shared comparison, media review and progress records reusable by future game modules.

### Modified Capabilities

None. Existing armor and survival asset review criteria remain in force.

## Impact

Affected areas include the model generators and review scripts under `tools/`, `tools/model_board.py`, `tools/model_board.html`, project workflow instructions, tests and model production files. The future migration covers model-owned data, including existing archives and references. Runtime bindings, generated scenes and unrelated outputs remain in place. External AI services, publication and a game-wide dashboard are outside this change.
