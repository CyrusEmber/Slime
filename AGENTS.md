# AGENTS.md — SlimeGame

Godot 4.7.2 / Forward+ / Jolt Physics.

## Commands

| Goal | Command |
|---|---|
| Run all tests | `python tests/run.py` |
| Run named tests | `python tests/run.py bounce movement` |
| Full round | `python tools/round.py <label> <baseline> [shots…]` |
| Promote to review | `python tools/round.py <label> <baseline> [shots…] --promote` |
| Check doc drift | `python tools/doc_drift.py` |
| List open changes | `openspec list` |
| Validate a change | `openspec validate <change> --strict` |
| Archive a settled change | `openspec archive <change>` |
| Capture shots only | `godot --path . --script res://tools/shoot.gd -- <label> [shots…]` |
| Shot presets | `hero beach islet_overview along_shore reef seabed_detail grass_detail palm_detail wall_detail cloud_bank` |

Set `GODOT` to the executable path if `godot` is not on `PATH`:

```
set GODOT=E:\Godot\Godot_v4.7.2-stable_mono_win64_console.exe
```

Legacy meadow pipeline (not for islet work): `tests/check_metrics.py`, `tests/shoot_scene.gd`, `data/scene_gen.json`.

## Document map

| I want to know | Read |
|---|---|
| How to run / how to verify | This file |
| Terrain, water, grass, props rules | `docs/modules/islet-env.md` |
| Lighting, sky, post-process, camera presets | `docs/modules/render-rig.md` |
| Slime physics, impulse, jump, poke | `docs/modules/slime.md` |
| Style contract and metric targets | `docs/contract.md` |
| Why a direction was chosen or rejected | `docs/decisions/` |
| Planned mechanism or gameplay work | `openspec/changes/<topic>/` |
| Adopted behavioural specs | `openspec/specs/` |
| What changed in past rounds | `docs/diorama-reviews/index.md` |
| Historical plans | **DO NOT READ** `docs/archive/` |

## Three lanes

**Parameters** (number values in `data/*.json`): edit JSON → `tests/run.py` → `tools/round.py`. No OpenSpec change needed.

**Mechanism or gameplay** (new behaviour, shader, interaction): create `scenes/probes/<topic>.tscn` on a worktree branch `probe/<topic>-<variant>`. Budget: ≤300 lines, ≤1 new folder. Deliver a probe card (format below). Probe code never merges. Tag then delete: `probe-archive/<topic>-<variant>`.

**Settling a converged parameter cluster**: write one OpenSpec change in `openspec/changes/<topic>/`, then `openspec archive`.

Open a change only when the delta has a non-empty ADDED / MODIFIED / REMOVED requirement. Empty delta means the work belongs in a round.

## Probe card format

```
topic: <topic>
variant: <letter>
changed: <files and line counts>
evidence: <metric=val> | <test> PASS | <screenshot label>
cost: <what gets slower or more complex>
risk: <failure mode>
reopen: —
```

Deliver 2–3 cards per exploration. Wait for a direction before writing anything to main.

## Done definition

A round is complete when all four hold:

1. `python tests/run.py` prints `SUMMARY n/n`
2. Round metric line is pasted (`KEY=VAL KEY=VAL …`)
3. `python tools/doc_drift.py` prints `DOC_DRIFT none`
4. Report contains no adjectives — numbers only

## Hard rules

1. Never edit nodes directly in `.tscn` files. Scenes come only from generator scripts reading JSON.
2. Never hand-place objects to fix a frame.
3. Never change more than 2 parameter groups per round.
4. Never report done before metrics are printed.
5. Never pass a metric by lowering resolution or editing thresholds inside check scripts.
6. Never change the number of palette hue groups. Variation via lightness and saturation only.
7. Do not read `docs/archive/`.

## Reading contract

1. Run `python tools/doc_drift.py` first. Fix drift before anything else.
2. `grep` before reading a full file.
3. Read the module doc before touching that module's files.
4. Read by line range. Never read more than 80 lines at once unless a file is known to be small.
5. Do not read `docs/plan-diorama.md` — it moved to `docs/archive/`. Contract lives in `docs/contract.md`; per-module rules in `docs/modules/`.
