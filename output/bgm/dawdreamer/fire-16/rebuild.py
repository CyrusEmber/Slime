"""Recreate Starfire 16 in an isolated directory. Never modify the album master."""
import argparse
import hashlib
from pathlib import Path
import runpy
import shutil
import subprocess

BASE = Path(__file__).resolve().parent.parent
TAKES = {
    "fire-13-arrange/cello": "fire-12/cello",
    "fire-14/cello2": "fire-09/cello2",
    "fire-14/violin2": "fire-09/violin2",
    "fire-15/clarinet": "fire-15/clarinet",
    "fire-15/violin": "fire-15/violin",
    "fire-15-middle/E-clarinet": "fire-15-middle/E-clarinet",
    "fire-15-middle/E-violin": "fire-15-middle/E-violin",
    "fire-14-landing/landing": "fire-14-landing/landing",
}


def inputs():
    yield from runpy.run_path(str(BASE/"fire-13/rebuild.py"))["inputs"]()
    for folder in ("fire-13-banjo", "fire-14", "fire-15-middle", "fire-15", "fire-16"):
        yield Path(folder)/"mix.py"
    for folder in ("fire-14", "fire-15-middle", "fire-15"):
        yield Path(folder)/"score.py"
    yield Path("fire-13-banjo/touch.py")
    yield Path("fire-13-melody/03-spring.musicxml")
    yield Path("fire-balance-01/compare.py")
    for src in TAKES.values():
        if not src.startswith(("fire-09/", "fire-12/")):
            yield Path(src+".musicxml")


def rebuild(root, exe):
    import numpy as np

    root.mkdir(parents=True, exist_ok=False)
    for item in inputs():
        (root/item).parent.mkdir(exist_ok=True)
        shutil.copyfile(BASE/item, root/item)
    for dest, src in TAKES.items():
        path = root/dest
        path.parent.mkdir(exist_ok=True)
        if exe:
            print("MuseSounds", src, flush=True)
            subprocess.run([exe, "--sound-profile", "MuseSounds", "--tracks-diff",
                            path.with_suffix(".json"), "-o", path.with_suffix(".wav"),
                            root/(src+".musicxml")], check=True,
                           creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
        else:
            for ext in (".json", ".wav"):
                shutil.copyfile(BASE/(dest+ext), path.with_suffix(ext))
    recipe = runpy.run_path(str(root/"fire-16/mix.py"))
    locked = recipe["v"]["mix"]()
    recipe["p"].ffmpeg("-n","-f","f32le","-ar","48000","-ac","2","-i","-",
                       "-c:a","flac","-sample_fmt","s32",str(root/"fire-15/fire-15.flac"),
                       data=locked.astype("<f4").tobytes())
    recipe["render"]()
    name = "fire-16/fire-16.mp3"
    original, result = (recipe["read"](folder/name) for folder in (BASE,root))
    if original.shape != result.shape or result.shape != (120*48000,2):
        raise ValueError("Expected 120 seconds of 48 kHz stereo")
    corr = [float(np.corrcoef(a,b)[0,1]) for a,b in zip(original.T,result.T,strict=True)]
    digest = hashlib.sha256((root/name).read_bytes()).hexdigest()
    print("L/R correlation",corr,"rebuilt SHA-256",digest)
    if not all(c > .999 for c in corr):
        raise ValueError("Rebuild differs from the approved recording")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("destination", type=Path)
    cli.add_argument("--musescore", type=Path, help="render scores instead of copying local takes")
    args = cli.parse_args()
    rebuild(args.destination.resolve(),args.musescore)
