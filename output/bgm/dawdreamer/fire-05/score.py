"""Starfire 05. Keep the fire tune, carry the cello across the joins."""
from pathlib import Path
import runpy
import xml.etree.ElementTree as ET

HERE = Path(__file__).resolve().parent
base = runpy.run_path(str(HERE.parent / "fire-04/score.py"))
score = base["score"]
writer = base["writer"]
writer.HERE = HERE

# Concert pitches, durations in eighths. Each line starts a fresh eight-bar phrase.
def replace(first, part, bars):
    lines = bars.split("|")
    assert len(lines) == 8 and first % 8 == 1
    score[(first-1)//8][part] = lines


def bow(first, bars):
    replace(first, 3, bars)


bow(1, "-|-|p (F3/3 A3/2 G3)|(E3/3 A2/3)|(D3/3 F3/2 A3)|(G3/3 D3/3)|(A2/3 E3/3)|(C3/3 E3/2 G3)")
bow(9, "mp (D3/3 A2/2 C3)|(F3/3 C3/3)|(F3/2 A3 C4/3)|(A3/3 F3/2 D3)|"
       "(G2/3 D3/3)|(C3/2 E3 G3/3)|(A3/3 E3/2 C3)|(D3/4 E3/2)")
bow(17, "(D3/2 F3 A3/3)|(F3/3 C3/2 E3)|(G3/3 D3/2 B2)|(C3/3 G2/3)|"
        "(F2/3 C3/2 F3)|(G3/3 B3/2 D4)|(C4/2 A3 E3/3)|(D3/4 A2/2)")

# Leave the inner register open for the two eight-bar statements of slime.
for k in (3, 9):
    score[k][0] = base["THEME"].split()
bow(25, "mp (D3/3 F3/3)|(G2/3 D3/3)|(D3/3 A2/3)|(F2/3 C3/3)|"
        "(D3/3 A2/2 C3)|(G2/3 D3/3)|(A2/3 E3/3)|(D3/4 A2/2)")
replace(25, 1, "p r/3 (F4 A4/2)|G4/3 r/3|r/3 (F4 A4/2)|F4/3 r/3|"
        "mf (D5 E5 F5) (A5/2 G5)|(B5/2 G5 D5/2 B4)|*A4 *C5 A5/2 *G5 *E5|(F5/2 E5 D5/3)")
replace(25, 2, f"mf {base['S']}|(G5/3 D5/2 B4)|{base['S']}|mp (F5/2 E5 C5/3)|"
        "r/3 A4/2 r|G4/2 r B4/2 r|r/3 C5/2 r|A4/2 r F4/3")
bow(33, "mf (F2/3 C3/2 F3)|(E3/2 G3 C4/3)|(B3/3 G3/2 D3)|(D3/3 A3/2 F3)|"
        "mp (E3/3 G3/2 B3)|(A3/2 F3 C3/3)|(G2/3 D3/3)|(E3/2 G3 A3/3)")

# 1:00–1:36. The first eight bars open out into two more sung lines;
# upper voices only answer, then overlap the last cello phrase.
bow(41, "mp (A3/2 C4 F4/3)|(E4/3 D4 C4/2)|(B3/2 D4 G3/2 A3)|(F3/4 G3/2)|"
        "(A3/2 C4 F4/2 G4)|(E4/3 C4/2 G3)|(B3 C4 D4 E4/2 B3)|(A3/4 G3/2)")
bow(49, "mf (A3/2 C4 F4/2 A4)|(G4/3 E4/2 C4)|(D4/3 B3/2 G3)|(A3/3 F3/2 E3)|"
        "(G3/2 B3 E4/3)|(F4/3 A4/2 G4)|(D4/2 G4 F4/2 D4)|(E4/3 C4/2 A3)")
bow(57, "mp (D4/3 A3/2 F3)|(G3/2 C4 E4/3)|(D4/2 B3 G3/2 B3)|(A3/3 F3/2 D3)|"
        "(F3/2 A3 C4/2 F4)|(E4/3 B3/2 G3)|(A3/4 G3/2)|(E3/3 A2/2 C3)")
replace(49, 2, "p r/3 C5/2 r|G4/3 r/3|-|r/3 (F4 G4 A4)|"
        "B4/3 r/3|r/3 (A4 C5/2)|B4/3 r/3|r/3 (A4/2 E4)")
replace(57, 1, "p r/3 (A4 C5/2)|G4/3 r/3|B4/3 r/3|r/3 (D5/2 C5)|"
        "mp (A4 C5 F5) A5/2 r|(G5/2 E5 B4/2) r|E5/3 r/3|r/4 *E4 *G4")
bow(65, "mp (D3/2 F3 A3/3)|(F3/3 C3/3)|(F3/2 A3 C4/3)|(D4/3 A3/2 F3)|"
        "(G3/3 D3/2 B2)|(C3/3 E3/2 G3)|(A3/3 E3/3)|(D3/4 A2/2)")
bow(73, "(D3/3 A2/3)|(G2/3 D3/3)|(D3/3 F3/3)|(F2/3 C3/3)|"
        "(D3/2 F3 A3/3)|(G3/3 D3/3)|(A2/3 E3/3)|(D3/4 A2/2)")
replace(73, 1, "mf (F5/2 A5) *C6/2 r|(B5/2 A5 G5/2) r|D5/2 r *A4 *C5 r|(F5/3 C5/2) r|"
        f"{base['S']}|(G5/2 D5) *B4/2 r|r/3 (A4 C5 E5)|(F5/2 E5 D5/3)")
replace(73, 2, f"p A4/3 r/3|B4/2 r G4/2 r|mf {base['S']}|(F5/2 E5 C5/3)|"
        "mp A4/2 r F4/2 r|B4/2 r G4/2 r|(C5/2 A4 E4/2) r|F4/3 r/3")
bow(81, "mp (D3/3 A2/3)|(D3 F3 A3 C4/3)|(B3/3 G3/2 D3)|(G2/3 D3/3)|"
        "(C3/3 E3/2 G3)|(C4/3 G3/2 E3)|(F3/3 C3/2 F3)|(E3/3 A2/3)")
bow(89, "mf (D3/3 A3/2 F3)|(G3/3 D3/2 B2)|(C3/3 F3/2 A3)|(G3/2 E3 C3/3)|"
        "(E3/2 G3 B3/3)|(F3/2 A3 C4/3)|(G3/2 B3 D4/3)|(E4/3 C4/2 A3)")

# Continue building through bar 104. One dotted-quarter rest before the downbeat.
bow(97, "mp (D3/3 F3/2 A3)|(C4/3 A3/2 F3)|(E3/3 G3/2 C4)|(B3/3 D4/2 B3)|"
        "mf (A3/2 D4 F4/3)|(E4/3 C4/2 A3)|(E3 A3 C4 E4/2 G4)|>A4/3 r/3")
replace(97, 1, "mp (F5/3 A5/2 F5)|(C5/3 A4/2 C5)|(E5/3 G5/2 E5)|(D5/2 B4 G4/3)|"
        "*A4 *C5 A5/2 *G5 *E5|(E5/2 C5 A4/3)|mf (A4 C5 E5) (A5/2 G5)|>E5/3 r/3")
replace(97, 2, "mp r F4 G4 A4/2 F4|C5/3 r/3|r G4 A4 B4/2 G4|D5/3 r/3|"
        "(A4/2 C5 F5/3)|r/3 *A4 *C5 *E5|(C5/2 E5 G5/3)|A4/3 r/3")
bow(105, "mf (D3/3 F3/2 A3)|(G3/3 B3/2 D4)|(D3/2 F3 A3/3)|(C4/3 A3/2 F3)|"
         "(D3/3 F3/2 A3)|(G3/3 B3/2 D4)|(C4/3 A3/2 E3)|(F3/3 D3/3)")
bow(113, "mf (D3 F3 A3 C4/3)|(B3/2 D4 G4/3)|(F4/3 D4/2 A3)|(C4/2 F4 A4/3)|"
         "(A3/2 D4 F4/3)|(B3/2 D4 G4/3)|(E4/3 C4/2 A3)|(F3/3 D3/2 C3)")
bow(121, "mp (D3/3 A3/2 F3)|(C3/3 F3/2 A3)|(C4/2 A3 F3/3)|(D3/3 F3/2 A3)|"
         "(G3/2 B3 D4/3)|(C4/3 G3/2 E3)|(A2/3 E3/2 G3)|(A3/4 G3/2)")
bow(129, "mp (A3/2 C4 F4/3)|(E4/3 D4 C4/2)|(B3/3 D4/2 G3)|(F3/4 A3/2)|"
         "(C4/3 A3/2 F3)|(E3/3 G3/2 C4)|p (A3/3 E3/3)|(D3/4 C3/2)")
bow(137, "p (D3/3 F3/2 A3)|(C4/3 A3/2 F3)|(D3/3 F3/3)|(E3/4 C3/2)|"
         "pp (D3/2 F3 A3/3)|(G3/3 D3/3)|D3/5 r|-")


def write():
    for j, label in enumerate(("violin","clarinet","cello"), 1):
        lines = [raw if k == 1 and label != "cello" else base["expand"](raw, label=="clarinet")
                 for k, group in enumerate(score) for raw in group[j]]
        assert len(lines) == 144
        if label != "cello":
            assert lines[8:16] == base["old"]["PARTS"][label][-1]
        else:
            assert all("r:" not in line and "*" not in line for line in lines[2:103]+lines[104:142])
        writer.write_score(label, (*base["old"]["PARTS"][label][:3], lines))
        path = HERE/(label+".musicxml")
        tree = ET.parse(path)
        tree.find("movement-title").text = "Slime | 星火追风 05"
        attrs = tree.find(".//attributes")
        attrs.find("key/fifths").text = "0"
        if label=="clarinet":
            attrs.find("key/fifths").text = "2"
            shift = ET.SubElement(attrs,"transpose")
            ET.SubElement(shift,"diatonic").text = "-1"
            ET.SubElement(shift,"chromatic").text = "-2"
        for m in tree.findall(".//measure"):
            assert sum(int(d.text) for d in m.findall("note/duration")) == 6
        tree.write(path,encoding="utf-8",xml_declaration=True)


if __name__ == "__main__":
    write()
