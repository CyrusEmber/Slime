"""Starfire 04. Concert pitches. Each colon-free note defaults to an eighth.
Digits after / count eighths. * detached, > accent, parentheses mark slurs.
Each group is eight measures: harmony, violin, clarinet and cello."""
import re
import runpy
from pathlib import Path
import xml.etree.ElementTree as ET

HERE = Path(__file__).resolve().parent
old = runpy.run_path(str(HERE.parent / "fire-quartet-03/score.py"))
writer = old["elements"]
writer.HERE = HERE
S = "*A4 *C5 A5/2 *G5 *E5"
A = "d f f d g c a d"
B = "f c g d f c e a"
THEME = "d g d f d g a d"
score = []


def block(first, harmony, violin, clarinet, cello):
    assert len(score)*8+1 == first
    group = [harmony.split()]
    for line in (violin, clarinet, cello):
        group.append([s.strip() for s in line.split("|")])
    assert all(len(row) == 8 for row in group), first
    score.append(group)


# A stray ember. Leave the first gesture completely alone.
block(1, "d d f a d g a a",
    "-|-|-|p r/3 *E5 *F5 *E5|-|r/3 (B4 D5 G5)|*E5/2 r/4|r/4 *E4 *G4",
    "mp *A4 *C5 r/4|r/2 *A4 (C5/2 A4)|p (F4/3 G4 A4/2)|E4/3 r/3|"
    "mp *A4 *C5 A5/2 r/2|(G5/2 D5) r/3|(E5/2 C5 A4/2) r|r/3 r/3",
    "-|-|p F3/3 r/3|-|*D3/2 r *A2 r/2|G2/3 r/3|A2/3 r/3|r/3 *E3 r/2")

# The accepted eight-bar performance is quoted verbatim, including written Bb part.
score.append([A.split(), *[old["PARTS"][k][-1] for k in ("violin","clarinet","cello")]])

block(17, "d f g c f g a d",
    f"mp {S}|(F5/2 E5) *D5 r/2|*G4 *B4 G5/2 *F5 *D5|(E5/3 C5/2) r|"
    "r/3 (A4 C5 F5)|(D5/2 B4) r/3|mf *A4 *C5 (E5/2 G5 E5)|D5/4 r/2",
    "p F4/3 r/3|r/3 (A4 C5 D5)|B4/3 r/3|r/3 (G4 A4 C5)|"
    "mf (C5/2 A4 F4/2) r|*G4 *B4 D5/2 *C5 *B4|mp (A4/3 G4/2) r|F4/3 r/3",
    "mp D3/2 r *A2 r *C3|F3/2 r *C3 r/2|G2/2 r *D3 r *G3|C3/3 G2/2 r|"
    "(F3/3 C3/2) r|G2/2 r D3/2 r|*A2 *E3 r *A3 r *E3|D3/3 r/3")

# Trade the lead and let the violin spring out of the reed's last note.
block(25, A,
    "p r/3 (F4 A4/2)|*C5/2 r/4|r/3 (A4 C5/2)|D5/3 r/3|"
    "mf (D5 E5 F5) (A5/2 G5)|(F5/2 E5 C5/2 B4)|*A4 *C5 A5/2 *G5 *E5|(F5/2 E5 D5/3)",
    f"mf {S}|(F5/3 E5 D5 C5)|{S}|mp (F5/2 E5 D5/3)|"
    "r/3 B4/2 r|G4/2 r E4/2 r|r (G4/2 D5/2) r|A4/2 r F4/3",
    "mf >D3/2 r *A2 r *C3|F3/3 C3/2 r|F3/2 r *C3 r *A2|D3/3 A2/2 r|"
    "G2/2 r *D3 *G3 r|C3/2 r *G2 r *C3|A2/3 E3/2 r|D3/2 r D3/3")

block(33, "f c g d e f g a",
    "mf *C5 *F5 A5/2 *G5 *F5|(E5/2 D5 C5/2) r|*B4 *D5 G5/2 *F5 *D5|"
    "(A5/3 F5 E5 D5)|mp (G5/2 E5) r/2 *B4|(C5/2 A4 F4/2) r|(G4 A4 B4) D5/2 r|p C5/3 r/3",
    "p A4/3 r/3|r/3 *E4 *G4 *C5|G4/3 r/3|F4/3 r/3|"
    "mp r/3 (G4 B4 E5)|A4/3 r/3|(B4/3 G4/2) r|p (A4/3 E4/2) r",
    "mf >F2/2 r *C3 r *F3|C3/2 r *G2 r *C3|>G2/2 r *D3 r *G3|D3/3 *A2 r/2|"
    "mp E3/3 B2/2 r|F3/3 C3/2 r|G2/4 r/2|p A2/3 r/3")

