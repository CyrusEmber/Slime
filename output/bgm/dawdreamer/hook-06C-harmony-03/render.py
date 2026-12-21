"""06+C: expressive takes of the first five harmonisations, not session 02."""
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
spec = spec_from_file_location("base", HERE.parent / "hook-06C-harmony-01" / "render.py")
base = module_from_spec(spec)
spec.loader.exec_module(base)
keys, mido, SR = base.keys, base.mido, base.SR
import soundfile as sf
keys.HERE = HERE
STEP = base.PPQ // 2

# Top-line touch in two phrases, then the bass dynamic offset per dotted beat.
# The last field contains short ornaments within existing notes, in eighths.
TAKES = {
    "A": (
        [51,66,69,52, 68,53, 51,65,77,59, 65],
        [48,55,65,49, 53,62,76,57, 73,62,59,55,49,54],
        [-4,-1,0,-3, -1,3,0,-6, -6,-4,0,3, 1,-2,-3,-8],
        {22:("G4",51), 23:("A4",46)},
    ),
    "B": (
        [46,58,65,52, 71,57, 54,69,84,67, 71],
        [45,52,60,48, 54,63,76,59, 80,62,59,53,49,57],
        [-7,-5,-3,-2, 1,5,4,-3, -7,-5,-1,2, 4,0,-4,-7],
        {14.5:("C5",60), 37:("E5",78), 37.5:("D5",62)},
    ),
    "C": (
        [49,64,59,44, 76,46, 46,59,73,52, 64],
        [43,49,63,45, 46,59,77,48, 67,55,51,48,44,52],
        [-4,-6,4,-5, -6,0,3,-5, -6,-5,4,0, -1,-4,-1,-7],
        {21:("Bb4",54), 22:("A4",45), 32.5:("A#4",49)},
    ),
    "D": (
        [50,63,69,52, 64,49, 47,61,76,57, 60],
        [47,55,65,51, 52,63,75,61, 78,61,57,51,46,48],
        [-4,0,-2,-5, -2,3,0,-7, -5,-2,0,4, 5,0,-5,-10],
        {21:("G4",52), 22.5:("E4",44), 41.5:("F4",45)},
    ),
    "E": (
        [64,76,69,54, 73,56, 62,73,84,63, 73],
        [50,57,70,52, 57,66,80,61, 84,69,64,61,58,76],
        [3,-1,3,-2, 5,2,3,-1, -3,0,3,4, 6,3,6,-2],
        {21:("D4",53), 22:("A4",66), 35.5:("A4",63)},
    ),
}


def perform(label, midi):
    call, reply, curve, additions = TAKES[label]
    touches = iter(call + reply)
    inserts = {round(pos*STEP): (base.bank.pitch(k), v) for pos,(k,v) in additions.items()}
    rh, lh = [], []
    for start, end, key, velocity in base.read_notes(midi.tracks[0]):
        if start % STEP:
            if label in ("D","E") and start == 18*STEP+8:
                end = 21*STEP-28
            rh.append((start, end, key, max(32, main-17)))
            continue
        main = next(touches)
        # Keep the original onsets. Lift the finger before an added neighbour.
        release = end
        for at in sorted(inserts, reverse=True):
            if start < at < end:
                if at == 32.5*STEP:
                    release = 33*STEP-9
                rh.append((at, release, *inserts[at]))
                release = at-10
        rh.append((start, release, key, main))
    assert len(rh) == 28+len(inserts) and next(touches,None) is None
    for on, off, key, velocity in base.read_notes(midi.tracks[1]):
        lh.append((on, off, key, velocity+curve[on//(3*STEP)]))
    return sorted(rh), lh


def voice(notes, track):
    # The source has one sample layer. Round the attack on soft notes
    # with a symmetric FIR blend while retaining the original piano.
    track[:] = [m for m in track if m.is_meta and m.type != "end_of_track"]
    audio = np.zeros((13*SR, 2), np.float32)
    events = []
    kernel = np.hanning(17)
    kernel /= kernel.sum()
    for on, off, note, vel in notes:
        events.extend([(on,"note_on",note,vel),(off,"note_off",note,0)])
        start = round((.1+on/(2*base.PPQ))*SR)
        hold = (off-on)/(2*base.PPQ)
        x = keys.sample(note)[:min(len(audio)-start, round((hold+1.4)*SR))]
        soft = np.clip((76-vel)/60,0,.7)
        if soft:
            filtered = np.column_stack([np.convolve(ch,kernel,"same") for ch in x.T])
            x = (1-soft)*x + soft*filtered
        t = np.arange(len(x))/SR
        env = np.minimum(1,t/.002)*np.exp(-np.maximum(0,t-hold)/(.24 if note<62 else .16))
        env *= np.minimum(1,(t[-1]-t)/.05)*(vel/70)**1.55
        audio[start:start+len(x)] += x*env[:,None]
    last = 0
    for tick, cmd, key, vel in sorted(events):
        track.append(mido.Message(cmd,note=key,velocity=vel,time=tick-last))
        last = tick
    track.append(mido.MetaMessage("end_of_track",time=8*base.BAR-last))
    return audio


def render(label):
    midi = mido.MidiFile(base.HERE / (label+".mid"))
    rh, lh = perform(label,midi)
    sound = voice(rh,midi.tracks[0]) + .84*voice(lh,midi.tracks[1])
    midi.save(HERE / (label+".mid"))
    take = keys.small_room(sound)
    take[-SR:] *= np.linspace(1,0,SR)[:,None]**2
    rms = np.sqrt(np.mean(take**2))
    assert np.isfinite(rms) and rms > .01
    return take/rms


if __name__ == "__main__":
    takes = {k: render(k) for k in TAKES}
    gain = .85/max(abs(x).max() for x in takes.values())
    for label, take in takes.items():
        take *= gain
        keys.export(label+".mp3", [take], .13)
    keys.export("06C-expressive.mp3", takes.values(), .13)
    pairs = []
    for label, take in takes.items():
        old, rate = sf.read(base.HERE / (label+".mp3"))
        assert rate == SR and old.shape == take.shape
        pairs.extend([old * (gain/np.sqrt(np.mean(old**2))), take])
    keys.export("compare.mp3", pairs, .13)
