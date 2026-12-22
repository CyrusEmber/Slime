"""Stone and Fire. Concert pitch, 80 bars, 6/8, dotted quarter 80."""
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path
import xml.etree.ElementTree as ET

HERE = Path(__file__).resolve().parent
LIB = HERE.parent / "element-themes-01"
spec = spec_from_file_location("elements", LIB / "score.py")
elements = module_from_spec(spec)
spec.loader.exec_module(elements)
elements.HERE = HERE
R = "r:3 r:3"

# The octave changes by instrument. The pitches and beat positions of 06+C
# come from the original MIDI; the two pairs of dotted quarters are tied.
def refrain(octave):
    import sys
    sys.path.append(str(Path("production/.local/instruments/python").resolve()))
    import mido
    midi = mido.MidiFile(HERE.parent / "hook-06-answers-01" / "C.mid")
    ticks = 0
    lead = []
    for msg in midi.tracks[0]:
        ticks += msg.time
        if msg.type == "note_on" and ticks % (midi.ticks_per_beat//2) == 0:
            lead.append((ticks//(midi.ticks_per_beat//2), msg.note))
    names = {62:"D",64:"E",65:"F",67:"G",69:"A",71:"B",72:"C",74:"D"}
    lines = [
        "mf *0:1 (1:2 2:2 3:1)", "(4:3 5:3)",
        "f *6:1 (7:2 8:2 9:1)", "mf 10:3 10:3",
        "r:1 *11:1 *12:1 (13:2 14:1)", "r:1 *15:1 *16:1 (17:2 18:1)",
        "(19:2 20:1 21:1 22:1 23:1)", "24:3 24:3",
    ]
    def fill(match):
        pitch = lead[int(match[1])][1]
        return names[pitch]+str(octave+(pitch>=72))+":"
    import re
    result = [re.sub(r"(\d+):",fill,line) for line in lines]
    assert len(lead) == 25
    assert [i*6+t for i,t,k,*_ in elements.tokens(result)
            if k!="r" and (i,t) not in [(3,3),(7,3)]] == [t for t,_ in lead]
    return result


STONE = [
    # 1-8: two steps and an unexpectedly small rebound.
    R, R, "p r:3 *F3:1 *E3:1 r:1", "D3:3 r:3",
    R, "mp >D3:2 *F3:1 r:3", "(G3:3 E3:2) r:1", R,
    # 9-24: the shell rolls, the inner voice answers.
    "mf >D3:3 *F3:1 *A3:2", "(Bb3:2 A3:1) *F3:2 r:1",
    ">C3:3 *E3:1 *G3:2", "(A3:2 G3:1 F3:2) r:1",
    "mf >D3:3 *F3:1 *A3:2", "mp (C4:2 Bb3:1) *G3:2 *F3:1",
    "(E3:2 F3:1 G3:2 E3:1)", "D3:4 r:2",
    "mf >F3:3 *A3:1 *C4:2", "(D4:2 C4:1 A3:3)",
    "(G3:1 A3:1 Bb3:1) *D4:2 *C4:1", "A3:4 r:2",
    "mp >D3:3 *F3:1 *A3:2", "(Bb3:2 G3:1 F3:2) r:1",
    "(E3:2 G3:1) *C#3:2 r:1", "p D3:3 r:3",
    # 25-40: lighter piano above a slowly moving bass.
    R, R, "p r:3 (A3:2 F3:1", "E3:3) r:3",
    R, "r:3 *D3:1 *E3:1 *F3:1", "(G3:3 Bb3:2 A3:1)", "E3:3 r:3",
    "mp (F3:2 G3:1 A3:3)", "(G3:2 F3:1 D3:2) r:1",
    R, "r:3 (C3:1 E3:1 G3:1)",
    "(A3:2 C4:1 Bb3:2 G3:1)", "(F3:3 D3:2) r:1",
    "p *C3:2 r:1 *G3:2 r:1", "A3:4 r:2",
    # 41-50: paired blows gather into a single roll.
    "mp >D3:2 r:1 *D3:1 *F3:2", ">C3:2 r:1 *E3:1 *G3:2",
    ">F3:2 r:1 *F3:1 *A3:2", "mf (Bb3:2 A3:1 G3:2 F3:1)",
    ">D3:2 *F3:1 >G3:2 *A3:1", ">E3:2 *G3:1 >A3:2 *Bb3:1",
    "(F3:1 G3:1 A3:1) >C4:2 Bb3:1", "A3:4 r:2",
    "mp >E3:2 *G3:1 C#3:2 r:1", R,
    *refrain(3),
    # 59-66: carry the weight into a broad rising answer.
    "r:2 (F3:1 A3:2 C4:1)", "f (D4:3 C4:2 Bb3:1)",
    "mf (A3:2 G3:1 F3:2 D3:1)", "G3:4 r:2",
    "(Bb3:2 A3:1 G3:2 F3:1)", "(A3:3 F3:2 D3:1)",
    "mp (E3:2 F3:1 G3:2 E3:1)", "A3:3 r:3",
    # 67-80: one last roll, and a soft landing.
    R, R, "p r:3 (C4:2 A3:1", "F3:3) r:3",
    "mp >D3:3 *F3:1 *A3:2", "(Bb3:2 A3:1) *F3:2 r:1",
    "(E3:2 F3:1 G3:1 F3:1 E3:1)", "p D3:4 r:2",
    R, "r:3 *F3:1 *E3:1 r:1", "D3:3 r:3", R,
    "pp *D3:2 r:1 *D3:1 r:2", R,
]

FIRE = [
    # 1-8: stray sparks.
    R, "p r:2 *A4:1 r:2 *A4:1", R, "r:3 (*E5:1 F5:1 E5:1)",
    R, "mp r:2 *A4:1 *C5:1 *A4:1 r:1", "(*G4:1 A4:1 Bb4:1) *E5:2 r:1",
    "r:4 *E4:1 *F4:1",
    # 9-24: a repeated note kicks the line upwards.
    "mf >A4:2 *A4:1 (C5:1 D5:1 E5:1)", "(F5:2 E5:1) *C5:2 *A4:1",
    ">G4:2 *G4:1 (Bb4:1 C5:1 D5:1)", "(E5:2 C#5:1) *A4:1 r:2",
    "mp >A4:2 *A4:1 (C5:1 D5:1 E5:1)", "(G5:2 F5:1) *D5:2 *Bb4:1",
    "(*A4:1 G4:1 F4:1) (E4:1 F4:1 G4:1)", "A4:3 r:2 *C5:1",
    "mf >F5:2 *F5:1 (A5:2 G5:1)", "(F5:1 E5:1 D5:1) *C5:2 *A4:1",
    ">Bb4:2 *D5:1 (G5:2 F5:1)", "(E5:2 C5:1) *G4:1 r:2",
    ">A4:2 *A4:1 (C5:1 D5:1 E5:1)", "(F5:2 E5:1 D5:2 Bb4:1)",
    "(A4:1 Bb4:1 A4:1) >C#5:2 E5:1", "mp D5:4 r:2",
    # 25-40: the flame folds in. Bowed phrases over piano and plucks.
    "p (A4:3 G4:2 F4:1)", "E4:4 r:2", R, R,
    "mp (C5:3 A4:2 G4:1)", "(F4:2 G4:1 A4:2) r:1",
    R, "p r:3 (E4:1 F4:1 G4:1)",
    "(Bb4:3 A4:2 G4:1)", "(F4:2 A4:1 C5:2) r:1",
    "mp (D5:2 E5:1 F5:2 A5:1)", "(G5:3 E5:2) r:1",
    "r:2 *A4:1 (C5:2 A4:1)", "r:2 *Bb4:1 (D5:2 Bb4:1)",
    "(*C5:1 Bb4:1 A4:1) (G4:1 F4:1 E4:1)", "p D4:3 r:3",
    # 41-50: compressed answer times and a break before the leap.
    "mp *A4:1 r:1 *A4:1 >D5:2 C5:1", "*Bb4:1 r:1 *Bb4:1 >D5:2 F5:1",
    "*C5:1 *C5:1 *E5:1 (G5:2 E5:1)", "mf *D5:1 *D5:1 *F5:1 (A5:2 F5:1)",
    "(*G5:1 F5:1 E5:1) *D5:1 *Bb4:1 *G4:1",
    "(*A4:1 C5:1 E5:1) *A5:1 *G5:1 *E5:1",
    "(D5:1 F5:1 A5:1) >Bb5:2 A5:1", "(G5:1 F5:1 E5:1) *C#5:2 >E5:1",
    ">A5:3 *A4:1 r:2", R,
    *refrain(5),
    # 59-66: release the sparks in the violin's high register.
    "r:2 *A5:1 (G5:1 E5:1 C5:1)", "f >F5:2 *F5:1 (A5:1 Bb5:1 C6:1)",
    "mf (D6:2 C6:1) *A5:2 *F5:1", "(G5:2 E5:1) *C5:1 r:2",
    ">A4:2 *A4:1 (C5:1 D5:1 E5:1)", "(F5:2 E5:1 D5:2 Bb4:1)",
    "(A4:1 G4:1 F4:1) (E4:1 F4:1 G4:1)", "A4:4 r:2",
    # 67-80: hot core, last cinders.
    R, R, "mp (A4:2 G4:1 F4:2 E4:1)", "D4:4 r:2",
    "mp >A4:2 *A4:1 (C5:1 D5:1 E5:1)", "(F5:2 E5:1) *C5:2 *A4:1",
    "(G4:2 F4:1 E4:2 C#4:1)", "p D4:4 r:2",
    "r:2 *A4:1 r:2 *A4:1", R, "r:3 (E5:1 F5:1 E5:1)",
    "pp D5:4 r:2", R, R,
]


def write(label, title, bars):
    assert len(bars) == 80
    elements.write_score(label, (*elements.PARTS[label][:3], bars))
    path = HERE / (label+".musicxml")
    xml = ET.parse(path)
    xml.find("movement-title").text = "Slime | "+title
    for bar in (54,58):
        for note, kind in zip(xml.findall(".//measure")[bar-1].findall("note"),
                              ["start","stop"],strict=True):
            note.insert(2,ET.Element("tie",type=kind))
            ET.SubElement(ET.SubElement(note,"notations"),"tied",type=kind)
    xml.write(path,encoding="utf-8",xml_declaration=True)


if __name__ == "__main__":
    write("stone","岩壳下的心跳",STONE)
    write("fire","星火追风",FIRE)
