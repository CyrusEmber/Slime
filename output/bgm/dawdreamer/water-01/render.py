"""Creek to sea: harp, piano and the Muse Woodwinds flute part."""
from collections import Counter
from functools import lru_cache
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path

import numpy as np
from score import HERE, LIB, FLUTE, elements

spec = spec_from_file_location("trio", LIB / "render.py")
trio = module_from_spec(spec)
spec.loader.exec_module(trio)
sf, piano, SR = trio.sf, trio.piano, trio.SR
piano.HERE = HERE
trio.sample = lru_cache(192)(trio.sample.__wrapped__)
START = .18
FRAMES = SR*122

# Low to high harp strings. Piano supplies the roots in the fuller passages.
VOICES = {
    "d":  [50,57,62,65,69,76], "da": [45,52,57,62,65,69],
    "g":  [43,50,59,62,69,74], "gm": [43,50,58,62,65,70],
    "f":  [41,48,57,60,67,72], "fh": [53,60,65,69,72,79],
    "c":  [48,55,60,64,67,74], "ce": [40,48,55,60,64,67],
    "bb": [46,53,57,62,65,72], "a":  [45,52,57,60,64,67],
    "e":  [40,47,55,59,62,67], "sus":[45,52,55,62,64,69],
    "a7": [45,52,55,61,64,69], "ds": [50,57,62,64,69,74],
    "dg": [50,55,59,62,67,74], "df": [50,57,60,65,69,72],
}

# Each digit selects a string in one eighth-note slot. Dots let the harp ring.
HARP = [
    "ds 01.4.. 53", "dg ..32.1 49", "df 01.43. 54", "dg .1.2.. 48",
    "ds 01.4.. 51", "bb .12.3. 48", "g 01.321 54", "sus 0.1... 51",
    "f 01.32. 61", "d 0.12.1 56", "c 01.3.2 56", "a 0.234. 53",
    "bb 012.31 58", "g 0.132. 57", "ce 01.23. 55", "ds 0.1.45 55",
    "fh .12.31 64", "g 012.3. 65", "c .1.432 60", "a 01.3.4 57",
    "bb 01.23. 57", "d 0.1.32 54", "g 0.12.3 52", "da 0..1.. 47",
    "bb 0..1.. 50", "f .1..2. 46", "gm 0.1.2. 51", "a 0..12. 49",
    "bb 0.1.3. 54", "d .1.2.. 48", "gm 0.12.. 51", "sus 0.1.2. 46",
    "gm 0.1.3. 54", "c 0.2..1 56", "f 0.1..2 51", "a 0.12.. 49",
    "bb 01.32. 54", "g 0.123. 54", "ce 0.1.2. 49", "sus .1.2.. 45",
    "d 01.3.1 55", "c 012.31 55", "e 01.3.1 56", "f 012.32 60",
    "bb .12321 63", "g .12342 65", "a .12345 68", "sus 01234. 62",
    "a7 0.1... 49", "a7 ....12 42",
    "d 012431 72", "g 012342 70", "bb 012432 74", "f 012345 67",
    "gm 01.32. 64", "g 01.342 69", "a 012432 70", "ds 01.345 63",
    "f 0.123. 63", "bb 012342 68", "g 01.32. 62", "d 012.45 62",
    "f 012342 65", "bb .123.2 62", "da 0.123. 54", "c 0..12. 50",
    "fh 0..1.. 49", "d 0.1..3 48", "c 01.32. 48", "a 0..2.. 44",
    "bb 01.2.. 54", "d 0.123. 52", "g 01.3.. 49", "ds 0.1.4. 46",
    "ds 01.4.. 48", "dg ..32.1 43", "df 01.43. 45", "dg .1.2.. 41",
    "ds 0.1.3. 40", "ds .4.... 37",
]

