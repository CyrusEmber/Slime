"""Slime melody and four Water studies. Run with Python -B from project root.
Alexander Holm, Salamander Grand Piano, transposed, enveloped and mixed.
https://github.com/Tonejs/audio/tree/master/salamander
https://creativecommons.org/licenses/by/3.0/
"""
from functools import lru_cache
from pathlib import Path
import mido
import numpy as np
import soundfile as sf

HERE = Path(__file__).resolve().parent
SR = 44100
PIANO = Path("production/.local/instruments/Salamander")
IDEAS = dict(A=[65,67,69,65,67], B=[65,67,69,72,69],
             C=[67,69,71,67,62], D=[69,72,69,67,65])


@lru_cache(None)
def sample(pitch):
    root = 3 * round(pitch/3)
    name = ("C","Ds","Fs","A")[root%12//3] + str(root//12-1)
    wav, rate = sf.read(PIANO / (name + ".mp3"))
    assert rate == SR
    first = np.flatnonzero(abs(wav).max(axis=1) > .001)[0]
    wav = wav[max(0,first-90):]
    idx = np.arange(len(wav))
    x = np.arange(3*SR)*2**((pitch-root)/12)
    return np.column_stack([np.interp(x,idx,ch) for ch in wav.T])


def render(events, seconds):
    out = np.zeros((seconds*SR,2))
    release = round(.48*SR)
    for at, dur, key, vel in events:
        start = round(at*SR)
        n = round(dur*SR) + release
        tone = sample(key)[:n].copy()
        tone[-release:] *= np.linspace(1,0,release)[:,None]**2
        out[start:start+n] += tone*(vel/80)**1.55
    return out


def theme():
    midi = mido.MidiFile(HERE.parent / "hook-06-answers-01/C.mid")
    ticks = 0
    notes = {}
    for msg in midi.tracks[0]:
        ticks += msg.time
        if msg.type == "set_tempo":
            assert msg.tempo == 500000
        # Three lower harmony tones enter eight ticks behind the melody.
        if msg.type == "note_on" and msg.velocity and ticks%240 == 0:
            notes[ticks] = (msg.note,msg.velocity)
        elif msg.type == "note_off" and notes:
            t = max(notes)
            if notes[t][0] == msg.note:
                notes[t] = (*notes[t],ticks-t)
    line = [(t,p,v,d) for t,(p,v,d) in notes.items()]
    assert [p for _,p,_,_ in line] == [62,69,72,69,71,67,62,69,74,72,69,
                                       65,67,69,65,67,69,71,67,72,69,67,65,64,62]
    unit = .5/midi.ticks_per_beat
    return render([(t*unit,d*unit,p,v) for t,p,v,d in line],14)


def study(keys):
    unit = 30/84
    events = []
    for start, scale in [(0,1),(12,.90)]:
        for t,d,p,v in zip([0,1,2,5,6],[1,1,3,1,4],keys,[62,68,78,56,65]):
            events.append(((start+t)*unit,d*unit,p,v*scale))
    return render(events,10)


def save(name, audio):
    path = HERE / (name+".mp3")
    sf.write(path,audio,SR)
    check, rate = sf.read(path)
    assert rate == SR and check.shape == audio.shape
    assert np.isfinite(check).all() and .1 < abs(check).max() < 1
    print(name,len(check)/rate,abs(check).max())


def fire_opening():
    # Concert pitch, Fire 13 clarinet bars 1–8. Eighth note = 0.25 s.
    spark = [(69,1,68),(72,1,72),(81,2,80),(79,1,64),(76,1,59)]
    answer = [(77,2,69),(76,1,56),(74,3,61)]
    bars = [spark, [(77,3,70),(76,1,60),(74,1,55),(72,1,50)],
            spark, answer, [(74,3,54),(81,3,72)],
            [(76,3,64),(74,2,51),(0,1,0)], spark, answer]
    events = []
    t = 0
    for bar in bars:
        assert sum(n for _,n,_ in bar) == 6
        for pitch,n,vel in bar:
            if pitch:
                events.append((t*.25,n*.25,pitch,vel))
            t += n
    return render(events,14)


if __name__ == "__main__":
    clips = {"slime":theme(), **{k:study(v) for k,v in IDEAS.items()}}
    gain = .78/max(abs(a).max() for a in clips.values())
    for name, clip in clips.items():
        clip *= gain
        save(name,clip)
    save("compare",np.concatenate(list(clips.values())))
    fire = fire_opening()
    save("fire-opening",fire*.78/abs(fire).max())
