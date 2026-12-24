"""Audit and rebuild local music assets without overwriting approved recordings."""
import argparse
from collections import Counter
import hashlib
from importlib.metadata import version
import json
from pathlib import Path
import runpy
import shutil
import sys
import tempfile

PROJECT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(PROJECT))
from production.music import shared, storage, water
from tools.check_resources import ALBUM_TRACKS

SOURCE = PROJECT / "output/bgm/dawdreamer"
CACHE = PROJECT / "production/.local/music-cache/water-28"
REVIEWS = PROJECT / "production/.local/music-reviews"


def dependencies(stages):
    outputs = {name: stage.name for stage in stages for name in stage.outputs}
    return sorted({name for stage in stages for name in stage.inputs} - outputs.keys())


def select_stages(stages, targets):
    if not targets:
        return stages
    requested = set(targets)
    needed = set()
    selected = []
    for stage in reversed(stages):
        if stage.name in requested or needed.intersection(stage.outputs):
            selected.append(stage)
            needed.update(stage.inputs)
            requested.discard(stage.name)
    if requested:
        raise ValueError(f"Unknown stages: {sorted(requested)}")
    return selected[::-1]


def fire_inputs():
    # Reuse the existing album recipe, including its earlier score dependencies.
    recipe = runpy.run_path(str(SOURCE / "fire-16/rebuild.py"))
    yield from recipe["inputs"]()
    for name in recipe["TAKES"]:
        for suffix in (".wav", ".json"):
            yield Path(name + suffix)
    for version in (13, 16, 18):
        yield Path(f"fire-{version}/rebuild.py")
    for version in (17, 18):
        yield Path(f"fire-{version}/mix.py")


def audit(details=False):
    totals = Counter()
    physical = 0
    for path in SOURCE.parent.rglob("*"):
        if path.is_file():
            totals[path.suffix] += path.stat().st_size
            physical += storage.allocated(path)
    for ext, size in totals.most_common():
        print(f"{ext:12} {size / 2**20:9.2f} MiB")
    print(f"output/bgm: {totals.total()/2**20:.2f} MiB, allocated {physical/2**20:.2f} MiB")
    stages = water.recipe()
    cached = sum(storage.allocated(p) for p in cache_entries(stages))
    print(f"Water cache: {cached/2**20:.2f} MiB")
    reviews = sum(storage.allocated(p) for p in REVIEWS.rglob("*") if p.is_file())
    print(f"Local reviews: {reviews/2**20:.2f} MiB")
    fire = set(fire_inputs())
    print("Starfire 18:", len(fire), "recipe inputs")
    if details:
        print("Starfire 18 <-", *sorted(fire))
    for name in sorted(fire):
        if not (SOURCE / name).is_file():
            print("MISSING Starfire source", name)
    print("Water dependencies (local stage outputs may be absent):")
    for stage in stages:
        if details:
            print(stage.name, "<-", *stage.inputs, *stage.libraries)
        absent = [name for name in stage.outputs if not (SOURCE / name).is_file()]
        if absent:
            print("  rebuild via", stage.name, ":", *absent)
    for name in dependencies(stages):
        if not (SOURCE / name).is_file():
            print("MISSING source", name)
    for name, path in (water.LIBRARIES | water.muse_libraries(Path.home())).items():
        if not path.exists():
            print("MISSING library", name, path)
    records = json.loads((PROJECT / "production/music/sources.json").read_text(encoding="utf8"))
    protected = {rec["path"]: rec["sha256"] for rec in records["recordings"]}
    protected.update(ALBUM_TRACKS)
    protected.update({(SOURCE / k).relative_to(PROJECT).as_posix(): v
                      for k, v in water.APPROVED.items()})
    for name, expected in protected.items():
        path = PROJECT / name
        status = "MISSING" if not path.is_file() else (
            "verified" if shared.digest(path) == expected else "DIFFERENT")
        print(status, name)
    known = {PROJECT / name for name in protected}
    known.update(SOURCE / name for name in fire)
    known.update(SOURCE / name for stage in stages for name in (*stage.inputs, *stage.outputs))
    unmanaged = [p for p in SOURCE.rglob("*") if p.suffix in (".wav", ".flac", ".mp3", ".ogg")
                 and p not in known]
    print("Unregistered audio (preserve):", len(unmanaged), "files,",
          round(sum(p.stat().st_size for p in unmanaged)/2**20, 2), "MiB")
    if details:
        for path in sorted(unmanaged):
            print("  preserve", path.relative_to(SOURCE))


