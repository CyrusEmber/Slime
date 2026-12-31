"""Discover, plan and verify Slime journeys from the project root."""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time
import uuid
from datetime import datetime, timezone

import verification_inventory as index

ROOT = index.ROOT
sys.path.insert(0, str(ROOT / "tests"))
import run as test_runner

MAP_PATH = ROOT / ".agents/skills/verify-slime/feature_map.json"
EVIDENCE_ROOT = ROOT / "output/verification"


def load_map():
    return json.loads(MAP_PATH.read_text(encoding="utf-8"))


def emit(payload, as_json):
    print(json.dumps(payload, indent=None if as_json else 2, ensure_ascii=True))
    return 0 if payload.get("ok", True) else 1


def readiness(items):
    checks = []

    def check(name, ok, detail, action):
        checks.append(dict(name=name, ok=bool(ok), detail=str(detail), action="" if ok else action))

    check("python", sys.version_info >= (3, 11), sys.version, "Use Python 3.11+")
    for path, marker in [("project.godot", ""), (".godot/extension_list.cfg", "limboai.gdextension"),
                         (".godot/global_script_class_cache.cfg", "physics_layers.gd")]:
        file = ROOT / path
        check(path, file.is_file() and (not marker or marker in file.read_text(encoding="utf8")),
              file, "Check the project root and run ./tools/ensure-limboai.ps1 separately")
    if os.name == "nt":
        try:
            import win32job, win32process, win32service, win32pipe, win32event, win32file
        except ImportError as error:
            check("pywin32", False, error, "Install pywin32 in this Python environment")
    try:
        engine = shutil.which(test_runner.godot_bin())
    except SystemExit:
        engine = None
    check("godot", engine, engine or os.getenv("GODOT"), "Build the project engine or correct GODOT")
    for name, item in items.items():
        path = ROOT / "tests" / (item["driver"] + ".gd")
        check("driver:" + name, path.is_file() and path.parent == ROOT / "tests",
              path, "Restore driver or update the map")
    return engine, checks


def doctor(as_json):
    _, checks = readiness(load_map()["journeys"])
    return emit(dict(operation="doctor", ok=all(c["ok"] for c in checks), checks=checks), as_json)


def plan(routes, names, related=False):
    selected = dict.fromkeys(names, "requested")
    for name in names:
        if name not in routes:
            raise ValueError(f"Unknown journey '{name}'. Use list or search for exact IDs.")
        if related:
            for other in routes[name].get("related", []):
                selected.setdefault(other, "related to " + name)
    groups = {}
    for name, reason in selected.items():
        item = routes[name]
        key = item["driver"], item.get("mode", "")
        group = groups.setdefault(key, dict(driver=key[0], mode=key[1], actions={}))
        group["actions"][name] = reason
        group["command"] = "python -B tools/verify_slime.py run " + " ".join(group["actions"]) + " --json"
    return list(groups.values())


def proof(item, text):
    checks = {}
    for label in item["required_observations"]:
        values = re.findall(rf"^\s*PASS_{re.escape(label)}=(true|false)\b", text, re.M)
        if values:
            checks[label] = all(v == "true" for v in values)
    missing = [k for k in item["required_observations"] if k not in checks]
    metrics = {}
    for key in item.get("measurements", []):
        values = re.findall(rf"(?:^|\s){re.escape(key)}=(-?\d+\.\d+)(?=\s|$)", text)
        if len(values) == 1:
            metrics[key] = dict(value=float(values[0]), unit="m")
        else:
            missing.append(key)
    return dict(checks=checks, missing=missing, measurements=metrics,
                observed=bool(checks) and all(checks.values()) and not missing)


def execute(group, routes):
    start = time.monotonic()
    stamp = datetime.now(timezone.utc)
    names = list(group["actions"])
    items = {name: routes[name] for name in names}
    folder = EVIDENCE_ROOT / (stamp.strftime("%Y%m%dT%H%M%S%fZ") + "-" + uuid.uuid4().hex[:8])
    log = folder / "stdout.log"
    record = dict(operation="run", ok=False, journey=names[0], run_id=folder.name,
                  started_at=stamp.isoformat(), evidence_dir=str(folder), stdout=str(log),
                  rerun_command=group["command"], inputs=items, driver=group["driver"])
    try:
        folder.mkdir(parents=True)
        engine, checks = readiness(items)
        record["engine"] = engine
        problems = [c for c in checks if not c["ok"]]
        if problems:
            record.update(detail="Blocked by prerequisites", problems=problems)
        else:
            args = ("--", group["mode"]) if group["mode"] else ()
            record["conditions"] = dict(driver=group["driver"], mode=group["mode"],
                                        timing=test_runner.timing_args(group["driver"]),
                                        engine=engine, engine_bytes=Path(engine).stat().st_size,
                                        engine_modified=Path(engine).stat().st_mtime_ns,
                                        preset=items[names[0]].get("preset"))
            result, raw = test_runner.run_one_output(engine, group["driver"], args)
            ok, metric, detail = result
            text = raw.decode(errors="replace")
            actions = {name: proof(item, text) for name, item in items.items()}
            incomplete = [f"{name} missing {obs['missing']}" for name, obs in actions.items() if obs["missing"]]
            record.update(metric=metric, detail=" ".join(filter(None, [detail, *incomplete])),
                          observations=actions, ok=ok and all(a["observed"] for a in actions.values()))
            log.write_bytes(raw)
            if log.read_bytes() != raw:
                raise OSError(f"Output mismatch at {log}")
    except (OSError, SystemExit, RuntimeError) as error:
        record.update(ok=False, detail=f"{record.get('detail', '')} {error}")
    record["elapsed_s"] = round(time.monotonic() - start, 3)
    manifest = folder / "manifest.json"
    try:
        with manifest.open("x", encoding="utf8") as f:
            json.dump(record, f, indent=2)
        if json.loads(manifest.read_text(encoding="utf8")) != record:
            raise OSError("Readback mismatch")
    except (OSError, ValueError) as error:
        record.update(ok=False, evidence_error=f"{manifest}: {error}")
    return record


