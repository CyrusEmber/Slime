## Context

Three verification paths exist and each is already the right shape for its
job:

| Path | Entry | Runner |
|---|---|---|
| Headless logic | `verify.ps1` | `tests/run.py`, `--headless` |
| GPU / rendering | `tools/capture.py --script res://tools/check_*.gd` | `godot_process.run(hidden_desktop=True)` |
| Visual evidence | `tools/round.py` | `tools/capture.py` + comparison + metrics |

The GPU checks need a real rendering device. `tools/review_vegetation.gd`
exits non-zero when `RenderingServer.get_rendering_device()` is null, so these
scripts cannot join the headless runner even though they end in `quit(code)`
and print `PASS_` lines.

## Goals

One owner per visual target. One documented assertion contract. No orphan
scripts under `tests/`.

## Decisions

`data/metric_targets.json` stays the only target file, because
`docs/contract.md` and `openspec/specs/verification-tools/spec.md` already
name it. Delete `tests/check_metrics.py` rather than repoint it: it has no
caller, and a second metric reader invites the drift this change removes.

Delete `tests/shoot_scene.gd`. `tools/round.py` captures through
`res://tools/shoot.gd`, so the tests copy is not a fallback.

Document the assertion contract instead of changing cases. The exit code is
the primary channel: `_case_done(code)` and `quit(code)` both work, and
`run_batch()` attributes a case's `SLIME_CASE <name> <code>` result to that
case. `assess()` additionally fails a run on any `PASS_<name>=false`,
`SCRIPT ERROR:`, `SHADER ERROR:` or RendererDummy RID / Multimesh error, which
is what catches a zero exit code with a failed assertion. Sixty-two cases
rely on the exit code alone; rewriting them would touch shared-world route
cases whose handoffs are guarded by existing tests, for no coverage gain.

Record that `PASS_` names must not contain spaces, because the scanner matches
`\w+`.

Record the headless / GPU boundary so a GPU check is not mistaken for an
unregistered headless case.

## Risks

Deleting a file that something outside the repository invokes. Checked: no
reference to either file in `tools/`, `scripts/`, `docs/`, `.github/`,
`verify.ps1` or `tests/run.py` outside the files themselves. Re-run the search
before deleting.

A contributor reads the new documentation as requiring a `PASS_` line and adds
one to a route case. State explicitly that both channels pass and that
existing cases stay unchanged.

## Rollback

Restore the two files from Git history. No other file changes.
