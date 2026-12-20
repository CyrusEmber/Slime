# SlimeGame

Godot 4.7.2 · Forward+ · Jolt Physics

## Collaboration

- The user's current instructions take precedence over skill guidance. Respect safety and permission boundaries.
- Work on one task at a time unless the user explicitly requests parallel work. Add features or systems only when requested.
- When discussing ideas, explore mechanics, tradeoffs and game feel. Leave room for the user to experiment before turning ideas into plans.
- When tuning game feel, make one small change, verify it and wait for playtest feedback before deciding together what to try next.
- Proceed with reversible work. Ask when a consequential choice needs the user's judgment.

## Everyday workflow

Choose the workflow by task. The agent drafts and maintains the relevant docs. The user guides creative choices and judges playtests.

| Task | Default approach |
|---|---|
| Shadow, color or movement tuning | Make one small adjustment and compare the result in play. |
| New visual effect | Prototype first. Keep review evidence and document the design once accepted. |
| Standalone system such as day/night, weather or building | Write a brief design and OpenSpec with acceptance scenarios before implementation. |
| Core gameplay such as survival, evolution or colony life | Discuss player choices and tradeoffs first. Record key decisions and why they matter. |
| Bug fix | Fix directly and add a regression test that catches the original failure. |

- For implementation, consult the relevant code and [module guide](#where-to-look). Respect existing work and skip `docs/archive/`. Keep changes small and avoid speculative systems. For a feature, state the goal and how to verify it.
- Verify the affected behavior with a check that would catch a regression. Inspect visible changes in play or matched views. Report results and remaining risks. Update only affected contracts or instructions.
- Use OpenSpec when it helps coordinate complex, long-running work. When splitting work, define interfaces and file ownership. Keep implementation, verification and acceptance distinct. Validate changed specs with `openspec validate <name> --strict` and archive after acceptance.

## Temporary files

- Keep one-off scripts, logs, diagnostic images and other scratch files under `temp/` at the Slime project root. Never scatter them in the root or source directories, regardless of filename prefix.
- Use `./tools/with-temp.ps1 { param($scratch) ... }` for a task. Pass paths under `$scratch` explicitly for scripts and redirected output. The helper sets `TEMP`, `TMP` and `TMPDIR` for child processes and removes its own folder on exit. Wait for child processes to finish inside the block.
- Clean up any manually created scratch files when finished. Preserve `temp/.gdignore`, other tasks' files, permanent tools and review evidence in their designated locations.

## Non-model visual comparisons

- For PCG, LOD, slime forms, gameplay tuning and other non-model visual changes, capture **both screenshots and a short video before editing and again afterward**.
- Capture the actual starting workspace, including relevant uncommitted edits. Use the background capture workflow below or the model's existing render tools. Repeat the same scene, seed, camera, crop, lighting, resolution, input sequence, timing and playback speed. Frame the affected part closely. Use a turntable for static assets, a distance sweep for LOD and the same gameplay action for features. For a new feature, record the same scenario before it exists.
- Create a fresh `screenshots/review/<YYYYMMDD-HHMMSS-subject-change>/` per iteration. Put the baseline in `v1/` and the result in `v2/` so the board opens that exact pair. Save identically named PNGs for matching views and a browser-playable `motion.mp4` in each folder. Reuse matching visual-round captures when available. Preserve older comparisons.
- Verify that the project board discovers both versions under **自定义对比** and include the entry name and evidence links in the reply. Inspect the paired images and check synchronized playback and seeking where applicable. Retry failed captures. Report any missing evidence or alignment limits explicitly. Never substitute the result for a missing baseline. Keep gameplay checks and owner acceptance separate.

## Visual design and verification

- When explicitly requested, show Hero1 comparisons from matching cameras alongside the design reference where available.
- Before adding or substantially changing an effect, inspect it in game, research proven approaches and favor reuse. For small adjustments, inspect the affected view.
- Consider **physical realism → optical realism → stylization** in that order. Choose the simplest approach that meets the goal in normal play.
- For significant visual work follow [Visual rounds](docs/playbook.md#visual-rounds). Limit a controlled round to two parameter groups. Record measurements and review matched views or replays before handoff. Publish only after acceptance and authorization.
- For water and ripples use visible behavior, focused gameplay checks and round metrics. Skip CPU/GPU parity tests and byte-identical capture comparisons.

## Running Slime on Windows

Keep checks in the background and hide console windows. Ask before opening a visible window unless explicitly requested. Use approved desktop execution for Godot in Codex. Sandboxed Mono can report missing assemblies.
Use the console executable with `--headless --path <repo>` for logic tests. For GPU checks use [capture.py or round.py](docs/playbook.md#visual-rounds).

Double-click `run-slime.bat` to open this project in the custom editor. F5 and F6 on either scene start at the kingdom gate with the village on the same island. F7 opens region editing. Keep both entries single-purpose and free of mode-selection arguments.

| Goal | Command |
|---|---|
| Focused gameplay check | `./verify.ps1 bounce movement` |
| Gameplay integration or full verification | `./verify.ps1` |
| Docs, scenes and Python tests only | `./verify.ps1 -Quick` |
| Regenerate both scenes | `python tools/generate_entries.py` |
| Visual comparison | `python tools/round.py <label> <baseline> [shots…]` |

For live Godot inspection, use Godot MCP when connected. If needed, run `./tools/start-slime-mcp.ps1` before opening the chat.

## Hard rules

- Keep exactly two generated scenes, `scenes/pcg_test.tscn` and `scenes/play_test.tscn`. Change `data/entries.json`, presets and generators. Never edit scene nodes by hand or add subscenes.
- Never hand-place objects to fix a shot. Keep palette hue groups fixed. Vary lightness and saturation.
- Preserve behavioral thresholds and resolution. Failed assertions must make the command fail. Follow local conventions and the [GDScript style guide](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_styleguide.html).

## Where to look

- For model creation, editing, asset management or review, use [slime-model](.agents/skills/slime-model/SKILL.md).
- At the end of each iteration, save the affected part to `production/.local/<model>/<part>/draft.blend` and run `python tools/model.py sync <model> <part>`, even with the board closed. Confirm its version, views and GLBs before starting the next iteration. For multi-part work, sync and verify every requested part independently. An assembly sync covers only the assembly.
- Register each part's matching design crops in its profile before sync. Verify that each iteration opens against the correct artwork on the board. Flag mirrored, occluded and unavailable angles. Preserve existing version records when adding review art.
- The board and `python tools/model.py sync --watch` also submit changed drafts after 10 quiet seconds. Rechecking an identical draft adds no version. Report failures. Adoption and acceptance stay manual.
- For Git, keep only each unit's review images matching `latest/revision.json`. Explicitly stage those images with `git add -f` and untrack older images with `git rm --cached`, preserving local files. Keep Blender projects and board preview GLBs local. Retain required runtime GLBs and version metadata.

- [Entries and presets](docs/modules/scenes.md) · [Slime physics](docs/modules/slime.md) · [Forms](docs/modules/forms.md) · [Inventory](docs/modules/inventory.md)
- [Island](docs/modules/islet-environment.md) · [Island AI](docs/modules/island-ai.md) · [Water](docs/modules/water.md) · [Props](docs/modules/procedural-props.md) · [Materials](docs/modules/materials.md) · [Render rig](docs/modules/render-rig.md)
- [Design](docs/design/README.md) · [Roadmap](docs/design/roadmap.md) · [Visual contract](docs/contract.md) · [Reviews](docs/diorama-reviews/index.md)
- Adopted behavior lives in `openspec/specs/`, active plans in `openspec/changes/`, and major decisions in `docs/decisions/`.
