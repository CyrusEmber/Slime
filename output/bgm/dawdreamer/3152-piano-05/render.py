"""Thin out session 04 B by omitting selected inner notes only."""
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
spec = spec_from_file_location("session04", HERE.parent / "3152-piano-04" / "render.py")
prev = module_from_spec(spec)
spec.loader.exec_module(prev)
piano, score, mido = prev.piano, prev.score, prev.mido
piano.HERE = HERE

# Eighth-note offsets by bar. A tuple keeps only the named inner pitches.
# The two big 3152 statements, the borrowed D minor and the last resolution
# retain their weight. Leave most of the running eighths to the melody.
KEEP = [
    {0: None, 4: None}, {1: (68,)},
    {0: (69,), 4: (73,)}, {0: None, 6: (66,)},
    {0: (66,), 4: None}, {0: (68,), 4: (69,), 6: (68,)},
    {0: None}, {0: (67,), 4: (73,)},
    {0: None, 4: None}, {1: (68,), 6: None},
    {0: None, 4: (68,)}, {0: (66,), 4: None},
    {0: None, 4: (66,)}, {0: None, 6: (68,)},
    {0: None, 4: (68,)}, {0: None, 2: None},
]


def selected():
    for note in prev.inner(prev.CHORDS):
        bar, offset = divmod(note[0] // prev.STEP, 8)
        keep = KEEP[bar].get(offset, ())
        if keep is None or note[2] in keep:
            yield note


if __name__ == "__main__":
    midi = mido.MidiFile(prev.HERE / "B.mid")
    midi.tracks[1] = mido.MidiTrack()
    midi.tracks[1].name = "RH inner"
    sparse = score.voice(selected(), midi.tracks[1], False)
    midi.save(HERE / "B-light.mid")
    common = (score.voice(prev.TOP, mido.MidiTrack(), False)
              + .8 * score.voice(prev.BASS, mido.MidiTrack(), True))
    full = score.voice(prev.inner(prev.CHORDS), mido.MidiTrack(), False)
    old, new = (prev.finish(common + part) for part in (full, sparse))
    gain = .84 / max(abs(old).max(), abs(new).max())
    piano.export("B-light.mp3", [new * gain], .13)
    clips = []
    for take in (old, new):
        clip = take[:8*prev.SR] * gain
        clip[-prev.SR//4:] *= np.linspace(1, 0, prev.SR//4)[:, None]
        clips.append(clip)
    piano.export("compare.mp3", clips, .13)