# Piano: offset in eighths, MIDI pitch, touch, duration. The second verse
# starts in the piano rather than doubling the flute's main tune.
PIANO = {
    2:"3:74:42:3", 4:"1:69:47:2 3:67:40:2", 6:"0:46:42:5",
    7:"3:71:48:2 5:67:41:1", 8:"0:45:46:4 1:64:38:3",
    9:"0:41:54:5", 10:"3:53:44:3", 11:"0:48:49:5",
    12:"3:64:52:2 5:60:41:1", 13:"0:46:53:5", 14:"3:59:44:3",
    15:"0:40:53:5", 16:"0:38:52:5 3:65:47:2 5:69:49:1",
    17:"0:41:59:5 3:60:47:3", 18:"0:43:57:5 3:59:44:3",
    19:"0:48:55:4", 20:"0:45:50:4 3:60:48:2 5:64:52:1",
    21:"0:46:53:4", 22:"0:38:50:5 3:57:41:2", 23:"0:43:49:4",
    24:"0:45:43:4 4:65:50:1 5:69:55:1",
    25:"0:46:44:5 0:74:72:3 3:72:58:1 4:69:61:2",
    26:"0:41:44:5 0:67:64:2 2:65:55:1 3:69:63:3",
    27:"0:43:42:5 0:70:66:2 2:69:54:1 3:67:56:3",
    28:"0:45:45:5 0:64:55:3 4:65:54:1 5:69:58:1",
    29:"0:46:46:5 0:74:72:3 3:72:61:1 4:69:64:2",
    30:"0:38:47:5 0:77:76:3 3:76:61:1 4:72:63:2",
    31:"0:43:45:5 0:70:62:2 2:69:55:1 3:67:53:3",
    32:"0:45:44:5 0:64:55:3 3:62:44:3",
    33:"0:43:47:5 3:58:40:3", 34:"0:48:47:4 4:64:52:1 5:67:58:1",
    35:"0:41:44:5 0:72:66:3 3:69:60:2 5:65:51:1",
    36:"0:45:42:4 0:64:59:2 2:60:48:1 3:57:46:3",
    37:"0:46:49:5 3:57:42:2", 38:"0:43:49:4 3:59:43:2",
    39:"0:40:45:5", 40:"0:45:43:4 3:62:49:1 4:64:48:1 5:65:51:1",
    41:"0:38:55:4 3:57:47:2", 42:"0:48:53:4 3:64:48:2 5:67:45:1",
    43:"0:40:57:4 3:59:46:2", 44:"0:41:60:4 3:60:49:2 5:65:48:1",
    45:"0:46:62:4 3:53:53:3", 46:"0:43:65:4 3:50:55:3",
    47:"0:45:66:4 3:52:55:3", 48:"0:45:64:4 3:55:52:3 3:62:55:3",
    49:"0:45:56:4 3:61:51:2", 50:"0:64:43:3",
    51:"0:38:73:5 1:57:55:2 3:65:59:2",
    52:"0:43:66:4 3:59:51:3 3:62:45:3",
    53:"0:46:69:5 3:65:59:2 3:69:50:2", 54:"0:41:63:5 3:60:47:2 5:64:48:1",
    55:"0:43:64:4 3:58:52:2", 56:"0:43:66:4 3:59:52:2",
    57:"0:45:68:5 3:60:54:2", 58:"0:38:68:5 3:57:46:2 4:64:53:1 5:65:56:1",
    59:"0:41:56:4 0:69:65:2 2:72:59:1 3:67:53:2",
    60:"0:46:63:5 3:57:47:2", 61:"0:43:59:5 3:59:47:2",
    62:"0:38:58:5 3:65:51:2 5:69:54:1", 63:"0:41:58:5 3:60:47:3",
    64:"0:46:55:5", 65:"0:45:50:4 3:57:42:2",
    66:"0:48:47:5 4:57:48:1 5:60:52:1",
    67:"0:41:46:5 0:65:66:3 3:64:56:1 4:60:55:2",
    68:"0:38:44:5 0:62:60:3 3:57:48:2 5:60:50:1",
    69:"0:48:42:4 0:64:57:2 2:62:47:1 3:60:49:2 5:55:41:1",
    70:"0:45:41:5 0:57:50:4", 71:"0:46:46:5", 72:"0:38:43:5",
    73:"0:43:42:5 3:59:37:2", 74:"0:38:45:5 3:57:36:3",
    76:"3:62:38:2", 78:"1:69:40:2 3:67:34:2", 79:"0:38:42:6 3:57:33:3",
    80:"0:62:37:5",
}


def events(piano_part=PIANO):
    rng = np.random.default_rng(606)
    assert len(HARP) == len(FLUTE) == 80
    for i, row in enumerate(HARP):
        chord, pattern, touch = row.split()
        assert len(pattern) == 6
        for step, string in enumerate(pattern):
            if string == ".":
                continue
            note = VOICES[chord][int(string)]
            # More damping as the ripples accelerate.
            hold = .41 if 44 <= i < 64 else (.95 if i >= 74 else .68)
            vel = int(touch) + [0,-12,-8,-3,-10,-14][step] + rng.integers(-2,3)
            time = i*1.5 + .25*step + rng.uniform(-.011,.012)
            yield "water",time,note,vel,hold
    for bar,row in piano_part.items():
        for token in row.split():
            step,note,vel,duration = token.split(":")
            step,note,vel,duration = int(step),int(note),int(vel),float(duration)
            time = (bar-1)*1.5 + .25*step + (.007 if note < 53 else .018)
            yield "piano",time,note,vel,duration*.242


