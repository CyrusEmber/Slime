"""Package the two music cues without the board's wind and surf."""
import argparse
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'production/.local/instruments/python'))
import numpy as np
import soundfile as sf

SOURCE = ROOT / 'output/bgm/dawdreamer'
DEST = ROOT / 'assets/music'
TRACKS = 'piano cello steel banjo clean arp pad sky bass sub kit'.split()


def encode(source, target, duration, rate):
    samples, hz = sf.read(source, dtype='float32')
    if hz != rate or samples.shape != (rate * duration, 2) or not np.isfinite(samples).all():
        raise ValueError(source)
    with sf.SoundFile(target, 'w', rate, 2, subtype='VORBIS', compression_level=0.3) as out:
        for offset in range(0, len(samples), 8192):
            out.write(samples[offset:offset + 8192])
    check, hz = sf.read(target, dtype='float32')
    if hz != rate or check.shape != samples.shape or not 0 < np.max(np.abs(check)) < 1:
        raise ValueError(target)
    print(target.name, target.stat().st_size, flush=True)


def export(scratch):
    song = json.loads((SOURCE / 'wanderer.json').read_text('utf8'))
    subprocess.run([sys.executable, '-B', str(SOURCE / 'Island-01/render.py'),
                    '--only', 'birth_music', '--out', str(scratch)], cwd=ROOT, check=True)
    rate = song['sampleRate']
    encode(scratch / 'BirthMusic.flac', scratch / 'birth.ogg', 62, rate)
    for track in TRACKS:
        encode(SOURCE / 'Wanderer-ABC/layers' / (track + '.flac'),
               scratch / (track + '.ogg'), song['duration'], rate)
    metadata = {key: song[key] for key in ('bpm', 'firstBeat', 'sections', 'duration')}
    metadata['tracks'] = TRACKS
    (scratch / 'wanderer.json').write_text(json.dumps(metadata, ensure_ascii=False, indent=2)
                                           + '\n', encoding='utf8')
    DEST.mkdir(exist_ok=True)
    for name in ['wanderer.json', 'birth.ogg', *(t + '.ogg' for t in TRACKS)]:
        (scratch / name).replace(DEST / name)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('scratch', type=Path)
    scratch = parser.parse_args().scratch.resolve()
    if scratch.parent != ROOT / 'temp' or not scratch.is_dir():
        parser.error('Run inside tools/with-temp.ps1')
    export(scratch)
