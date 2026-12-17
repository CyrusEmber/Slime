# SlimeGame

Godot 4.7.2 · Forward+ · Jolt Physics

## Collaboration

- The user's current instructions take precedence over skill guidance. Respect safety and permission boundaries.
- Work on one task at a time unless the user explicitly requests parallel work. Add features or systems only when requested.
- When discussing ideas, explore mechanics, tradeoffs and game feel. Leave room for the user to experiment before turning ideas into plans.
- When tuning game feel, make one small change, verify it and wait for playtest feedback before deciding together what to try next.
- Proceed with reversible work. Ask when a consequential choice needs the user's judgment.

## Everyday workflow

- For implementation, consult the relevant code and [module guide](#where-to-look). Respect existing work and skip `docs/archive/`. Keep changes small and avoid speculative systems. For a feature, state the goal and how to verify it.
- Verify the affected behavior with a check that would catch a regression. Inspect visible changes in play or matched views. Report results and remaining risks. Update only affected contracts or instructions.
- Use OpenSpec when it helps coordinate complex, long-running work. When splitting work, define interfaces and file ownership. Keep implementation, verification and acceptance distinct. Validate changed specs with `openspec validate <name> --strict` and archive after acceptance.

## Model production

Before editing model geometry, run `python tools/model.py context <model> <part> --revision latest --views front,left --focus silhouette,fit` with the requested views and focus. For Ashen Dawn's left greave use `ashen_dawn greave_l`. Pin the returned revision for follow-ups such as `--revision v4 --interval 190 200 --frame world --feature front`. Read the returned art, adjacent context, GLB projection and candidate images with the local image reader alongside the joint frames and section rows. Paths alone do not count as visual evidence. Preserve confirmed anchors. Report unavailable, mirrored, stale, occluded or conflicting evidence. Record the IDs actually used in the new revision's `evidence` field. Keep retrieval offline.

## Visual design and verification

- After each Hero1 model revision, include side-by-side before and after images from matching cameras in the reply for user review. Show the design reference alongside them where available.
- Before adding or substantially changing an effect, inspect it in game, research proven approaches and favor reuse. For small adjustments, inspect the affected view.
- Consider **physical realism → optical realism → stylization** in that order. Choose the simplest approach that meets the goal in normal play.
- For significant visual work follow [Visual rounds](docs/playbook.md#visual-rounds). Limit a controlled round to two parameter groups. Record measurements and review matched views or replays before handoff. Publish only after acceptance and authorization.
- For water and ripples use visible behavior, focused gameplay checks and round metrics. Skip CPU/GPU parity tests and byte-identical capture comparisons.

## Running Slime on Windows

Keep checks in the background and hide console windows. Ask before opening a visible window unless explicitly requested. Use approved desktop execution for Godot in Codex. Sandboxed Mono can report missing assemblies.
Use the console executable with `--headless --path <repo>` for logic tests. For GPU checks use [capture.py or round.py](docs/playbook.md#visual-rounds).

F5 or `./run-slime.ps1` starts `play_test` directly on the PCG island. F6 on `pcg_test` reviews generation. Keep both entries single-purpose and free of mode-selection arguments.

| Goal | Command |
|---|---|
| Focused gameplay check | `./verify.ps1 bounce movement` |
| Gameplay integration or full verification | `./verify.ps1` |
| Docs, scenes and Python tests only | `./verify.ps1 -Quick` |
| Regenerate both scenes | `python tools/generate_entries.py` |
| Visual comparison | `python tools/round.py <label> <baseline> [shots…]` |

For live Godot inspection, use Godot MCP when connected. If needed, run `./tools/start-slime-mcp.ps1` before opening the chat. Blender MCP operates on the open file with the add-on server running.

## Hard rules

- Keep exactly two generated scenes, `scenes/pcg_test.tscn` and `scenes/play_test.tscn`. Change `data/entries.json`, presets and generators. Never edit scene nodes by hand or add subscenes.
- Never hand-place objects to fix a shot. Keep palette hue groups fixed. Vary lightness and saturation.
- Preserve behavioral thresholds and resolution. Failed assertions must make the command fail. Follow local conventions and the [GDScript style guide](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_styleguide.html).

## Where to look

- [Entries and presets](docs/modules/scenes.md) · [Slime physics](docs/modules/slime.md) · [Forms](docs/modules/forms.md) · [Inventory](docs/modules/inventory.md)
- [Island](docs/modules/islet-environment.md) · [Island AI](docs/modules/island-ai.md) · [Water](docs/modules/water.md) · [Props](docs/modules/procedural-props.md) · [Materials](docs/modules/materials.md) · [Render rig](docs/modules/render-rig.md)
- [Design](docs/design/README.md) · [Roadmap](docs/design/roadmap.md) · [Visual contract](docs/contract.md) · [Reviews](docs/diorama-reviews/index.md)
- Adopted behavior lives in `openspec/specs/`, active plans in `openspec/changes/`, and major decisions in `docs/decisions/`.
