"""Rebuild into the scratch directory provided by tools/with-temp.ps1."""
import argparse
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'production/.local/instruments/python'))

BASE = ROOT / 'output/bgm/dawdreamer/Island-01'
ABC = BASE.parent / 'Wanderer-ABC'


def compare(actual, expected):
    import numpy as np
    import soundfile as sf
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
    required = {BASE: 'Cello',
                ABC: 'Steel Clean Kit'}
    if not full:
        required[BASE] += ' Strings Piano Shore Sky Bass'
    missing = [f'{folder.name}/{name}.wav' for folder, names in required.items()
               for name in names.split() if not (folder / (name+'.wav')).is_file()]
    if missing:
        raise FileNotFoundError('请先恢复 output/bgm/dawdreamer 下的原始独奏和对齐分轨：'
                                + ', '.join(missing))

    def render(project, target, expected, *args):
        folder = scratch / target
        folder.mkdir()
        subprocess.run([sys.executable, '-B', str(project / 'render.py'), '--out',
                        str(folder), '--lossless', *args], cwd=ROOT, check=True)
        files = {p.relative_to(folder).as_posix() for p in folder.rglob('*') if p.is_file()}
        if files != set(expected):
            raise ValueError(f'{target}: unexpected or missing files {files ^ set(expected)}')
        for name in sorted(files):
            reference = project / name
            if name.endswith('.wav') and not reference.exists():
                # A full rebuild creates fresh float stems. The downstream
                # FLAC layers and masters still receive exact sample checks.
                import soundfile as sf
                import numpy as np
                with sf.SoundFile(folder / name) as audio:
                    if (audio.channels, audio.samplerate, len(audio), audio.subtype) != (2, 48000, 5568000, 'FLOAT'):
                        raise ValueError(name)
                    if not all(np.isfinite(block).all() for block in audio.blocks(65536)):
                        raise ValueError(name)
            else:
                compare(folder / name, reference)
        print(f'{target}: {len(files)} checked', flush=True)
        return folder

    base = BASE
    if full:
        render(BASE, 'birth', ['Birth.mid', 'Birth.flac'], '--only', 'birth')
        base = render(BASE, 'wanderer', ['Wanderer.flac', 'Wanderer.mid', 'Piano.wav',
                      'Strings.wav', 'Bass.wav', 'Shore.wav', 'Sky.wav'], '--only', 'wanderer')
    render(BASE, 'bowing', ['Cello.musicxml'], '--score')
    render(BASE, 'strings', ['Strings.wav'], '--only', 'cello')
    render(ABC, 'scores', ['Steel.mid', 'Clean.mid', 'Kit.mid'], '--score')
    render(ABC, 'clean', ['layers/clean.flac'], '--layer', 'clean')
    render(ABC, 'starlight', ['B-Starlight.flac', 'Pulse.mid', 'Sub.mid'], '--only', 'B', '--base', str(base))
    tracks = 'piano cello shore bass steel banjo arp pad sub clean kit sky'.split()
    render(ABC, 'all', ['A-Field.flac', 'B-Starlight.flac', 'C-Horizon.flac', 'ABC.flac',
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
