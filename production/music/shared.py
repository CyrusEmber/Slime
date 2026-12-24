"""Offline stages. Paths in a recipe are relative to its isolated working tree."""
from dataclasses import dataclass
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import zipfile
import zlib


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def verify(root, expected):
    for name, wanted in expected.items():
        actual = digest(root / name)
        if actual != wanted:
            raise ValueError(f"{name}: expected {wanted}, got {actual}")


def restore(root, destination, names, approved):
    verify(root, approved)
    expected = {name: approved.get(name) or digest(root / name) for name in names}
    existing = {n: h for n, h in expected.items() if (destination / n).exists()}
    verify(destination, existing)
    missing = {n: h for n, h in expected.items() if n not in existing}
    if not missing:
        return
    destination.mkdir(parents=True, exist_ok=True)
    # Stage on the destination volume. A failed copy must never occupy a final path.
    with tempfile.TemporaryDirectory(dir=destination, prefix=".restore-") as folder:
        pending = Path(folder)
        for name in missing:
            path = pending / name
            path.parent.mkdir(parents=True, exist_ok=True)
            with (root / name).open("rb") as src, path.open("xb") as dst:
                shutil.copyfileobj(src, dst)
        verify(pending, missing)
        for name in missing:
            target = destination / name
            target.parent.mkdir(parents=True, exist_ok=True)
            # Windows rename refuses an existing path. POSIX rename would replace it.
            if sys.platform == "win32":
                (pending / name).rename(target)
            else:
                target.hardlink_to(pending / name)
        verify(destination, expected)


@dataclass(frozen=True)
class Stage:
    name: str
    inputs: tuple
    outputs: tuple
    command: tuple
    libraries: tuple = ()


def fingerprint(path):
    if path.is_file():
        return digest(path)
    files = sorted(p for p in path.rglob("*") if p.is_file())
    if not files:
        raise FileNotFoundError(path)
    return [(p.relative_to(path).as_posix(), digest(p)) for p in files]


def reuse(archive, root, stage, key):
    try:
        with zipfile.ZipFile(archive) as bundle:
            meta = json.loads(bundle.read("manifest.json"))
            if meta["key"] != key or set(meta["files"]) != set(stage.outputs):
                return False
            for name in stage.outputs:
                with bundle.open(name) as src, (root / name).open("wb") as dst:
                    shutil.copyfileobj(src, dst)
            verify(root, meta["files"])
            return True
    except (OSError, ValueError, TypeError, KeyError, EOFError, zipfile.BadZipFile, zlib.error):
        return False


def run_stage(stage, root, cache, libraries, environment, fresh=False):
    inputs = [(name, digest(root / name)) for name in stage.inputs]
    signature = [environment, stage.command, inputs, [(k, libraries[k]) for k in stage.libraries]]
    key = hashlib.sha256(json.dumps(signature, sort_keys=True).encode()).hexdigest()
    for name in stage.outputs:
        (root / name).parent.mkdir(parents=True, exist_ok=True)
    archive = cache / (stage.name + ".zip") if cache else None
    if archive and not fresh and reuse(archive, root, stage, key):
        print("reuse", stage.name, flush=True)
        return True
    print("render", stage.name, flush=True)
    for name in stage.outputs:
        (root / name).unlink(missing_ok=True)
    command = [arg.replace("{root}", str(root)) for arg in stage.command]
    subprocess.run([sys.executable, "-B", *command], check=True)
    files = {name: digest(root / name) for name in stage.outputs}
    if archive:
        cache.mkdir(parents=True, exist_ok=True)
        pending = root / (stage.name + ".zip")
        with zipfile.ZipFile(pending, "w", zipfile.ZIP_DEFLATED, compresslevel=1) as bundle:
            for name in stage.outputs:
                bundle.write(root / name, name)
            bundle.writestr("manifest.json", json.dumps({"key": key, "files": files}))
        pending.replace(archive)
    return False
