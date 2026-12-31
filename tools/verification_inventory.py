"""Discover checks and measure independent groups in runner order."""
from collections import defaultdict
from pathlib import Path
import json
import re
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[1]
TOOL = re.compile(r"^(check|perf|round|capture|measure|benchmark|verify|doc_drift|generate_entries).*[.](py|ps1)$")


def discover(root=ROOT):
    for folder in ("tests", "tools", "engine"):
        for path in sorted((root / folder).iterdir()):
            if path.is_file() and (path.suffix in (".py", ".gd") if folder == "tests" else TOOL.match(path.name)):
                yield path.relative_to(root).as_posix()


def inventory(mapping, root=ROOT):
    paths = list(discover(root))
    # Discovery and structural audit still work in an exported tree without an index.
    try:
        tracked = set(subprocess.check_output(
            ["git", "-c", "safe.directory=" + root.as_posix(), "ls-files", "--", "tests", "tools", "engine"],
            stderr=subprocess.PIPE, cwd=root).decode().splitlines())
    except (FileNotFoundError, subprocess.CalledProcessError):
        tracked = None
    assignments = defaultdict(list)
    for area, spec in mapping["areas"].items():
        for stem in spec["checks"] + spec.get("local_checks", []):
            assignments[stem].append(area)
    actions = defaultdict(list)
    for name, item in mapping["journeys"].items():
        actions[item["driver"]].append(name)
    sources = {path: (root / path).read_text(encoding="utf-8-sig") for path in paths}
    rows = []
    for path in paths:
        file = root / path
        name = file.stem
        case = path.startswith("tests/test_")
        text = sources[path]
        kind = "helper/probe" if path.startswith("tests/") else "tool"
        command = None
        if case:
            if file.suffix == ".gd":
                kind = "headless"
                command = "./verify.ps1 " + name.removeprefix("test_")
            else:
                kind = "python"
                command = "python -B -m unittest discover -s tests -p " + file.name
        callers = [] if case else [p for p, source in sources.items() if p != path and file.name in source]
        rows.append(dict(path=path, kind=kind, tracked=None if tracked is None else path in tracked, command=command,
                         callers=callers, guides=[mapping["areas"][a]["guide"] for a in assignments[name]],
                         responsibility=name.removeprefix("test_").replace("_", " "),
                         areas=assignments.get(name, []), journeys=actions.get(name, []),
                         review="mapped" if name in actions else "driver only" if case and assignments[name] else "review",
                         static_labels=sorted(set(re.findall(
                             r'(?:_check\("|PASS_)(\w+)(?:["=])', text))) if case else []))
    return rows


def audit(mapping, rows):
    errors = []
    cases = {Path(r["path"]).stem for r in rows if r["command"]}
    assigned = {name for area in mapping["areas"].values() for name in area["checks"]}
    local = {name for area in mapping["areas"].values() for name in area.get("local_checks", [])}
    assigned.update(local & cases)
    for name in sorted(cases - assigned):
        errors.append(f"Classify new check {name}")
    for name in sorted(assigned - cases):
        errors.append(f"Restore or update missing check {name}")
    routes = mapping["journeys"]
    for area, spec in mapping["areas"].items():
        if not (ROOT / spec["guide"]).is_file():
            errors.append(f"Update missing guide for {area}")
    for name, item in routes.items():
        if "tests/" + item["driver"] + ".gd" not in {r["path"] for r in rows}:
            errors.append(f"{name} has no Godot driver")
        if not item["required_observations"]:
            errors.append(f"{name} has no proof")
        for other in item.get("related", []):
            if other not in routes:
                errors.append(f"{name} references missing route {other}")
    return errors


def summarize(folder):
    """Reconcile independent full-order batches and verbose Python discovery."""
    cases = {}
    groups = []
    for line in (folder / "groups.jsonl").read_text().splitlines():
        index, names, code, elapsed = json.loads(line)
        path = folder / f"group{index}.log"
        log = path.read_text(errors="replace")
        launches = re.search(r"Godot: (\d+) launches", log)
        groups.append(dict(names=names, code=code, seconds=elapsed,
                           launches=int(launches[1]) if launches else None))
        for name in names:
            verdicts = re.findall(rf"^(PASS|FAIL) {re.escape(name)}(?:/\w+)?(?: |$)", log, re.M)
            expected = 4 if name == "test_playground_folding" else 1
            status = "failed" if "FAIL" in verdicts else "passed" if len(verdicts) == expected else "blocked"
            cases[name] = dict(status=status, log=path.name, group=index)
    py = (folder / "python.log").read_text(errors="replace")
    for name, status in re.findall(r"^\s*test_\w+ \((test_\w+)\..*?\) \.\.\. (ok|FAIL|ERROR|skipped)", py, re.M):
        counts = cases.setdefault(name, dict(log="python.log", counts={}))["counts"]
        counts[status] = counts.get(status, 0) + 1
    for case in cases.values():
        if "counts" in case:
            counts = case["counts"]
            case["status"] = ("failed" if {"FAIL", "ERROR"} & counts.keys()
                              else "partial" if "skipped" in counts else "passed")
    # With -v some cases print diagnostics before the verdict on a later line.
    for name in re.findall(r"^(?:ERROR|FAIL): .*?\((test_\w+)\.", py, re.M):
        cases.setdefault(name, dict(log="python.log"))["status"] = "failed"
    return dict(groups=groups, cases=cases)


def report(mapping, folder):
    result = summarize(folder)
    rows = inventory(mapping)
    problems = audit(mapping, rows)
    for row in rows:
        if not row["command"]:
            continue
        name = Path(row["path"]).stem
        case = result["cases"].get(name, {"status": "blocked"})
        row.update(case)
        status = row["status"]
        row["decision"] = {
            "failed": "Reproduce the first failure independently before changing expectations",
            "blocked": "Resolve missing result and replay this driver",
            "partial": "Retain exercised checks and review skipped prerequisites",
            "passed": "Retain existing coverage pending evidence of redundancy",
        }[status]
        if status in ("failed", "blocked"):
            problems.append(f"{name} {status}")
    gates = (folder / "times.txt").read_text().splitlines()
    runs = {key: dict(exit=int(code), seconds=float(seconds)) for key, code, seconds in
            (line.split() for line in gates)}
    for key in ("Quick", "Full", "movement", "build_menu", "language"):
        if runs.get(key, {}).get("exit") != 0:
            problems.append(f"{key} failed or missing")
    if any(g["code"] or g["launches"] is None for g in result["groups"]):
        problems.append("Independent group failure or missing launch count")
    if not re.search(r"^OK(?: |$)", (folder / "python.log").read_text(errors="replace"), re.M):
        problems.append("Python suite failed or incomplete")
    return dict(ok=not problems, folder=str(folder), problems=problems, runs=runs,
                groups=result["groups"], entries=rows)


def measure(folder):
    sys.path.insert(0, str(ROOT / "tests"))
    import run

    names = sorted(p.stem for p in run.TESTS.glob("test_*.gd"))
    failed = False
    with (folder / "groups.jsonl").open("x") as records:
        for i, group in enumerate(run.groups(names, True)):
            start = time.monotonic()
            with (folder / f"group{i}.log").open("xb") as out:
                result = subprocess.run([sys.executable, "-B", "-u", "tests/run.py", *group],
                                        cwd=ROOT, stdout=out, stderr=subprocess.STDOUT)
            failed |= bool(result.returncode)
            print(json.dumps([i, group, result.returncode, round(time.monotonic() - start, 3)]),
                  file=records, flush=True)
    return int(failed)


if __name__ == "__main__":
    sys.exit(measure(Path(sys.argv[1])))
