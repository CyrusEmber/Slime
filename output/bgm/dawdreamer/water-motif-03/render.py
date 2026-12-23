"""Creek to Sea: four eight-bar melodic studies, solo piano.
Alexander Holm, Salamander Grand Piano, transposed, enveloped and mixed.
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
pitch = dict(zip("DEFGABcdef", [62,64,65,67,69,71,72,74,76,77]))
# Pitch (lowercase = upper octave), eighths, velocity. Dash = breath.
# Each bar lasts two seconds. The opening notes stay fixed across meters.
scores = {
    'A': ('6/8', 60, """
    -1 F1:54 G1:61 A2:74 F1:53 | -1 G1:57 A1:65 B2:77 G1:57
    c2:76 B1:64 A2:67 G1:55 | F3:60 E2:49 -1
    -1 F1:53 G1:59 A2:70 F1:50 | -1 G1:60 A1:67 B2:77 G1:58
    c2:79 A1:68 G1:60 F1:55 E1:50 | D6:55
    """),
    'B': ('3/4', 90, """
    F2:64 G1:56 A1:70 F2:53 | G2:67 A1:61 B1:74 G2:56
    A2:68 c1:74 B1:63 A1:58 G1:54 | E2:53 F3:61 -1
    A2:68 B1:62 c1:77 A2:59 | B2:69 c1:66 d1:81 B2:61
    A2:69 G1:59 F1:57 E2:51 | D6:55
    """),
    'C': ('4/4', 120, """
    F3:62 G1:55 A3:72 F1:53 | G3:66 A1:60 B3:77 G1:56
    A3:67 c1:69 d2:79 c1:64 B1:60 | A5:66 G2:52 -1
    F3:56 G1:52 A3:67 F1:52 | G2:60 A1:63 B3:73 c1:66 d1:70
    e3:80 d1:67 c2:62 A2:56 | G2:56 E1:47 D5:53
    """),
    'D': ('9/8', 90, """
    F1:53 G1:60 A4:72 F3:52 | G1:57 A1:63 B4:76 G3:56
    A1:61 B1:67 c4:79 B2:62 A1:56 | G3:62 E2:51 F3:56 -1
    F1:51 G1:58 A4:70 F3:54 | G1:57 A1:64 B4:76 G2:57 A1:61
    B1:64 c1:71 d4:81 A2:62 G1:55 | F2:60 E1:49 D6:55
    """),
}


def perform(meter, bpm, score):
    numerator, denominator = map(int, meter.split('/'))
    eighths = numerator * 8 // denominator
    unit = 60 / bpm / (2 if denominator == 4 else 3)
    assert abs(unit*eighths-2) < 1e-8
    bars = score.replace('\n','|').strip(' |').split('|')
    assert len(bars) == 8
    events = []
    for i, bar in enumerate(bars):
        pos = 0
        names = ''
        for token in bar.split():
            note, _, velocity = token.partition(':')
            key, count = note[0], int(note[1:])
            if key != '-':
                names += key
                events.append((2*i+pos*unit, count*unit*.97, pitch[key], int(velocity)))
            pos += count
        assert pos == eighths, (i,bar)
        if i < 2:
            assert names == ('FGAF','GABG')[i]
    return piano['render'](events, 18)


def save(name, audio):
    path = HERE / (name+'.mp3')
    sf.write(path,audio,SR)
    check, rate = sf.read(path)
    assert rate == SR and check.shape == audio.shape and np.isfinite(check).all()
    assert .2 < abs(check).max() < 1
    for clip in check.reshape(-1,18*SR,2):
        assert all(np.mean(bar**2) > 1e-6 for bar in clip[:16*SR].reshape(8,-1))
    print(name, len(check)/rate, abs(check).max())


if __name__ == '__main__':
    takes = {name:perform(*spec) for name,spec in scores.items()}
    for track in takes.values():
        track /= np.sqrt(np.mean(track**2))
    gain = .80 / max(abs(a).max() for a in takes.values())
    for name, audio in takes.items():
        save(name, audio*gain)
    save('compare', np.concatenate(list(takes.values()))*gain)
