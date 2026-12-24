"""Compare four clarinet renderers with the unchanged Fire 15/16 score."""
import json
from pathlib import Path
import runpy
import subprocess
import xml.etree.ElementTree as ET
import mido
import numpy as np

HERE = Path(__file__).resolve().parent
SCORE = HERE.parent/"fire-15/clarinet.musicxml"
LIB = Path("production/.local/instruments/FireClarinet01").resolve()
ENGINE = LIB/"sfizz/bin/Release/sfizz_render.exe"
PRESETS = {
    "B-VSCO": LIB/"SFZ/Clarinet-KS.sfz",
    "C-Sonatina": LIB/"master/Sonatina Symphonic Orchestra/Woodwinds - Notation/Clarinet Solo KS.sfz",
}
album = runpy.run_path(str(HERE.parent/"fire-13/mix.py"))
p,q,sr,read = (album["p"],album["q"],album["SR"],album["study"]["read_audio"])
p.HERE = HERE
N = sr*12


def notes():
    tick = 0
    rows = []
    for bar in ET.parse(SCORE).findall(".//measure")[:8]:
        for n in bar.findall("note"):
            d = int(n.findtext("duration")) * 120
            if n.find("pitch") is not None:
                key = (int(n.findtext("pitch/octave"))+1)*12 + "C D EF G A B".index(
                    n.findtext("pitch/step")) + int(n.findtext("pitch/alter","0")) - 2
                rows.append((tick,key,n.find(".//staccato") is not None,d))
            tick += d
    assert tick == 11520
    return rows


def render(name,preset):
    data = mido.MidiFile(HERE/"basic.mid")
    assert data.ticks_per_beat==480
    events = []
    tick = 0
    sequence = notes()
    count = 0
    lead = 240
    for msg in mido.merge_tracks(data.tracks):
        tick += msg.time
        if tick>=11520:
            break
        if msg.type=="set_tempo":
            assert msg.tempo==500000
        if msg.type not in ("note_on","note_off"):
            continue
        if msg.type=="note_on" and msg.velocity:
            onset,key,short,duration = sequence[count]
            assert (tick,msg.note)==(onset,key)
            # The keyswitches select the library's own sustain or staccato patch.
            switch = (37 if name=="B-VSCO" else 39) if short else 36
            events += [(lead+tick-12,mido.Message("note_on",note=switch,velocity=80)),
                       (lead+tick-5,mido.Message("note_off",note=switch)),
                       (lead+tick,msg)]
            count += 1
        else:
            assert msg.note==key and tick-onset==(duration//2 if short else duration)-1
            events.append((lead+tick,mido.Message("note_off",note=msg.note,velocity=0)))
    assert count==len(sequence)==29
    out = mido.MidiFile(type=0,ticks_per_beat=480)
    track = out.add_track()
    track.append(mido.MetaMessage("set_tempo",tempo=500000))
    last = 0
    for at,msg in sorted(events,key=lambda pair:pair[0]):
        track.append(msg.copy(time=at-last))
        last = at
    track.append(mido.Message("control_change",control=123,value=0,time=lead+11520+960-last))
    track.append(mido.MetaMessage("end_of_track",time=0))
    out.save(HERE/(name+".mid"))
    wav = HERE/(name+".wav")
    subprocess.run([ENGINE,"--sfz",preset,"--midi",HERE/(name+".mid"),"--wav",wav,
                    "--samplerate",str(sr),"--blocksize","32","--use-eot"],
                   check=True,timeout=15,creationflags=getattr(subprocess,"CREATE_NO_WINDOW",0))
    return read(wav)[sr//4:sr//4+N].astype(float)


def main():
    assert json.loads(SCORE.with_suffix(".json").read_text(encoding="utf-8-sig"))["newTracks"][0]["soundId"]=="127"
    assert json.loads((HERE/"basic-wav.json").read_text(encoding="utf-8-sig"))["newTracks"][0]["name"]=="MS Basic"
    tracks = {"A-Muse":read(SCORE.with_suffix(".wav"))[:N].astype(float)}
    for name,path in PRESETS.items():
        tracks[name] = render(name,path)
    tracks["D-Basic"] = read(HERE/"basic.wav")[:N].astype(float)
    stats = []
    for name,x in tracks.items():
        print(name,x.shape,abs(x).max(),x.reshape(8,-1).std(1).round(5))
        assert x.shape==(N,2) and np.isfinite(x).all() and abs(x).max()<1
        x[-4800:] *= np.linspace(1,0,4800)[:,None]
        stats.append(q.measure(x))
    target = min(-21,min(l-t for l,t in stats)-2)
    for (name,x),(l,t) in zip(tracks.items(),stats,strict=True):
        x *= 10**((target-l)/20)
        p.export(name,x)
    label = "clarinet-ABCD"
    whole = np.concatenate(list(tracks.values()))
    p.export(label,whole)
    p.ffmpeg("-y","-f","f32le","-ar",str(sr),"-ac","2","-i","-","-c:a","flac","-sample_fmt","s32",
             str(HERE/(label+".flac")),data=whole.astype("<f4").tobytes())
    for suffix in [".mp3",".flac"]:
        audio = read(HERE/(label+suffix))
        assert audio.shape==(4*N,2)
        levels = np.array([q.measure(x) for x in np.split(audio,4)])
        print(suffix,levels)
        assert np.ptp(levels[:,0])<.25 and levels[:,1].max() < -1


if __name__=="__main__":
    main()