def instruments(piano_part=PIANO):
    tracks = {kind:np.zeros((FRAMES,2),np.float32) for kind in ("water","piano")}
    counts = Counter()
    for kind,time,note,vel,hold in events(piano_part):
        slot = kind,note
        sample = trio.sample(kind,note,counts[slot]%2)
        counts[slot] += 1
        start = round((START+time)*SR)
        decay = .29 if kind=="water" else .21
        x = sample[:min(FRAMES-start,round((hold+7*decay)*SR))]
        t = np.arange(len(x))/SR
        env = np.minimum(1,t/.003)*np.exp(-np.maximum(0,t-hold)/decay)
        env *= np.minimum(1,(t[-1]-t)/.05)*(vel/70)**1.55
        tracks[kind][start:start+len(x)] += x * env[:,None]
    return tracks["water"],tracks["piano"]


def flute():
    raw,rate = sf.read(HERE/"water-lead.wav",always_2d=True,dtype="float32")
    assert 120*rate <= len(raw) <= 125*rate
    start = round(START*SR)
    n = FRAMES-start
    # Preserve some of the room mic, with the closer flute kept near centre.
    out = np.zeros((FRAMES,2),np.float32)
    for ch in range(2):
        out[start:,ch] = np.interp(np.arange(n)*rate/SR, np.arange(len(raw)),
                                   .33*raw[:,ch]+.67*raw[:,1])
    # Slow phrase gain. Do not bring up breaths or tails during rests.
    levels = np.sqrt(np.mean(out.reshape(-1,SR//2,2)**2,axis=(1,2)))
    smooth = np.convolve(levels,[.18,.64,.18],"same")
    gains = np.clip((.021/np.maximum(smooth,.001))**.65,.38,1.85)
    out *= np.interp(np.arange(FRAMES),(np.arange(len(gains))+.5)*SR/2,gains)[:,None]
    return out


def room(bed):
    # Overlap-add the same two-second stereo impulse as the short study.
    out = np.zeros_like(bed)
    for i in range(0,FRAMES,8*SR):
        block = np.pad(bed[i:i+8*SR],((0,2*SR),(0,0)))
        wet = piano.small_room(block)
        count = min(len(block),FRAMES-i)
        out[i:i+count] += wet[:count]
    return out


def balance(x, anchors):
    x *= np.interp(np.arange(FRAMES),[(b-1)*1.5*SR for b,_ in anchors],
                   [v for _,v in anchors])[:,None]


def premaster(piano_part=PIANO):
    harp, keys = instruments(piano_part)
    wind = flute()
    # Reference to the first eight bars of the melody, not to the loudest passage.
    section = slice(12*SR,24*SR)
    wind *= .074/trio.rms(wind[section])
    harp *= .046/trio.rms(harp[section])
    keys *= .072/trio.rms(keys[36*SR:48*SR])
    balance(wind,[(1,.88),(9,1),(17,.92),(25,.79),(33,.99),(47,.92),
                  (51,1.08),(59,.95),(67,.82),(71,.95),(77,.8)])
    balance(harp,[(1,1.22),(8,1),(24,.95),(31,.88),(42,1),(48,.84),
                  (51,.92),(59,.9),(67,.94),(75,1.13),(80,1)])
    balance(keys,[(1,.91),(23,.95),(25,1.17),(32,1.05),(35,1.14),(38,1),
                  (51,1),(59,.97),(66,1),(67,1.22),(70,1.14),(74,.91)])
    bed = harp*[1.12,.84] + keys*[.86,1.1]
    x = wind + room(bed.astype(np.float32))
    return np.tanh(x*1.27), (wind,harp,keys)


def mix():
    x, (wind,harp,keys) = premaster()
    x *= min(.091/trio.rms(x),.88/abs(x).max())
    x[-SR*3:] *= np.linspace(1,0,SR*3)[:,None]**1.4
    assert np.isfinite(x).all() and .045 < trio.rms(x) < .11
    print("Section RMS dB, flute / harp / piano / mix")
    for start,end in [(0,12),(12,36),(36,48),(48,60),(60,75),(75,87),(87,99),(99,111),(111,122)]:
        print(start,end,[round(float(20*np.log10(trio.rms(t[start*SR:end*SR]))),1)
                         for t in (wind,harp,keys,x)])
    piano.export("creek-to-sea.mp3",[x],.10)
    piano.export("creek-to-sea.ogg",[x],.21)
    cut = x[66*SR:96*SR].copy()
    cut[:SR] *= np.linspace(0,1,SR)[:,None]
    cut[-2*SR:] *= np.linspace(1,0,2*SR)[:,None]
    piano.export("theme-entry.mp3",[cut],.10)


if __name__ == "__main__":
    mix()
