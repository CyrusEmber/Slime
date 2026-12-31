# SlimeGame · Godot 4.7.2 · Forward+ · Jolt

## Scope

- Follow the current user request. One task at a time unless parallel work is requested. Add features only on request. Preserve other edits. Ask about consequential choices, proceed with reversible steps.
- Before editing code on every task, read [Slime's ECS architecture](docs/ai/ecs.md). For affected systems, trace the relevant entry point to its state owner and focused test before making changes.
- Start with the named target. If the answer is already available, stop reading. For implementation inspect the relevant symbol, corresponding guide section and focused test. Expand only to resolve a specific dependency or failure. Scope searches and Git diffs to affected paths. Report failures with the relevant lines.
- Skip `docs/archive/`. Leave unrelated guides, history, backups, generated files, logs, media and catalogs unopened. Use the route below only when it applies.

## Routes

- Documentation → [where to write](docs/README.md#文档归属). Update the existing owner of a rule and link to it elsewhere. For design topics, use the [design index](docs/design/README.md#写作规则).
- Models, including assets and reviews → [slime-model](.agents/skills/slime-model/SKILL.md). Model and motion clip versioning and commits → [catalog](.agents/skills/slime-model/references/catalog.md).
- Audio → [audio](docs/ai/audio.md). Other modules → [lookup](docs/ai/modules.md).
- Before visible edits follow [visual rules](docs/ai/visual.md). Models use their own capture procedure.
- New or changed UI and player-facing text must support [live Chinese/English switching](docs/design/localization.md).
- Godot runs → [Windows](docs/ai/windows.md). Keep checks hidden. Ask before opening visible windows.
- Gameplay sampling → Prefer headless checks for density, distribution, pathfinding and AI. For movement and encounters use 640×360 at minimum quality by default. Check pickup readability and animal visibility at 1280×720 on low. Use 4K at production quality for art, material and lighting acceptance. Keep physics precision, simulation rate, camera FOV and generation rules unchanged. Existing test and capture contracts retain their required resolution.

## Changes

- Explore ideas before planning. For core gameplay discuss choices and tradeoffs first. Record key decisions. For game feel change one thing, verify and wait for playtest feedback.
- When uncertain, establish a baseline and run the smallest experiment that distinguishes competing hypotheses. After repeated failures, test the shared assumption.
- Distinguish observations, inferences and unverified assumptions.
- State feature goal and verification. For standalone systems write a brief design and OpenSpec scenarios first. Use OpenSpec for complex coordination, define split ownership and interfaces, validate changed specs with `openspec validate <name> --strict`, archive after acceptance.
- Fix bugs directly with a regression test. Verify affected behavior, including integration when shared behavior changes. Report results and risks, update only affected contracts. Keep user acceptance separate.
- Wrap scratch work in `./tools/with-temp.ps1 { param($scratch) ... }`. Pass paths under `$scratch` explicitly. Wait for children inside the block. Preserve other files, permanent evidence and `temp/.gdignore`.

## Hard rules

- Keep exactly two generated scenes, `scenes/pcg_test.tscn` and `scenes/play_test.tscn`. Change `data/entries.json`, presets and generators. Never edit scene nodes by hand or add subscenes.
- Never hand-place objects to fix a shot. Keep palette hue groups fixed. Vary lightness and saturation.
- Preserve behavioral thresholds and required verification resolutions. Failed assertions must make the command fail. Follow local conventions and the [GDScript style guide](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_styleguide.html).
