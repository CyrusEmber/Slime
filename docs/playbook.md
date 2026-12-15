# Working on Slime

[Named checks](../AGENTS.md#running-slime-on-windows) run selected gameplay tests. `-Quick` checks module ownership, generated entries and Python tooling. The full suite adds headless gameplay and all folding modes.

## Local setup

For Python tooling install NumPy and Pillow. Set `SLIME_PYTHON` to a Python 3.11+ executable if needed.
On Windows install pywin32 for Godot tests and captures. Desktop runs leave automatic log files off.
The PowerShell launchers look for Godot 4.7.2 Mono under `D:\Godot` or `E:\Godot`. Set `GODOT` to override the executable.
Windows checks keep up to 4 MiB of combined output in memory per process tree. Exceeding this limit or the timeout (180 s per test, 900 s per capture) fails the check and stops its processes.

## Maintaining project docs

Routine fixes need only the affected guide or contract. Keep [design intent](design/README.md), [playable scope](design/roadmap.md) and [lasting technical decisions](decisions/) separate. Link to existing evidence.

[Module guides](modules/) own current interfaces, settings, checks and pitfalls. List scripts in `owner_files` and use `data/file.json#nested.key` for checked settings.

For coordinated changes, keep plans in `openspec/changes/`. Use `-Spec <name>` with verification for strict validation via the installed CLI or cached OpenSpec 2.4.0. Checked tasks alone do not establish acceptance. Archive accepted changes with `openspec archive <name>`, verify the [resulting specs](../openspec/specs/) and update live links.

## Visual rounds

For direct Python captures on Windows, set `$env:GODOT = & ./tools/godot-path.ps1 -Console` in PowerShell unless `GODOT` is set or Godot is on PATH. Use `tools/capture.py` with the relevant render script to run Godot on a separate desktop without switching focus.

For significant changes, use the [visual contract](contract.md) to judge the result.

1. Define what should be visible. On the chosen base revision capture the relevant views before editing, e.g. `python tools/capture.py --script res://tools/shoot.gd -- base_9e0c97c hero reef`.
2. Use fresh labels. Run `python tools/round.py candidate_01 base_9e0c97c hero reef`. Compare the reference, baseline and candidate at the same camera settings and playback speed. Fix clear misses and repeat against the same baseline.
3. If a decision relies on extra files, put them in the candidate folder and run `python tools/round.py candidate_01 --attach jump.gif face.png gel_metrics.json` with the actual filenames. This locks their hashes for promotion.
4. Record results and any tradeoffs. Use `./verify.ps1` before handoff. A measured miss stays pending for a decision. After acceptance use `python tools/round.py candidate_01 --promote`.

### Splash motion

Run the first command on the chosen baseline build before editing and the second on the candidate with the same Godot and data setup. On Windows in Codex, run Godot through approved desktop execution as described in [AGENTS.md](../AGENTS.md#running-slime-on-windows).

```sh
python tools/capture.py --fixed-fps 60 --script res://tools/probe_wake.gd -- splash_base impact-replay
python tools/capture.py --fixed-fps 60 --script res://tools/probe_wake.gd -- splash_try_01 impact-replay
python tools/review_splash.py splash_base splash_try_01 splash_review_01
```

The review command uses `ref/water splash.png`. It checks the camera, impact position and velocity, and capture times before writing the three-column vertical and oblique comparisons and their paired slow replays to `screenshots/islet/<review_label>/`. The GIFs play the first 600 ms at one-third speed. Inspect the PNGs for color and fill in `self_review.md` against the current spec. `review.json` records the capture labels and reference identity. Repeat the same two candidate commands with fresh labels after a fix.

Two older captures from `impact` mode can also be compared together. Their GIFs step through saved poses. Use `impact-replay` on both builds when the motion between those poses matters.
