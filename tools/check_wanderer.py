"""Rebuild into the scratch directory provided by tools/with-temp.ps1."""
import argparse
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'production/.local/instruments/python'))
import numpy as np
import soundfile as sf

BASE = ROOT / 'output/bgm/dawdreamer/Island-01'
ABC = BASE.parent / 'Wanderer-ABC'


def compare(actual, expected):
    if actual.suffix not in ('.wav', '.flac'):
        if actual.read_bytes() != expected.read_bytes():
            raise ValueError(f'Score changed: {expected}')
        return
    # Float WAVs can differ in metadata. Compare every decoded sample.
    with sf.SoundFile(actual) as new, sf.SoundFile(expected) as old:
        for field in ('samplerate', 'channels', 'frames', 'subtype'):
            if getattr(new, field) != getattr(old, field):
                raise ValueError(f'{expected}: {field} changed')
        for i, block in enumerate(new.blocks(blocksize=65536)):
            reference = old.read(len(block))
            if not np.array_equal(block, reference):
                raise ValueError(f'{expected}: block {i}, max delta {np.max(abs(block-reference))}')


def check(scratch, full):
    def render(project, target, expected, *args):
        folder = scratch / target
        folder.mkdir()
        subprocess.run([sys.executable, '-B', str(project / 'render.py'), '--out',
                        str(folder), *args], cwd=ROOT, check=True)
        files = {p.relative_to(folder).as_posix() for p in folder.rglob('*') if p.is_file()}
        if files != set(expected):
            raise ValueError(f'{target}: unexpected or missing files {files ^ set(expected)}')
        for name in sorted(files):
            compare(folder / name, project / name)
        print(f'{target}: {len(files)} matched', flush=True)
        return folder

    base = BASE
    if full:
        render(BASE, 'birth', ['Birth.mid', 'Birth.wav'], '--only', 'birth')
        base = render(BASE, 'wanderer', ['Wanderer.wav', 'Wanderer.mid', 'Piano.wav',
                      'Strings.wav', 'Bass.wav', 'Shore.wav', 'Sky.wav'], '--only', 'wanderer')
    render(BASE, 'bowing', ['Cello.musicxml'], '--score')
    render(BASE, 'strings', ['Strings.wav'], '--only', 'cello')
    render(ABC, 'scores', ['Steel.mid', 'Clean.mid', 'Kit.mid'], '--score')
    render(ABC, 'clean', ['layers/clean.flac'], '--layer', 'clean')
    render(ABC, 'starlight', ['B-Starlight.wav', 'Pulse.mid', 'Sub.mid'], '--only', 'B')
    tracks = 'piano cello shore bass steel banjo arp pad sub clean kit sky'.split()
    render(ABC, 'all', ['A-Field.wav', 'B-Starlight.wav', 'C-Horizon.wav', 'ABC.wav',
           'Ganjo.mid', 'Pulse.mid', 'Sub.mid', *(f'layers/{name}.flac' for name in tracks)],
           '--all', '--base', str(base))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('scratch', type=Path)
    parser.add_argument('--full', action='store_true', help='Include the local bass plugin')
    args = parser.parse_args()
    scratch = args.scratch.resolve()
    if scratch.parent != ROOT / 'temp' or not scratch.is_dir():
        parser.error('Run inside tools/with-temp.ps1')
    check(scratch, args.full)
