"""Two short A/B auditions only. Keep the accepted and work-in-progress masters intact."""
import json
from pathlib import Path
import runpy
import sys
import xml.etree.ElementTree as ET
import numpy as np

HERE = Path(__file__).resolve().parent
v = runpy.run_path(str(HERE.parent/"fire-14/mix.py"))
p, q, SR, BAR, START, read = (v[k] for k in ("p","q","SR","BAR","START","read"))
p.HERE = HERE


def pair(name, a, b):
    assert a.shape == b.shape == (12*SR, 2)
    clips = []
    for clip in (a.copy(), b.copy()):
        clip[:2400] *= np.linspace(0,1,2400)[:,None]
        clip[-7200:] *= np.linspace(1,0,7200)[:,None]
        clips.append(clip*10**((-21-q.measure(clip)[0])/20))
    p.export(name+"-B", clips[1])
    p.export(name+"-AB", np.concatenate(clips))
    x = read(HERE/(name+"-AB.mp3"))
    assert x.shape == (24*SR, 2)
    stats = np.array([q.measure(c) for c in np.split(x,2)])
    print(name, stats)
    assert np.ptp(stats[:,0]) < .25 and stats[:,1].max() < -1
    assert np.corrcoef(x[12*SR:].ravel(),read(HERE/(name+"-B.mp3")).ravel())[0,1] > .999


def score():
    tree = ET.parse(HERE.parent/"fire-12/clarinet.musicxml")
    tree.find("movement-title").text = "Starfire | Landing"
    part = tree.find("part")
    # Include the whole closing tutti as a lead-in to the eight-bar coda.
    attrs = part[0].find("attributes")
    tempo = part[0].find("direction")
    for bar in list(part)[:68]:
        part.remove(bar)
    part[0].insert(0, attrs)
    part[0].insert(1, tempo)
    # Concert pitches, durations in eighths. The two staccato pickups stop
    # before the expected high A. Recall them more softly four bars later.
    melody = [
        ("mp", "A.1 C.1 r1 A3"),
        (None, "(G2 F1 E3)"),
        ("p", "(F2 A1 C3)"),
        (None, "(C2 G1 E2) r1"),
        ("p", "A.1 C.1 r4"),
        ("pp", "(G2 F1 E3)"),
        (None, "D3 r3"),
        (None, "r3 r3"),
    ]
    for i,bar in enumerate(part):
        bar.set("number",str(i+1))
        if i < 4:
            continue
        for child in list(bar):
            bar.remove(child)
        dynamic, line = melody[i-4]
        if dynamic:
            kind = ET.SubElement(ET.SubElement(bar,"direction"),"direction-type")
            ET.SubElement(ET.SubElement(kind,"dynamics"),dynamic)
        for token in line.split():
            name = token.strip("()")
            key, n = name[0], int(name[-1])
            note = ET.SubElement(bar,"note")
            if key == "r":
                ET.SubElement(note,"rest")
            else:
                pitch = ET.SubElement(note,"pitch")
                ET.SubElement(pitch,"step").text = {"C":"D","D":"E","E":"F","F":"G","G":"A","A":"B"}[key]
                ET.SubElement(pitch,"alter").text = "1" if key=="E" else "0"
                ET.SubElement(pitch,"octave").text = "5" if key=="C" else "4"
            ET.SubElement(note,"duration").text = str(n)
            ET.SubElement(note,"type").text = {1:"eighth",2:"quarter",3:"quarter",4:"half"}[n]
            if n==3:
                ET.SubElement(note,"dot")
            if "." in token:
                ET.SubElement(ET.SubElement(ET.SubElement(note,"notations"),"articulations"),"staccato")
            if "(" in token or ")" in token:
                ET.SubElement(ET.SubElement(note,"notations"),"slur",number="1",type="start" if "(" in token else "stop")
    assert len(part) == 12 and all(sum(int(d.text) for d in b.findall("note/duration"))==6 for b in part)
    tree.write(HERE/"landing.musicxml", encoding="utf-8", xml_declaration=True)


def landing():
    tracks = json.loads((HERE/"landing.json").read_text(encoding="utf-8-sig"))["newTracks"]
    assert [(x["category"],x["soundId"]) for x in tracks if x["instrumentId"]!="metronome"] == [
        ("Muse Woodwinds","127")]
    take = read(HERE/"landing.wav")
    assert take.shape == (21*SR,2) and 0 < abs(take).max() < 1
    # The same four-bar lead-in and complete eight-bar phrase on both sides.
    previous = read(v["HERE"]/"clarinet-main.wav")[68*BAR:]
    a = read(v["HERE"]/"fire-14.flac")[-8*BAR:].astype(float)
    levels = np.array(v["prev"]["LEVELS"]["clarinet"][-12:], dtype=float)
    levels[4] *= .96
    def balance(x, targets):
        rms = x[:12*BAR].reshape(12,-1).std(axis=1)
        gains = np.clip(targets*.001/np.maximum(.001,rms),.15,6)
        anchors = np.column_stack((np.arange(12)+.25,np.arange(12)+.75)).ravel()
        offset = 4*BAR-START
        t = np.arange(8*BAR)/SR
        envelope = np.interp((np.arange(8*BAR)+offset)/BAR,anchors,np.repeat(gains,2))
        envelope *= np.interp(t,[0,.45,2.8],[.867,.84,1])
        envelope[-SR:] *= np.linspace(1,0,SR)
        return x[offset:offset+8*BAR]*envelope[:,None]
    old = balance(previous, levels)
    fresh = balance(take, np.array([17,18,18,18,27,24,23,20,15,14,13,0]))
    # Starfire 14 measured -24.56 LUFS before the album gain to -19.50.
    scale = 10**(5.06/20)
    b = a + (fresh-old)*scale
    assert b[-SR//4:].std() < .001
    assert abs((b-fresh*scale)-(a-old*scale)).max() < 1e-7
    # Verify that the first answer settles to concert A4, not the old A5.
    window = take[4*BAR+SR:4*BAR+SR+SR//4].mean(axis=1)
    spectrum = abs(np.fft.rfft(window*np.hanning(len(window)), SR))
    print("A4 fundamental", 420+np.argmax(spectrum[420:460]))
    assert spectrum[430:450].max() > 2*spectrum[860:900].max()
    return a, b


if __name__ == "__main__" and sys.argv[1] == "second":
    pair("02-landing", *landing())
elif __name__ == "__main__" and sys.argv[1] == "first":
    score()
    region = slice(48*SR,60*SR)
    pair("01-flow", read(v["HERE"]/"fire-14.flac")[region],
         read(HERE.parent/"fire-13/fire-13.mp3")[region])
