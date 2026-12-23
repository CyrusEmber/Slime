"""Four original eight-bar character sketches. Run from project root, Python -B.
Salamander Grand Piano, Alexander Holm, CC BY 3.0. Retuned, enveloped and mixed.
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
SLOT = 18
# Each line is one bar: duration in seconds, melody (pitch:eighths:touch),
# then left hand (pitch at successive positions in the pattern). - is a rest.
# Uppercase C4..B4, lowercase c5..g5, X = Bb4, H = F#4.
KEYS = dict(zip("CDEFHGAXBcdefg", [60,62,64,65,66,67,69,70,71,72,74,76,77,79]))
SCORES = {
    # 5/8, 3+2. Three steps up, a soft landing, then a smaller answering curve.
    'A': (5, [(0,2.8,43),(2,1.3,28),(3,1.8,36)], """
    1.83 A:1:62 d:1:73 e:1:81 B:2:64   | 50 57 65
    1.88 A:2:64 G:1:55 E:2:52          | 48 55 60
    1.80 A:1:63 d:1:75 e:1:82 B:2:64   | 43 50 59
    1.99 A:1:61 G:1:56 D:2:60 -:1:0    | 50 57 65
    1.82 F:1:57 A:1:65 c:1:70 d:2:77   | 53 60 64
    1.89 e:2:80 d:1:67 B:1:62 G:1:54   | 43 50 59
    1.84 A:1:63 d:1:73 e:1:78 B:2:61   | 45 52 55
    2.15 A:1:59 E:1:50 D:3:56          | 38 45 53
    """),
    # 3/4, F major. The short returning third opens into a rising sixth.
    'B': (6, [(0,4,40),(2,3.6,32),(2.08,3.4,29)], """
    1.96 c:3:72 A:1:56 c:2:62          | 53 57 64
    2.04 G:1:53 A:1:58 E:1:49 F:3:61   | 50 57 60
    1.92 c:3:71 A:1:55 c:2:65          | 46 53 62
    2.08 G:2:58 e:3:74 -:1:0           | 48 55 64
    1.91 f:3:80 e:1:65 c:2:60          | 50 57 65
    1.99 d:2:71 A:1:55 X:1:60 G:2:51   | 46 53 62
    2.00 c:3:70 A:1:53 c:2:59          | 48 55 64
    2.10 G:1:50 A:1:55 E:1:46 F:3:58   | 41 53 57
    """),
    # 4/4. Two quiet calls from below, then a long offbeat answer.
    'C': (8, [(0,3,41),(3,2,34),(6,1.8,27)], """
    1.92 D:1:60 D:2:53 B:3:77 A:1:62 G:1:54 | 43 50 59
    2.03 E:3:61 G:1:55 A:3:66 -:1:0         | 48 55 59
    1.91 D:1:61 D:2:53 B:3:78 A:1:63 G:1:57 | 47 54 62
    2.10 E:2:59 H:1:56 G:4:65 -:1:0         | 48 55 59
    1.88 G:1:62 G:2:58 d:3:80 c:1:66 B:1:61 | 40 47 55
    2.04 A:3:65 E:1:52 H:2:60 A:2:67        | 42 50 57
    1.94 D:1:58 D:2:51 B:3:73 A:1:58 H:1:51 | 48 55 54
    2.18 G:6:63 -:2:0                       | 43 50 -
    """),
    # 6/8. The high voice falls first and climbs back over two full bars.
    'D': (6, [(0,4,44),(1,2.1,27),(3,2.9,36),(5,1,24)], """
    2.02 f:2:74 c:1:58 d:3:68          | 46 53 57 53
    1.98 X:2:62 F:1:51 G:2:56 A:1:60   | 43 50 58 50
    1.92 X:1:63 c:1:67 d:1:71 f:2:78 g:1:80 | 39 46 55 46
    2.08 f:3:71 c:2:55 -:1:0           | 41 48 57 -
    1.98 f:2:76 c:1:60 d:3:69          | 43 50 58 50
    1.93 X:2:62 F:1:51 G:1:55 X:1:61 c:1:65 | 39 46 55 46
    1.97 d:2:72 f:1:75 c:2:62 A:1:54   | 41 48 57 48
    2.12 X:6:60                        | 34 41 50 -
    """),
}


def perform(width, pattern, score):
    bars = score.strip().splitlines()
    assert len(bars) == 8
    right, left = [], []
    time = 0
    for i, bar in enumerate(bars):
        phrase, bass = bar.split('|')
        seconds, *notes = phrase.split()
        beat = float(seconds)/width
        pos = 0
        for token in notes:
            key, count, touch = token.split(':')
            if key != '-':
                gate = .82 if key == 'D' and i != 7 and width == 8 else .975
                right.append((time+beat*pos,beat*int(count)*gate,KEYS[key],int(touch)))
            pos += int(count)
        assert pos == width, bar
        for (at, length, level), note in zip(pattern,bass.split(),strict=True):
            if note != '-':
                left.append((time+at*beat+.014,length*beat,int(note),
                             level+[0,-3,0,-4,2,1,-1,-4][i]))
        time += float(seconds)
    assert 15 <= time < 17
    melody = piano['render'](right,SLOT)
    return melody, melody + .77*piano['render'](left,SLOT)


def save(name, audio):
    path = HERE/(name+'.mp3')
    sf.write(path,audio,SR)
    check, rate = sf.read(path)
    assert rate == SR and check.shape == audio.shape and np.isfinite(check).all()
    assert .25 < abs(check).max() < .99
    for clip in check.reshape(-1,SLOT*SR,2):
        assert min(np.mean(part**2) for part in np.split(clip[:15*SR],15)) > 1e-7
        assert abs(clip[-SR//2:]).max() < .001
    print(name,len(check)/rate,round(abs(check).max(),3))


if __name__ == '__main__':
    takes = [perform(*score) for score in SCORES.values()]
    for name, group in zip(('melodies','compare'),zip(*takes),strict=True):
        clips = [clip/np.sqrt(np.mean(clip**2)) for clip in group]
        gain = .8/max(abs(clip).max() for clip in clips)
        save(name,np.concatenate(clips)*gain)
        if name == 'compare':
            for key, clip in zip(SCORES,clips,strict=True):
                save(key,clip*gain)
