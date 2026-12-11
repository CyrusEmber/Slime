# AGENTS.md — SlimeGame

Godot 4.7.2 / Forward+ / Jolt Physics.

## Running Slime on Windows

Use `./run-slime.ps1` to launch the project with its default Godot executable at
`D:\Godot\Godot_v4.7.2-stable_mono_win64.exe`. Pass `-Playground` to open the
island playground directly. Pass `-CrawlPlayground` to open the obstacle course
or `-AlpineLake` to open the lakeshore demo. Both have a physics panel on Tab.

For headless checks, use the matching
`D:\Godot\Godot_v4.7.2-stable_mono_win64_console.exe` with `--path` pointing to
this repository. Run both launch modes through approved desktop execution in
Codex. The sandboxed Godot process reports missing .NET assemblies even though
the installed files are available during a desktop launch.

## Project MCP servers

Slime registers Godot and Blender in `.codex/config.toml` for trusted Codex
workspaces. On Windows, run `./tools/start-slime-mcp.ps1` before opening a Slime
chat. The launcher uses Git, Node.js 20+, and npm and starts the local Godot MCP
server with the Godot 4.7.2 Mono console executable. The first run builds the
pinned server under `.godot/slime-mcp/`. Use Godot MCP for running and inspecting
the project. Make scene changes through the JSON and generators.

Blender uses `uvx` with Python 3.12 and the MCP for Blender add-on. Open a Slime
`.blend` file in Blender and ensure its MCP server is running on localhost
before calling Blender tools. The server acts on the file currently open.

## Commands

| Goal | Command |
|---|---|
| Run all tests | `python tests/run.py` |
| Run named tests | `python tests/run.py bounce movement` |
| Full round | `python tools/round.py <label> <baseline> [shots…]` |
| Review splash motion | `python tools/review_splash.py <baseline> <candidate> <review_label>` |
| Publish the reviewed capture | `python tools/round.py <label> --promote` |
| Test the round tool | `python tests/test_round.py` |
| Check doc drift | `python tools/doc_drift.py` |
| List open changes | `openspec list` |
| Validate a change | `openspec validate <change> --strict` |
| Archive a settled change | `openspec archive <change>` |
| Capture shots only | `godot --path . --script res://tools/shoot.gd -- <label> [shots…]` |
| Shot presets | `hero beach islet_overview along_shore reef seabed_detail grass_detail palm_detail wall_detail cloud_bank` |

If Godot is off `PATH`, set `GODOT` to the console executable, for example `E:\Godot\Godot_v4.7.2-stable_mono_win64_console.exe`.

## Document map

| I want to know | Read |
|---|---|
| How to run / how to verify | This file |
| Terrain, water, grass, props rules | `docs/modules/islet-environment.md` |
| Prop variants, instance data and batching | `docs/modules/procedural-props.md` |
| Material recipes and surface wetness | `docs/modules/materials.md` |
| Lighting, sky, post-process, camera presets | `docs/modules/render-rig.md` |
| Slime physics, impulse, jump, poke | `docs/modules/slime.md` |
| Style contract and metric targets | `docs/contract.md` |
| Game design overview and index | `docs/design/README.md` |
| Stage roadmap and per-stage premises | `docs/design/roadmap.md` |
| Slime form comparison, movement, 3C, physics, volume | `docs/design/slime/` |
| Void inventory, environment gates, phase 1 content | `docs/design/inventory/`, `docs/design/world/`, `docs/design/phase1/` |
| Why a design round was kept or reverted | `docs/design/iterations/` |
| Undecided or unproven ideas | `docs/ideas/` |
| Why a direction was chosen or rejected | `docs/decisions/` |
| Planned mechanism or gameplay work | `openspec/changes/<topic>/` |
| Adopted behavioural specs | `openspec/specs/` |
| How to capture and review a visual round | [Visual rounds](docs/playbook.md#visual-rounds) |
| What changed in past rounds | `docs/diorama-reviews/index.md` |

## Choosing an approach

Proceed directly when the change is reversible and stays within one round.
Ask once — question, default and cost in the same message — when it is not.
Open an OpenSpec change when an observable requirement changes. Archive it
when the behaviour and evidence are accepted.
Make each OpenSpec change parallel-ready. Define shared interfaces before
splitting independent tasks, then list each task's file ownership,
dependencies, focused verification, and place in the integration order.

## Done definition

For a known fix, run the check that could catch the regression. Use the full headless suite for gameplay integration. For documentation changes, verify declared references and validate any changed OpenSpec item.

A visual round needs a passing full suite, `DOC_DRIFT none`, before/after captures and measured values. Define observable visual targets from the reference before editing. Review matched shots and replay, fix visible misses within scope, and recapture before handoff. Follow [Visual rounds](docs/playbook.md#visual-rounds) for the self-review. Promote the evidence and archive the spec once accepted.

For water and ripple work, do not add or require CPU/GPU parity tests or byte-identical capture comparisons. Review the visible behaviour in play or in the relevant before/after views. Keep focused gameplay checks and visual-round metrics.

Use the surrounding conventions and the [Godot GDScript style guide](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_styleguide.html) for new or modified scripts. A failed behavioural assertion must make the test command exit nonzero.

## Hard rules

1. Never edit nodes directly in `.tscn` files. Scenes come only from generator scripts reading JSON.
2. Never hand-place objects to fix a frame.
3. Never change more than 2 parameter groups per round.
4. Record the metrics before reporting a visual round complete.
5. Never pass a metric by lowering resolution or editing thresholds inside check scripts.
6. Never change the number of palette hue groups. Variation via lightness and saturation only.
7. Do not read `docs/archive/`.

## Reading contract

1. Run `python tools/doc_drift.py` first. Fix drift before anything else.
2. `grep` before reading a full file.
3. Read the module doc before touching that module's files.
4. Read by line range. Never read more than 80 lines at once unless a file is known to be small.