def cache_entries(stages):
    if CACHE.resolve() != CACHE:
        raise ValueError("Refusing redirected cache")
    for stage in stages:
        path = CACHE / (stage.name + ".zip")
        if path.is_file() and not path.is_symlink():
            yield path


def save_review(root):
    hashes = {name: shared.digest(root / name) for name in water.RESTORE}
    key = hashlib.sha256(json.dumps(hashes, sort_keys=True).encode()).hexdigest()
    target = REVIEWS / ("water-" + key[:16])
    legacy = REVIEWS / ("water-" + hashes[water.folder(28) + "A28.wav"][:12])
    manifest = {"status": "unapproved", "sha256": hashes}
    # Keep older reviews and their diagnostics in place when the whole set matches.
    if not target.exists() and (legacy / "review.json").is_file():
        try:
            if json.loads((legacy / "review.json").read_text(encoding="utf8")) == manifest:
                target = legacy
        except ValueError:
            pass  # An interrupted legacy manifest cannot identify this set.
    if target.exists():
        if json.loads((target / "review.json").read_text(encoding="utf8")) != manifest:
            raise ValueError(f"Conflicting review: {target}")
        shared.restore(root, target, water.RESTORE, hashes)
    else:
        REVIEWS.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=REVIEWS) as folder:
            pending = Path(folder) / "review"
            shared.restore(root, pending, water.RESTORE, hashes)
            (pending / "review.json").write_text(json.dumps(manifest, indent=2), encoding="utf8")
            pending.rename(target)
    print("Unapproved review:", target)


def build(args):
    if not __debug__:
        raise RuntimeError("Renderers require Python assertions")
    root = args.scratch.resolve() / "water"
    root.mkdir()
    if args.cache and CACHE.resolve() != CACHE:
        raise ValueError("Refusing redirected cache")
    stages = water.recipe()[-1:] if args.from_base else select_stages(water.recipe(), args.stage)
    for name in dependencies(stages):
        (root / name).parent.mkdir(parents=True, exist_ok=True)
        folder = args.from_base if args.from_base and name in water.RESTORE else SOURCE
        shutil.copyfile(folder / name, root / name)
    required = {k for stage in stages for k in stage.libraries}
    paths = water.LIBRARIES.copy()
    if "MuseSampler" in required:
        paths.update(water.muse_libraries(Path.home()))
    libraries = {name: shared.fingerprint(paths[name]) if args.cache else None for name in required}
    environment = [sys.version, *(version(k) for k in ("numpy", "soundfile", "mido", "pedalboard"))]
    for stage in stages:
        shared.run_stage(stage, root, CACHE if args.cache else None, libraries, environment, args.fresh)
    if stages[-1].name != "a28-finish":
        return
    for name in water.APPROVED:
        print(name, shared.digest(root / name))
    if args.preview:
        save_review(root)
    elif args.restore:
        shared.restore(root, SOURCE, water.RESTORE, water.APPROVED)
        print("Restored or identical:", *water.RESTORE)
    else:
        shared.verify(root, water.APPROVED)


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("action", choices=("audit", "water", "compact", "clear-cache"))
    cli.add_argument("--scratch", type=Path)
    cli.add_argument("--cache", action="store_true")
    cli.add_argument("--fresh", action="store_true")
    mode = cli.add_mutually_exclusive_group()
    mode.add_argument("--restore", action="store_true", help="Only restore verified masters")
    mode.add_argument("--preview", action="store_true", help="Keep an isolated, unapproved review")
    source = cli.add_mutually_exclusive_group()
    source.add_argument("--stage", action="append", help="Build a named stage and its prerequisites")
    source.add_argument("--from-base", type=Path, help="Use an existing A27 folder tree")
    cli.add_argument("--apply", action="store_true")
    cli.add_argument("--details", action="store_true", help="List all dependencies and unregistered audio")
    args = cli.parse_args()
    if args.action in ("water", "compact"):
        if not args.scratch or args.scratch.resolve().parent != PROJECT / "temp":
            cli.error("Pass a fresh tools/with-temp.ps1 directory via --scratch")
    if args.action == "water":
        if args.stage and (args.restore or args.preview):
            cli.error("--restore and --preview require a complete build")
        build(args)
    elif args.action == "compact":
        storage.optimize(storage.history(SOURCE), args.scratch, args.apply)
    elif args.action == "clear-cache":
        for path in cache_entries(water.recipe()):
            print("remove" if args.apply else "would remove", path.name, path.stat().st_size)
            if args.apply:
                path.unlink()
    else:
        audit(args.details)


if __name__ == "__main__":
    main()
