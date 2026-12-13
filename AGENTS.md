# SlimeGame

Godot 4.7.2 · Forward+ · Jolt Physics

## 协作方式

- 一次专注一件事，只有用户明确要求时才并行推进多个任务。
- 围绕当前体验慢慢打磨，不主动扩展新功能或系统。
- 想法可以只聊聊，不必把每个想法都变成开发计划。
- 多和用户讨论背后的原理、设计取舍和实际玩起来的感受。
- 给用户留出自己思考、尝试和发现的空间。
- 调手感时，每次只改一点。完成验证后，等用户亲自玩过、说说感受，再一起决定下一步。

## Everyday workflow

1. Search the relevant code and module guide. Respect existing work. Skip `docs/archive/`.
2. Make the smallest useful change. For a feature, briefly state the goal and how to verify it.
3. Run the check that would catch a regression. Inspect visible changes in play or matched views.
4. Report results and remaining risks. Update only the contracts or instructions that changed.

Proceed with reversible work. Ask when a consequential choice needs the user's judgment.
Use OpenSpec for complex, long-running changes when it helps coordination. Define interfaces and file ownership when splitting work. Keep implementation, verification and acceptance distinct. Validate changed specs with `openspec validate <name> --strict` and archive after acceptance.

## Running Slime on Windows

Use approved desktop execution for Godot in Codex. Sandboxed Mono can report missing assemblies.
F5 or `./run-slime.ps1` opens `play_test` directly in gameplay on the PCG island. Use F6 on `pcg_test` for generation review. Keep both entries single-purpose and free of mode-selection arguments.
Godot defaults to the 4.7.2 Mono installation under D:\Godot or E:\Godot. Set `GODOT` to override the executable. Use the console executable for headless checks with `--path` set to this repository.

| Goal | Command |
|---|---|
| Focused gameplay check | `./verify.ps1 bounce movement` |
| Gameplay integration or full verification | `./verify.ps1` |
| Docs, scenes and Python tests only | `./verify.ps1 -Quick` |
| Regenerate both scenes | `python tools/generate_entries.py` |
| Visual comparison | `python tools/round.py <label> <baseline> [shots…]` |

For MCP, run `./tools/start-slime-mcp.ps1` before opening the chat. Use Godot MCP to inspect the project. Blender MCP operates on the open file with the add-on server running.

## Hard rules

- Keep exactly two generated scenes, `scenes/pcg_test.tscn` and `scenes/play_test.tscn`. Change `data/entries.json`, presets and generators. Never edit scene nodes by hand or add subscenes.
- Never hand-place objects to fix a shot. Keep palette hue groups fixed. Vary lightness and saturation.
- Preserve behavioral thresholds and resolution. Failed assertions must make the command fail. Follow local conventions and the [GDScript style guide](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_styleguide.html).
- For significant visual work follow [Visual rounds](docs/playbook.md#visual-rounds). Limit a controlled round to two parameter groups. Record measurements and review matched views or replays before handoff. Publish after acceptance.
- For water and ripples use visible behavior, focused gameplay checks and round metrics. Skip CPU/GPU parity tests and byte-identical capture comparisons.

## Where to look

- [Entries and presets](docs/modules/scenes.md) · [Slime physics](docs/modules/slime.md) · [Forms](docs/modules/forms.md) · [Inventory](docs/modules/inventory.md)
- [Island](docs/modules/islet-environment.md) · [Water](docs/modules/water.md) · [Props](docs/modules/procedural-props.md) · [Materials](docs/modules/materials.md) · [Render rig](docs/modules/render-rig.md)
- [Design](docs/design/README.md) · [Roadmap](docs/design/roadmap.md) · [Visual contract](docs/contract.md) · [Reviews](docs/diorama-reviews/index.md)
- Adopted behavior lives in `openspec/specs/`, active plans in `openspec/changes/`, and major decisions in `docs/decisions/`.
