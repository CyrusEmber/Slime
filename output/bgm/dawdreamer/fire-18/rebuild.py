"""Build Starfire 18 in a fresh tree and check the accepted MP3 byte for byte."""
import argparse
import hashlib
from pathlib import Path
import shutil
import subprocess
import sys

BASE = Path(__file__).resolve().parent.parent


def rebuild(root, musescore):
    # Run each generation in a separate process. Earlier recipes have
    # different modules with the same names and look up adjacent scores.
    args = [sys.executable, "-B", BASE/"fire-16/rebuild.py", root]
    if musescore:
        args.extend(["--musescore", musescore])
    subprocess.run(args, check=True)
    for version in ("fire-17", "fire-18"):
        script = Path(version)/"mix.py"
        (root/version).mkdir()
        shutil.copyfile(BASE/script, root/script)
        subprocess.run([sys.executable, "-B", root/script], check=True)

    name = Path("fire-18/fire-18.mp3")
    expected, actual = [hashlib.sha256((folder/name).read_bytes()).hexdigest()
                        for folder in (BASE, root)]
    print("Starfire 18 rebuilt SHA-256", actual)
    if actual != expected:
        raise ValueError(f"Rebuilt MP3 differs from the approved master {expected}")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("destination", type=Path, help="new directory for all intermediate files")
    cli.add_argument("--musescore", type=Path, help="render scores instead of copying local takes")
    args = cli.parse_args()
    rebuild(args.destination.resolve(), args.musescore)
