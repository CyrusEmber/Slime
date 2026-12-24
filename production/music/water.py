"""Water A28 restoration recipe. Keep all paths relative to dawdreamer."""
from pathlib import Path
from .shared import Stage

LIB = Path("production/.local/instruments")
LIBRARIES = {
    "MuseScore": Path("C:/Program Files/MuseScore 4/bin/MuseScore4.exe"),
    "Harp": LIB / "Harp/Samples",
    "Piano": LIB / "Salamander",
    "VCSL": LIB / "VCSL-Marimba",
    "Peruvian": LIB / "Peruvian/PeruvianOcarina/PSPO",
    "Sampler": LIB / "DecentSampler/DecentSampler/64-bit/VST3/DecentSampler.vst3",
}


def muse_libraries(home):
    sampler = home / "AppData/Local/MuseSampler"
    config = sampler / ".config"
    instruments = home / "Muse Hub/Instruments"
    if config.is_file():
        instruments = Path(config.read_text(encoding="utf-8-sig").strip())
        if not instruments.is_absolute():
            raise ValueError(f"Invalid MuseSampler instrument directory in {config}")
    return {
        "MuseSampler": sampler / "lib/MuseSamplerCoreLib.dll",
        "Muse Strings": instruments / "Muse Strings",
        "Muse Woodwinds": instruments / "Muse Woodwinds",
    }


def muse_dependencies(name):
    pack = "Muse Woodwinds" if name in ("after_air", "breath") else "Muse Strings"
    return ("MuseScore", "MuseSampler", pack)


def folder(version):
    return f"water-ocarina-{version:02}/"


def paths(version, names, suffix=""):
    return tuple(folder(version) + name + suffix for name in names.split())


OLD = ("water-motif-02/render.py", "water-character-01/render.py", folder(2) + "A.mid") + tuple(
    folder(v) + "render.py" for v in (2, 3, 4, 5, 6, 7, 8, 9, 11, 14, 16))
CLOCK = folder(27) + "parts.py"
# Both the export and the A27 mix iterate parts.sessions() to check instruments.
SESSION_INPUTS = (CLOCK, *paths(16, "strings bass", ".musicxml"), folder(7) + "A07.musicxml")
MIX = folder(27) + "render.py"
INSTRUMENTS = folder(27) + "instruments.py"
FINISH = folder(28) + "finish.py"
PARTS = ("after_air crossing tutti underlay crest low_arc veil swell depth breath "
         "ascent air undertow foundation")
BASE = folder(27) + "A27.wav"
APPROVED = {
    folder(28) + "A28.wav": "5eec2d63b09d77052e56dcf6d25ce96e445f54a5f7ccf212398aff8380d41431",
    folder(28) + "A28.mp3": "5ffa43c56252b7fdfcef6caa3ed459be21161cdcf59ee08b78ef37e63354df32",
}
RESTORE = (BASE, *paths(27, "crossing swell", ".wav"), *APPROVED)


def stages():
    for name, score in (("cello", "16/strings"), ("descant", "12/lead")):
        script = folder(19) + "parts.py"
        yield Stage("a19-" + name, (script, "water-ocarina-" + score + ".musicxml"),
                    paths(19, name, ".wav") + paths(19, name, ".json"),
                    ("{root}/" + script, "{root}", "--only", name), muse_dependencies(name))
    for name in PARTS.split():
        yield Stage("a27-" + name, SESSION_INPUTS,
                    paths(27, name, ".wav") + paths(27, name, ".json"),
                    ("{root}/" + CLOCK, "{root}", name), muse_dependencies(name))

    yield Stage("a18-bed", OLD + paths(7, "Upper.wav") + paths(8, "upper.wav")
                + paths(16, "bass flute Upper strings", ".wav"),
                paths(18, "surface harp bass_room ensemble", ".wav"),
                ("-c", "import runpy,sys,pathlib; root=pathlib.Path(sys.argv.pop()); "
                 "runpy.run_path(str(root/'water-ocarina-16/render.py'))['mix']("
                 "stems=root/'water-ocarina-18')", "{root}"), ("Piano", "Harp"))
    yield Stage("a27-ocarina", OLD + (CLOCK, folder(27) + "takes.py", folder(18) + "takes.py",
                                    folder(7) + "A07.mid", folder(16) + "lead.mid"),
                paths(27, "Upper Peruvian", ".wav"),
                ("{root}/" + folder(27) + "takes.py",), ("Sampler", "Peruvian"))
    yield Stage("a27-samples", OLD + (CLOCK, INSTRUMENTS, folder(7) + "A07.musicxml"),
                paths(27, "dive_keys water_keys rise_keys landing_keys flow chords "
                      "harp_lead marimba last_harp", ".wav"),
                ("{root}/" + INSTRUMENTS,), ("Piano", "Harp", "VCSL"))


def recipe():
    tracks = list(stages())
    sources = tuple(name for stage in tracks for name in stage.outputs)
    code = OLD + (CLOCK, folder(18) + "render.py", MIX)
    tracks.append(Stage("a27-mix", sources + code + SESSION_INPUTS[1:], (BASE,), ("{root}/" + MIX,)))
    tracks.append(Stage("a28-finish", code + (INSTRUMENTS, FINISH, *RESTORE[:3]),
                        tuple(APPROVED), ("{root}/" + FINISH,), ("Harp",)))
    return tracks
