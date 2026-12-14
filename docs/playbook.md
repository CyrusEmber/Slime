# Working on Slime

[AGENTS.md](../AGENTS.md) is the short workflow. Keep each rule in one place.
Use a focused regression test for a fix. Use `./verify.ps1` for integration.
It checks module ownership, generated entries, Python tooling and headless gameplay including all folding modes.
Use `./verify.ps1 -Quick` for just the checks that do not launch Godot.
For Python tooling install NumPy and Pillow. Set `SLIME_PYTHON` to a Python 3.11+ executable if needed.
OpenSpec is optional. Use `./verify.ps1 -Quick -Spec pcg-terrain` to validate a changed plan. This uses the installed CLI or a cached OpenSpec 2.4.0 through offline npm.

Put current interfaces, tunable keys, verification and known pitfalls in the relevant module guide.
List owned scripts in its `owner_files` header and use `data/file.json#nested.key` for checked settings.
Record a design decision only if it will help a future contributor choose between significant alternatives.

## Visual rounds

On Windows, install pywin32 for GPU captures and set ` = & ./tools/godot-path.ps1 -Console`. Use `python tools/capture.py --script res://tools/shoot.gd -- label hero` or the same wrapper with other render scripts. It runs Godot on a separate desktop without switching focus.

For a small adjustment inspect the affected view. For a significant change use the [visual contract](contract.md) and the following loop.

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
