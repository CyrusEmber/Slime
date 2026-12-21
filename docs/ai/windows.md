## Running Slime on Windows

Install the local commit guard once per clone with `python -B tools/install_resource_guard.py`. Repeat after changing the checker or Python installation. The hook checks the Git index, including forced additions and partial commits, and leaves LFS hooks intact. Use `./tools/verify-index.ps1` before committing shared changes for a clean staged checkout with Quick tests. It uses the local engine toolchain and Blender. GitHub runs the resource check on pushes and pull requests. Required status checks are configured separately on the server.

Keep checks in the background and hide console windows. Ask before opening a visible window unless explicitly requested. Use approved desktop execution for Godot in Codex. Sandboxed Mono can report missing assemblies.
Use the console executable with `--headless --path <repo>` for logic tests. For GPU checks use [capture.py or round.py](../playbook.md#visual-rounds).

Double-click `run-slime.bat` to open this project in the custom editor. F5 and F6 on either scene start at the kingdom gate with the village on the same island. F7 opens region editing. Keep both entries single-purpose and free of mode-selection arguments.

| Goal | Command |
|---|---|
| Focused gameplay check | `./verify.ps1 bounce movement` |
| Gameplay integration or full verification | `./verify.ps1` |
| Docs, scenes and Python tests only | `./verify.ps1 -Quick` |
| Regenerate both scenes | `python tools/generate_entries.py` |
| Visual comparison | `python tools/round.py <label> <baseline> [shots…]` |

For live Godot inspection, use Godot MCP when connected. If needed, run `./tools/start-slime-mcp.ps1` before opening the chat.