# B: the upward third in the spark becomes a long, unhurried cello line.
block(41, B,
    "-|-|pp D5/4 r/2|-|A4/3 r/3|-|r/3 (G4 B4/2)|E5/3 r/3",
    "-|p r/3 (G4/2 E4)|-|(F4/2 E4 D4/2) r|-|r/3 (E4 G4/2)|B4/3 r/3|-",
    "mp (A3/2 C4 F4/3)|(E4/3 D4 C4/2)|(B3/2 D4 G3/2 A3)|F3/4 r/2|"
    "(A3/2 C4 F4/2 G4)|(E4/3 C4/2 G3)|(B3 C4 D4 E4/2 B3)|A3/5 r")
block(49, "f c g d e f g a",
    "pp C5/3 r/3|-|(B4/3 G4/2) r|-|p r/3 (B4 C5 E5)|(F5/3 C5/2) r|D5/4 r/2|-",
    "mp (A4/2 C5 F5/3)|(E5/3 D5 C5/2)|(B4/2 D5 G4/2 A4)|F4/4 r/2|"
    "(G4 B4 D5 E5/2 B4)|(C5/2 A4 F4/3)|(G4/2 A4 B4/2 D5)|C5/5 r",
    "p F3/3 C3/2 r|C3/4 r/2|G2/3 D3/2 r|(D3 F3 A3 D4/3)|"
    "E3/3 r/3|(F3/2 A3 C4/3)|B3/3 G3/3|A3/3 E3/2 r")
block(57, "d c g d f e a a",
    "mp (A4/2 C5 F5/3)|(E5/3 G5/2 E5)|(D5/2 B4 G4/2 A4)|F4/5 r|"
    "p (A4 C5 F5) A5/2 r|(G5/2 E5 B4/2) r|E5/3 r/3|r/4 *E4 *G4",
    "p F4/3 r/3|r/3 G4/2 r|r/3 B4/2 r|r/3 (D4 E4 F4)|"
    "C5/3 r/3|B4/3 r/3|mp *A4 *C5 r/4|r/3 *A4 r/2",
    "mp (D3/3 A3/2 F3)|C3/3 E3/2 r|(G3/2 A3 B3/3)|(A3/2 F3 D3/3)|"
    "F3/4 r/2|E3/3 B2/2 r|*A2/2 r *E3 r/2|*A2 r *E3 >A3/2 r")

# Return: answer the original syncopation in the clarinet rather than doubling it.
block(65, A,
    f"mf {S}|(F5/3 E5 D5 C5)|{S}|mp (F5/2 E5 D5/3)|"
    "r/3 (B4 D5 F5)|E5/2 r G4/2 r|mf *A4 *C5 A5/2 *G5 *E5|(F5/2 E5 D5/3)",
    "mp r/3 (F4 A4/2)|C5/2 r *A4 *G4 *F4|r/3 *A4 *C5 r|F4/2 r A4/2 r|"
    "mf (D5 E5 F5) (A5/2 G5)|(F5/2 E5 C5/2 B4)|mp r (G4/2 C5/2) r|A4/3 F4/2 r",
    "mf *D3/2 r *A2 r *C3|F3/3 C3/2 r|*F3/2 r *C3 r *F3|D3/2 *A2 D3/2 r|"
    "G2/2 r D3/2 r|C3/2 r G2/2 r|A2/3 E3/2 r|D3/2 r D3/3")
block(73, "c g d a f c g a",
    "mp (E5/2 G5) *C6/2 r|(B5/2 A5 G5/2) r|D5/2 r *A4 *C5 r|(E5/3 C5/2) r|"
    "mf *A4 *C5 A5/2 *G5 *E5|(G5/2 E5) *C5/2 r|r/3 (G4 B4 D5)|E5/4 r/2",
    "p C5/3 r/3|B4/2 r G4/2 r|mf *A4 *C5 A5/2 *G5 *E5|(E5/2 C5 A4/3)|"
    "mp A4/2 r C5/2 r|G4/2 r E4/2 r|(B4/2 A4 G4/2) r|r/3 *A4 *C5 *E5",
    "mp C3/3 G2/2 r|G2/2 r *D3 r *G3|D3/3 F3/2 r|A2/3 E3/2 r|"
    "F2/2 r *C3 r *F3|C3/2 r *G2 r *C3|G2/2 r *D3 *G3 r|A2/3 *E3 *A3 r")

