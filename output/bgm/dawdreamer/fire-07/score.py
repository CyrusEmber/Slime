"""Starfire 07. Retain the two themes, leave space around the lead."""
from pathlib import Path
import runpy
import xml.etree.ElementTree as ET

HERE = Path(__file__).resolve().parent
v6 = runpy.run_path(str(HERE.parent / "fire-06/score.py"))
base = v6["base"]
writer = base["writer"]
writer.HERE = HERE
groups = v6["prev"]["score"]
violin = [s for g in groups for s in g[1]]
reed = [s for g in groups for s in g[2]]
cello = v6["first"].copy()
low = ["-"]*144
alto = ["-"]*144


def phrase(part, start, bars):
    notes = bars.split("|")
    part[start-1:start-1+len(notes)] = notes


def rest(part, start, end):
    part[start-1:end] = ["-"]*(end-start+1)


# The fully written banjo and piano answers already provide a moving second line.
rest(violin, 25, 28)
rest(reed, 29, 32)
rest(violin, 75, 76)
rest(reed, 73, 74)
rest(reed, 77, 78)
reed[78] = "mp (C5/2 A4 E4/2) r"
for first, last in [(17,17),(19,19),(23,23),(33,33),(35,36),(38,39),
                    (65,65),(67,68),(71,72),(85,87),(93,95),(101,102),
                    (121,122),(125,127),(129,130),(133,133),(135,136)]:
    rest(reed, first, last)
rest(violin, 21, 22)
rest(violin, 69, 70)
rest(violin, 123, 124)

# Light bows only on running beats. No extra line following every leap.
phrase(cello,9,"mp *D3/2 r *A2 r/2|(F3/3 C3/2) r|*F3/2 r *C3 r/2|D3/4 r/2")
phrase(cello,17,"mp *D3/2 r *A2 r/2|F3/3 r/3|*G2/2 r *D3 r/2|C3/4 r/2")
phrase(cello,29,"p D3/4 r/2|G2/4 r/2|A2/4 r/2|D3/5 r")
phrase(cello,37,"mp (E3/3 B2/3)|(F3/3 C3/3)|G2/4 r/2|p A2/3 r/3")
phrase(cello,69,"mp *G2/2 r *D3 r/2|C3/4 r/2|*A2/2 r *E3 r/2|D3/5 r")
phrase(cello,81,"mp *D3/2 r/4|A2/3 r/3|*G2/2 r/4|D3/3 r/3")
phrase(cello,89,"mp D3/3 r/3|G2/3 r/3|*F2/2 r *C3 r/2|C3/4 r/2|"
       "*E3/2 r *B2 r/2|*F3/2 r *C3 r/2|*G2/2 r *D3 r/2|A2/3 r/3")
phrase(cello,101,"mf (D3/3 F3/2 A3)|(E3/3 A3/3)|(E3 A3 C4 E4/2 G4)|(E4 A4/2) r/3")

# Cello I has the whole opening to itself. The lower player answers the breath
# after the first eight bars. The violin returns only for the handoff.
rest(violin,41,60)
rest(reed,41,62)
cello[47] = "A3/3 r/3"
phrase(low,45,"p r/3 F2/3|C3/5 r|E3/5 r|r/3 (A2 C3 E3)|"
       "F2/5 r|C3/5 r|G2/5 r|D3/5 r|E3/5 r|F2/5 r|G2/5 r|(A2/3 E3/2 C3)")
phrase(cello,61,"mp (F3/2 A3 C4/2 F4)|(E4/3 B3/2 G3)|p (A3/4 G3/2)|(E3/3 A2/2 C3)")

# First flight: only one foreground. Second flight: sustained violin II,
# then clarinet exactly one octave below violin I for four bars.
rest(reed,105,116)
reed[107] = "p r/4 *A4 *F4"
reed[111] = "mp r/3 *A4 *C5 r"
phrase(cello,105,"mp (D3/4 A2/2)|G2/5 r|(D3/3 A2/3)|F2/5 r|"
       "(D3/4 F3/2)|(G3/3 D3/3)|(A2/3 E3/3)|D3/5 r|"
       "mf (D3/3 A3/3)|(G3/3 B3/3)|(A3/3 F3/3)|(F2/3 C3/3)|"
       "(D3/3 A3/3)|(G3/3 D3/3)|(A2/3 E3/3)|D3/5 r")
phrase(alto,113,"mp F4/5 r|D4/5 r|A4/5 r|C5/5 r|F4/5 r|B4/5 r|E4/5 r|A4/5 r")
phrase(violin,117,"mf r *F5 *G5 A5/2 *F5|r *G5 *A5 B5/2 *G5|"
       "(C6/2 A5 G5 F5 E5)|D5/5 r")
phrase(reed,117,"mp r *F4 *G4 A4/2 *F4|r *G4 *A4 B4/2 *G4|"
       "(C5/2 A4 G4 F4 E4)|D4/5 r")
phrase(cello,125,"mp G2/4 r/2|C3/4 r/2|(A2/3 E3/3)|D3/5 r")
rest(violin,129,132)
rest(reed,131,132)

PARTS = {"violin":violin, "clarinet":reed, "cello":cello, "cello2":low, "violin2":alto}


def write():
    for label, part in PARTS.items():
        ident = label.rstrip("2")
        assert len(part) == 144
        # The approved bars 9–16 already use written pitch and colon notation.
        lines = [s if 8 <= i < 16 and ident in ("violin","clarinet") and label!="violin2"
                 else base["expand"](s, ident=="clarinet") for i,s in enumerate(part)]
        if label in ("violin","clarinet"):
            assert lines[8:16] == base["old"]["PARTS"][label][-1]
        writer.write_score(label, (*base["old"]["PARTS"][ident][:3], lines))
        path = HERE / (label+".musicxml")
        tree = ET.parse(path)
        tree.find("movement-title").text = "Slime | 星火追风 07 | "+label
        attrs = tree.find(".//attributes")
        attrs.find("key/fifths").text = "0"
        if label=="clarinet":
            attrs.find("key/fifths").text = "2"
            shift = ET.SubElement(attrs,"transpose")
            ET.SubElement(shift,"diatonic").text = "-1"
            ET.SubElement(shift,"chromatic").text = "-2"
        bars = tree.findall(".//measure")
        assert len(bars)==144 and all(sum(int(n.text) for n in m.findall("note/duration"))==6 for m in bars)
        tree.write(path, encoding="utf-8", xml_declaration=True)
        print(label, sum(m.find(".//pitch") is not None for m in bars), "active measures")


if __name__ == "__main__":
    write()
