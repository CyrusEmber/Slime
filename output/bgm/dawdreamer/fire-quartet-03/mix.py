"""Mix continuous MuseSounds takes. Only the percussion and measurement helpers
are reused from the first orchestration experiment."""
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path
import json
import numpy as np

HERE = Path(__file__).resolve().parent
spec = spec_from_file_location("band_tools", HERE.parent / "fire-quartet-01" / "render.py")
q = module_from_spec(spec)
spec.loader.exec_module(q)
p, echo, band, SR = q.p, q.echo, q.band, q.SR
p.HERE = HERE
SOUNDS = {
    "violin": ("Muse Strings", "104"),
    "cello": ("Muse Strings", "106"),
    "clarinet": ("Muse Woodwinds", "127"),
}


def read_audio(path):
    raw = p.ffmpeg("-i", str(path), "-ar", str(SR), "-ac", "2", "-f", "f32le", "-")
    return np.frombuffer(raw, "<f4").reshape(-1, 2).astype(float)


def take(part):
    tracks = json.loads((HERE / (part+".json")).read_text(encoding="utf-8-sig"))["newTracks"]
    instruments = [(t.get("category"), t.get("soundId")) for t in tracks
                   if t["instrumentId"] != "metronome"]
    if instruments != [SOUNDS[part]]:
        raise ValueError((part, instruments))
    audio = read_audio(HERE / (part+".wav"))
    assert len(audio) == 15*SR and np.isfinite(audio).all() and 0 < abs(audio).max() < 1
    return audio


def save(name, audio, target=-20.5):
    loudness, peak = q.measure(audio)
    gain = min(target-loudness, -2-peak)
    p.export(name, audio * 10**(gain/20))
    actual, tp = q.measure(read_audio(HERE / (name+".mp3")))
    print(name, actual, "LUFS", tp, "dBTP")
    assert abs(actual-target) < .3 and tp < -1


def balance(audio, level):
    return audio * (level / q.rms(audio))


def main():
    stems = {part: take(part) for part in SOUNDS}
    for part, audio in stems.items():
        save(part, audio, -23)
    # Keep the entire three-second MuseScore release. Align sampled parts at 160 ms.
    replies = band.REPLIES.copy()
    replies[3] = replies[7] = echo.FLICKER
    plucks = echo.strings("fire", replies)
    piano = p.room(sum(p.play(line, left=True) for line in (band.ROOTS, band.INNER, band.UPPER)))
    drums = q.percussion()
    offset = round(.16*SR)
    def pad(x):
        return np.pad(x, ((0, 15*SR+offset-len(x)), (0,0)))
    def ride(part, level, gains):
        x = stems[part]
        g = np.interp(np.arange(len(x))/SR, np.arange(8)*1.5+.75, gains)
        return np.pad(balance(x*g[:,None], level), ((offset,0),(0,0)))
    quartet = (ride("violin", .033, [1.55,1.08,1,.96,.88,.88,1,.94])
               + ride("clarinet", .020, [.87,.76,.80,.81,1.32,1.30,.84,.78])
               + ride("cello", .022, [1.50,.68,1.22,.84,1.14,1.35,.74,1.32])
               + balance(pad(plucks), .017))
    save("quartet", quartet)
    save("full", quartet + balance(pad(piano), .021) + balance(pad(drums), .009))


if __name__ == "__main__":
    main()