# Compress the exchanges, hint at the two halves of slime, then break off.
block(81, "d d g g c c f a",
    "mp *A4 *C5 r/4|r/3 *A5 *G5 *E5|*G4 *B4 r/4|r/3 *G5 *F5 *D5|"
    "mf *C5 *E5 G5/2 r/2|r/2 *E5 (D5/2 C5)|*A4 *C5 (F5/2 E5 D5)|C5/3 *A4 r/2",
    "mp r/3 *F4 *A4 r|*D4 *A4 r/4|r/3 *G4 *B4 r|*G4 *D5 r/4|"
    "r/3 *E4 *G4 *C5|*C5 *A4 r G4/2 r|A4/2 r C5/2 r|r/3 (E4 G4 A4)",
    "mp *D3 r/2 *A2 r/2|*D3 r *F3 *A3 r/2|*G2 r/2 *D3 r/2|*G2 r *D3 *G3 r/2|"
    "C3/2 r *G2 r *C3|E3/3 C3/2 r|F3/3 C3/2 r|A2/4 r/2")
block(89, "d g f c e f g a",
    "mp (D5 A5/2) r/3|r/3 (B4 G4/2)|*A4 *C5 A5/2 r/2|(G5 E5 C5) r/3|"
    "mf *B4 *B4 (E5/2 D5 B4)|*C5 *C5 (F5/2 E5 C5)|*D5 *D5 (G5/2 F5 D5)|>A5/3 *A4 r/2",
    "mp r/3 (C5/2 A4)|B4/3 r/3|r/3 (C5/2 A4)|E4/3 r/3|"
    "r/3 *G4 *B4 r|r/3 *A4 *C5 r|r/3 *B4 *D5 r|E5/3 r/3",
    "mf >D3/2 r *A2 r *C3|G2/2 r *D3 r *G3|F2/2 r *C3 r *F3|C3/2 r *G2 r *C3|"
    "*E3 *B2 r *G3 r *E3|*F3 *C3 r *A3 r *F3|*G2 *D3 r *B3 r *G3|>A2/3 r/3")
block(97, "d f c g d a a a",
    "p F5/3 r/3|-|E5/3 r/3|-|pp A4/3 r/3|-|-|-",
    "p r F4 G4 A4/2 F4|C5/3 r/3|r G4 A4 B4/2 G4|D5/3 r/3|"
    "pp (A4/2 C5) r/3|E4/3 r/3|-|-",
    "p D3/3 r/3|F3/3 r/3|C3/3 r/3|G2/3 r/3|D3/5 r|A2/4 r/2|pp *A2 r/2 r/3|-")

# Two flights. First keep the opening six notes intact. The second time
# A-C-A leaps through the octave and the clarinet finishes the downward line.
block(105, THEME,
    "mf *D5 A5/2 (C6/2 A5)|(B5/3 G5/3)|*D5 A5/2 (D6/2 C6)|A5/4 r/2|"
    "r *F5 *G5 (A5/2 F5)|r *G5 *A5 (B5/2 G5)|(C6/2 A5 G5) (F5 E5)|D5/5 r",
    "mp F4/3 r/3|D4/3 r/3|A4/3 r/3|r/3 *C5 *A4 *F4|"
    "D4/3 r/3|G4/3 r/3|E4/3 r/3|r/3 *A4 *C5 r",
    "mf D3/3 A2/2 r|G2/3 D3/2 r|D3/3 A2/2 r|(F2/3 C3/3)|"
    ">D3/2 r *A2 r *C3|>G2/2 r *D3 r *G3|A2/3 E3/3|D3/4 r/2")
block(113, THEME,
    "mf *D4 *A4 C5/2 *A5 r|(B5/2 A5 G5/2 D5)|*D5 A5/2 (D6/2 C6)|"
    f"{S}|r *F5 *G5 A5/2 *F5|r *G5 *A5 B5/2 *G5|"
    "(C6/2 A5 G5) r/2|D5/4 r/2",
    "mf r/4 *A4 *C5|D5/3 B4/2 r|F4/3 r/3|C5/3 r/3|"
    "r/3 *A4 *F4 r|r/3 *B4 *G4 r|E5/2 r/2 (F5 E5)|D5/3 A4/2 r",
    "mf >D3/2 r *A2 r *C3|>G2/2 r *D3 r *G3|D3/2 *F3 A3/2 r|F2/2 r *C3 r *F3|"
    "*D3 r *F3 *A3 r *F3|*G2 r *D3 *G3 r *D3|>A2/2 r (E3/2 C3)|>D3/3 r/3")

