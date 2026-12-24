"""Rebuild the album edit in a new directory. Never overwrite the accepted MP3."""
import argparse
import hashlib
from pathlib import Path
import runpy
import shutil
import subprocess

BASE = Path(__file__).resolve().parent.parent
SCRIPTS = {
    "render.py": "element-piano-01 fire-piano-02 fire-ensemble-01 slime-echo-01 fire-quartet-01",
    "mix.py": ("fire-quartet-03 fire-05 fire-07 fire-09 fire-10 fire-11 fire-lines-01 "
               "fire-lines-02 fire-lines-03 fire-12 fire-13"),
    "score.py": "element-themes-01 fire-quartet-03 fire-04 fire-05 fire-13",
}
SCORES = {
    "fire-bridge-01": "clarinet cello",
    "fire-09": "violin violin2 cello2 clarinet cello",
    "fire-12": "clarinet cello",
    "fire-13": "clarinet",
}
TAKES = {"fire-09": "violin violin2 cello2", "fire-12": "clarinet cello", "fire-13": "clarinet"}


def inputs():
    for filename, folders in SCRIPTS.items():
        for folder in folders.split():
            yield Path(folder)/filename
    for folder, parts in SCORES.items():
        for name in parts.split():
            yield Path(folder)/(name+".musicxml")


def rebuild(root, exe):
    import numpy as np

    root.mkdir(parents=True, exist_ok=False)
    for item in inputs():
        (root/item).parent.mkdir(exist_ok=True)
        shutil.copyfile(BASE/item, root/item)
    for folder, parts in TAKES.items():
        for name in parts.split():
            path = root/folder/name
            if exe:
                print("MuseSounds", path, flush=True)
                subprocess.run([exe, "--sound-profile", "MuseSounds", "--tracks-diff",
                                path.with_suffix(".json"), "-o", path.with_suffix(".wav"),
                                path.with_suffix(".musicxml")], check=True,
                               creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
            else:
                for ext in (".json", ".wav"):
                    shutil.copyfile(BASE/folder/(name+ext), path.with_suffix(ext))

    # Rebuild the intermediate lossless master without requiring old listening tests.
    recipe = runpy.run_path(str(root/"fire-13/mix.py"))
    intermediate = recipe["m"]["mix"]()
    recipe["p"].ffmpeg("-n", "-f", "f32le", "-ar", "48000", "-ac", "2", "-i", "-",
                       "-c:a", "flac", "-sample_fmt", "s32", str(root/"fire-12/fire-12.flac"),
                       data=intermediate.astype("<f4").tobytes())
    recipe["main"]()
    accepted = BASE/"fire-13/fire-13.mp3"
    rebuilt = root/"fire-13/fire-13.mp3"
    read = recipe["study"]["read_audio"]
    original, rendered = read(accepted), read(rebuilt)
    if original.shape != rendered.shape or rendered.shape != (120*48000, 2):
        raise ValueError("Expected 120 seconds of 48 kHz stereo")
    correlation = [np.corrcoef(x, y)[0,1] for x,y in zip(original.T, rendered.T)]
    print("Stereo correlations", correlation, "rebuilt SHA-256", hashlib.sha256(rebuilt.read_bytes()).hexdigest())
    if not min(correlation) > .999:
        raise ValueError("Rebuilt audio differs from the accepted recording")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("destination", type=Path, help="new directory for the isolated build")
    cli.add_argument("--musescore", type=Path, help="render the scores instead of copying local takes")
    args = cli.parse_args()
    rebuild(args.destination.resolve(), args.musescore)
