"""Narrow performance regressions from ordered, compatible runs without checking out revisions."""
import argparse
import json
import math
from pathlib import Path
import re
from statistics import median
import subprocess

if __package__:
    from . import performance as perf
else:
    import performance as perf


def _readings(row, metric):
    try:
        values = [s[metric] for s in row["samples"]]
    except (TypeError, KeyError) as exc:
        raise ValueError("missing samples or metric") from exc
    if len(values) < 3 or any(type(x) not in (int, float) or not math.isfinite(x) or x <= 0 for x in values):
        raise ValueError("invalid samples")
    return values


def locate(rows, metric, replay=None, threshold=.05):
    """First result is the reference. Keep gaps and reversals explicit."""
    if len(rows) < 2 or not metric or not 0 < threshold < 1:
        raise ValueError("A reference, later samples and a positive threshold are required")
    reference = rows[0]
    env, case = reference.get("env"), reference.get("case")
    if not case or not env or any(reference.get(k) for k in ("dirty", "error", "concurrent")):
        raise ValueError("A clean reference with hardware metadata is required")
    base = _readings(reference, metric)
    limit = median(base) * (1 + threshold)
    if max(base) >= limit:
        raise ValueError("Noisy reference. Repeat the reference measurements.")
    trace = []

    def classify(row):
        if row.get("error"):
            return "failed"
        if row.get("concurrent"):
            return "concurrent"
        if row.get("dirty") or not re.fullmatch("[a-f0-9]{40}", str(row.get("commit", ""))):
            return "unversioned"
        if row.get("env") != env or row.get("case") != case:
            return "incompatible"
        try:
            readings = _readings(row, metric)
        except (KeyError, TypeError, ValueError):
            return "missing"
        if min(readings) >= limit:
            return "bad"
        if max(readings) < limit:
            return "good"
        return "noise"

    if classify(reference) != "good":
        raise ValueError("Invalid reference revision")
    good = bad = None
    reversal = False
    for i, row in enumerate(rows):
        state = classify(row)
        trace.append(dict(commit=row.get("commit"), run=row.get("id"), state=state))
        if state == "good":
            if bad is None:
                good = i
            else:
                reversal = True
        elif state == "bad" and bad is None:
            bad = i
    confirmed = False
    parents = None
    if bad is not None and replay:
        ok = []
        for i in (good, bad):
            try:
                fresh = replay(rows[i])
                repeat = classify(fresh) if fresh.get("commit") == rows[i]["commit"] else "incompatible"
                trace[i]["repeat_samples"] = fresh.get("samples")
                if i == bad:
                    parents = fresh.get("parents")
            except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as exc:
                repeat = "failed"
                trace[i]["error"] = str(exc)
            trace[i]["repeat"] = repeat
            ok.append(repeat == trace[i]["state"])
        confirmed = all(ok)
    gap = bad is not None and (bad - good > 1 or rows[bad]["commit"] == rows[good]["commit"])
    # Adjacent *reports* can span many commits. Only identify one change
    # when the candidate itself confirms its single direct parent.
    if bad is not None and parents is not None:
        gap |= parents != [rows[good]["commit"]]
    isolated = confirmed and not gap and not reversal and parents is not None
    return dict(metric=metric, limit=limit, case=case, env=env, trace=trace, reversal=reversal,
                direct_change=rows[bad]["commit"] if isolated else None,
                last_good=rows[good]["commit"], first_bad=rows[bad]["commit"] if bad is not None else None,
                uncertain=not confirmed or gap or reversal, confirmed_bounds=confirmed)


def replay_prepared(row, builds):
    """Only run explicitly supplied, already imported clean copies under the scratch directory."""
    revision, case = row["commit"], row["case"]
    if case not in ("game", "world", "shore", "valley", "ai") or not re.fullmatch("[a-f0-9]{40}", revision):
        raise ValueError("Unsupported revision or test")
    project = (builds / revision).resolve(strict=True)
    scratch = (perf.ROOT / "temp").resolve()
    if project.parent != builds.resolve() or scratch not in project.parents:
        raise ValueError("A prepared isolated copy under temp is required")

    def git(*args):
        return subprocess.check_output(["git", "-C", str(project), *args], encoding="utf8").strip()

    script = perf.SCRIPTS.get(case, "performance_visit")
    entry = f"tools/{script}.gd"

    def validate_copy():
        if Path(git("rev-parse", "--show-toplevel")).resolve() != project or git("rev-parse", "HEAD") != revision:
            raise ValueError("Mismatched project or revision")
        for name in ("project.godot", entry):
            target = (project / name).resolve(strict=True)
            if project not in target.parents or not target.is_file():
                raise ValueError("Invalid benchmark path")
        git("ls-files", "--error-unmatch", "--", "project.godot", entry)
        if git("status", "--porcelain", "--", *perf.GAME_PATHS, "addons", "tools", "engine"):
            raise ValueError("Dirty project")

    validate_copy()
    parents = git("show", "-s", "--format=%P", "HEAD").split()
    args = [perf.godot_process.game_executable(), "--path", str(project)]
    if case == "ai":
        args.extend(["--fixed-fps", "60"])
    args.extend(["--script", "res://" + entry, "--"])
    if case != "ai":
        args.append("--" + case)
    samples = []
    for _ in range(3):
        result = perf.godot_process.run(args, project, 600, hidden_desktop=True)
        log = result.stdout.decode("utf8", "replace")
        if result.returncode or "ERROR:" in log or "Assertion failed" in log:
            raise RuntimeError(log[-500:])
        try:
            env, values = perf.parse(case, log, "")
        except (KeyError, StopIteration, IndexError) as exc:
            raise ValueError("Invalid replay") from exc
        if env != row["env"]:
            raise ValueError("Changed replay environment")
        validate_copy()
        samples.append(values)
    return dict(commit=revision, parents=parents, case=case, env=env, samples=samples)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("metric", help="Positive cost metric, e.g. GPU 均值")
    parser.add_argument("reports", type=Path, nargs="+", help="Ordered .result.json files, reference first")
    parser.add_argument("--replay-dir", type=Path, help="Trusted, pre-imported candidate projects keyed by commit")
    parser.add_argument("--threshold", type=float, default=.05)
    args = parser.parse_args()
    rows = [json.loads(path.read_text("utf8")) for path in args.reports]
    replay = None
    if args.replay_dir:
        def replay(row):
            return replay_prepared(row, args.replay_dir)
    data = locate(rows, args.metric, replay, args.threshold)
    print(json.dumps(data, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