block(121, A,
    f"mp {S}|(F5/3 E5 D5 C5)|r/3 (A4 C5/2)|F4/3 r/3|"
    "mp (D5 E5 F5) (A5/2 G5)|(F5/2 E5 C5/2 B4)|*A4 *C5 A5/2 r/2|(F5/2 E5 D5/3)",
    "p r/3 (F4 A4/2)|C5/3 r/3|mp *A4 *C5 A5/2 *G5 *E5|(F5/2 E5 D5/3)|"
    "r/3 B4/2 r|G4/2 r E4/2 r|r/3 (E5/2 C5)|A4/3 F4/2 r",
    "mp D3/2 r A2/2 r|F3/3 C3/2 r|F3/2 r *C3 r/2|D3/3 A2/2 r|"
    "G2/2 r D3/2 r|C3/2 r G2/2 r|A2/3 E3/2 r|D3/5 r")
block(129, "f c g d f c a d",
    "p (A4/2 C5 F5/3)|(E5/3 C5/2) r|r/3 (B4 D5/2)|A4/3 r/3|"
    "p *A4 *C5 (F5/2 E5 C5)|G4/3 r/3|r/3 *E5 *F5 *E5|D5/5 r",
    "p C5/3 r/3|r/3 (G4/2 E4)|(B4/2 D5 G4/2 A4)|F4/4 r/2|"
    "A4/3 r/3|(E4/2 G4 C5/2) r|A4/2 r/4|F4/3 r/3",
    "mp (A3/2 C4 F4/3)|(E4/3 D4 C4/2)|G3/3 B3/2 r|D3/5 r|"
    "p F3/3 r/3|C3/3 r/3|A2/4 r/2|D3/5 r")
block(137, "d f d a d g d d",
    "pp *A4 *C5 r/4|-|-|r/3 *E5 r/2|A4/3 r/3|-|-|-",
    "p r/3 (F4 A4/2)|C5/3 r/3|*A4 *C5 r/4|E4/3 r/3|"
    "pp r/3 *A4 r/2|G4/2 r/4|(F4/2 E4 D4/3)|-",
    "p D3/3 r/3|F3/3 r/3|-|A2/3 r/3|pp D3/3 r/3|-|D3/5 r|-")

def expand(bar, transpose=False):
    if bar == "-":
        return "r:3 r:3"
    def note(m):
        key, n = m.groups()
        if transpose and key != "r":
            i = "CDEFGAB".index(key[0])
            key = ("D","E","F#","G","A","B","C#")[i] + str(int(key[1])+(i==6))
        return key+":"+(n or "1")
    return re.sub(r"([A-G][2-6]|r)(?:/(\d))?", note, bar)


def write():
    assert len(score) == 18
    for j, label in enumerate(("violin", "clarinet", "cello"), 1):
        name, program, clef, _ = old["PARTS"][label]
        bars = []
        for k, group in enumerate(score):
            for raw in group[j]:
                bar = raw if k == 1 else expand(raw, label == "clarinet")
                try:
                    list(writer.tokens([bar]))
                except (AssertionError, ValueError):
                    raise ValueError((label, len(bars)+1, bar))
                for _, _, key, *_ in writer.tokens([bar]):
                    if key != "r":
                        assert int(key[-1]) in {"cello": (2,3,4), "clarinet": (4,5), "violin": (4,5,6)}[label]
                bars.append(bar)
        assert bars[8:16] == old["PARTS"][label][-1]
        writer.write_score(label, (name, program, clef, bars))
        path = HERE/(label+".musicxml")
        doc = ET.parse(path)
        doc.find("movement-title").text = "Slime | 星火追风 04"
        attrs = doc.find(".//attributes")
        attrs.find("key/fifths").text = "0"
        if label == "clarinet":
            attrs.find("key/fifths").text = "2"
            shift = ET.SubElement(attrs, "transpose")
            ET.SubElement(shift, "diatonic").text = "-1"
            ET.SubElement(shift, "chromatic").text = "-2"
        for measure in doc.findall(".//measure"):
            assert sum(int(d.text) for d in measure.findall("note/duration")) == 6
        doc.write(path, encoding="utf-8", xml_declaration=True)


if __name__ == "__main__":
    write()
