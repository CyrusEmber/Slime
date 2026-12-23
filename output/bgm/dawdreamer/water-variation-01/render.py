"""Slime water variations, piano. Run with Python -B from project root.
Alexander Holm, Salamander Grand Piano, CC BY 3.0, pitch, fades and mix.
https://github.com/Tonejs/audio/tree/master/salamander
https://creativecommons.org/licenses/by/3.0/
"""
from pathlib import Path
import runpy
import numpy as np
import soundfile as sf

HERE = Path(__file__).resolve().parent
piano = runpy.run_path(str(HERE.parent / 'water-motif-02/render.py'))
SR = piano['SR']
line = [[62,69,72,69], [71,67], [62,69,74,72], [69],
        [65,67,69,65], [67,69,71,67], [72,69,67,65,64], [62]]
touch = [[59,67,74,57], [69,56], [54,64,78,64], [62],
         [58,60,71,52], [61,64,76,55], [77,67,59,56,51], [55]]
# Each digit is an eighth-note count. An unused last eighth is a breath.
# Meter, pulse per minute, melody, left hand (eighth, chord index, intensity).
studies = {
    'A': ('6/8', 60, '1221 42 1221 5 2121 2121 21111 6',
          [(0,0,43),(2,1,31),(3,2,37),(5,1,27)]),
    'B': ('3/4', 90, '2112 24 2112 5 2112 2112 11112 6',
          [(0,0,44),(2,2,34),(4,1,30)]),
    'C': ('4/4', 120, '3131 53 2132 7 3131 3131 31112 8',
          [(0,0,42),(3,1,31),(4,2,36),(6,3,30)]),
    'D': ('9/8', 90, '2142 63 1242 8 1143 1143 32211 9',
          [(0,0,41),(2,1,27),(3,2,33),(5,3,27),(6,2,35),(8,1,26)]),
}
chords = [(50,57,60,65),(43,50,55,59),(50,57,62,65),(50,53,57,64),
          (53,57,60,64),(43,50,55,59),(45,52,55,60),(50,53,57,64)]


def play(spec):
    meter, bpm, rhythm, pattern = spec
    num, den = map(int, meter.split('/'))
    width = num * 8 // den
    step = 60 / bpm / (2 if den == 4 else 3)
    assert abs(step*width-2) < 1e-8
    right, left = [], []
    for bar, (notes, levels, digits, chord) in enumerate(
            zip(line, touch, rhythm.split(), chords, strict=True)):
        start = bar*2
        pos = 0
        for key, level, n in zip(notes, levels, map(int,digits), strict=True):
            right.append((start+pos*step, n*step*.985, key, level))
            pos += n
        assert pos == width-(bar == 3)
        # Let the last answer fade into an open fifth.
        if bar == 7:
            left.extend([(start,1.9,38,39),(start+.06,1.85,57,29),
                         (start+.11,1.80,53,27)])
            continue
        for i, degree, level in pattern:
            if bar == 3 and i >= width-1:
                continue
            duration = min((width-i)*step, 1.56 if i == 0 else .68)
            left.append((start+i*step, duration, chord[degree],
                         level + [0,-3,1,-5,-3,0,2][bar]))
    assert len(right) == 25
    melody = piano['render'](right,18)
    return melody, melody + piano['render'](left,18)*.76


def level(audio, seconds):
    rms = np.sqrt(np.mean(audio[:seconds*SR]**2))
    assert rms > 0 and np.isfinite(audio).all()
    return audio / rms


def save(name, audio, lengths):
    path = HERE/(name+'.mp3')
    sf.write(path,audio,SR)
    data, rate = sf.read(path)
    assert rate == SR and data.shape == audio.shape
    assert np.isfinite(data).all() and .1 < np.max(abs(data)) < 1
    pos = 0
    for size in lengths:
        bars = data[pos:pos+(size-2)*SR].reshape(8,-1)
        assert np.min(np.mean(bars**2,axis=1)) > 1e-6
        pos += size*SR
    assert pos == len(data)
    print(name,len(data)/rate, round(float(np.max(abs(data))),3))


if __name__ == '__main__':
    ref, rate = sf.read(HERE.parent/'hook-06-answers-01/C.mp3')
    assert rate == 48000 and len(ref) == 13*rate
    x = np.arange(13*SR)*rate/SR
    original = np.column_stack([np.interp(x,np.arange(len(ch)),ch) for ch in ref.T])
    original = np.pad(original,((0,SR),(0,0)))
    hands = [level(original,12)]
    solo = [level(piano['theme'](),12)]
    for spec in studies.values():
        melody, both = play(spec)
        solo.append(level(melody,16))
        hands.append(level(both,16))
    for name, tracks in [('compare',hands), ('melodies',solo)]:
        gain = .8/max(np.max(abs(a)) for a in tracks)
        save(name,np.concatenate(tracks)*gain,[14,18,18,18,18])
        if name == 'compare':
            for key, track in zip(studies,tracks[1:],strict=True):
                save(key,track*gain,[18])