def run_journey(name, as_json):
    return dispatch("run", [name], as_json, False)


def compare(paths):
    if len(paths) != 2:
        raise ValueError("Specify two movement manifests")
    a, b = (json.loads(Path(p).read_text(encoding="utf8")) for p in paths)
    if a["run_id"] == b["run_id"] or a["conditions"] != b["conditions"] or a["inputs"] != b["inputs"]:
        raise ValueError("Use different runs with matching conditions and actions")
    metrics = []
    for record in (a, b):
        observed = proof(record["inputs"]["movement"], Path(record["stdout"]).read_bytes().decode(errors="replace"))
        if not observed["observed"] or observed != record["observations"]["movement"]:
            raise ValueError("Incomplete or inconsistent movement proof")
        metrics.append(observed["measurements"])
    if not metrics[0]:
        raise ValueError("No comparable measurements")
    return dict(ok=a["ok"] and b["ok"], manifests=paths, verdicts=[a["ok"], b["ok"]],
                baseline=metrics[0], candidate=metrics[1],
                delta_m={k: round(metrics[1][k]["value"] - v["value"], 4) for k, v in metrics[0].items()})


def dispatch(op, names, as_json, related):
    try:
        mapping = load_map()
        routes = mapping["journeys"]
        if op == "report":
            if len(names) != 1:
                raise ValueError("Supply one measurement directory")
            return emit(index.report(mapping, Path(names[0])), as_json)
        if op == "doctor":
            return doctor(as_json)
        if op == "compare":
            return emit(compare(names), as_json)
        if op == "list":
            if not as_json:
                for key, item in routes.items():
                    print(f"{key}: {item['question']} -> {item['driver']}")
                return 0
            return emit(dict(operation=op, journeys=routes), True)
        if op in ("inventory", "audit", "search"):
            rows = index.inventory(mapping)
            if op == "audit":
                errors = index.audit(mapping, rows)
                return emit(dict(operation=op, ok=not errors, errors=errors, entries=len(rows)), as_json)
            if op == "search":
                if not names:
                    raise ValueError("Supply a feature or driver name")
                query = " ".join(names).casefold()
                rows = [r for r in rows if query in " ".join(
                    [r["path"], r["responsibility"], *r["areas"],
                     *(mapping["areas"][k]["title"] for k in r["areas"]),
                     *(name + " " + routes[name]["question"] for name in r["journeys"])]).casefold()]
            return emit(dict(operation=op, ok=bool(rows), entries=rows), as_json)
        if not names:
            raise ValueError("Supply a journey ID from list")
        for name in names:
            if name in mapping["manual"]:
                raise ValueError(f"{name} requires manual review. {mapping['manual'][name]}")
            matches = [key for key in routes if name in key]
            if name not in routes and len(matches) > 1:
                raise ValueError(f"Ambiguous action {name}. Select from {matches}")
        groups = plan(routes, names, related)
        if op == "plan":
            items = {k: routes[k] for g in groups for k in g["actions"]}
            _, checks = readiness(items)
            return emit(dict(operation=op, groups=groups, actions=items, prerequisites=checks,
                             separate_scopes=mapping["scopes"],
                             ok=all(c["ok"] for c in checks)), as_json)
        runs = [execute(group, routes) for group in groups]
        return emit(runs[0] if len(runs) == 1 else dict(ok=all(r["ok"] for r in runs), runs=runs), as_json)
    except (KeyError, OSError, ValueError, subprocess.CalledProcessError) as error:
        emit(dict(operation=op, ok=False, error=str(error)), as_json)
        return 2


def main(argv=None):
    parser = argparse.ArgumentParser(description="Inspect tests and replay mapped Slime actions.",
        epilog="search TEXT | plan/run ID [ID ...] | compare BASE_MANIFEST CANDIDATE_MANIFEST (movement) | report DIRECTORY")
    parser.add_argument("operation", choices=("list", "inventory", "audit", "search", "doctor", "plan", "run", "compare", "report"))
    parser.add_argument("names", nargs="*")
    parser.add_argument("--json", action="store_true", help="Compact JSON output")
    parser.add_argument("--related", action="store_true", help="Add direct related journeys in map order")
    args = parser.parse_args(argv)
    return dispatch(args.operation, args.names, args.json, args.related)


if __name__ == "__main__":
    sys.exit(main())
