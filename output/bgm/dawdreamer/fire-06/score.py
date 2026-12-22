"""Starfire 06: two independent cello parts and a lower second violin."""
from pathlib import Path
import runpy
import xml.etree.ElementTree as ET

HERE = Path(__file__).resolve().parent
prev = runpy.run_path(str(HERE.parent / "fire-05/score.py"))
base = prev["base"]
writer = base["writer"]
writer.HERE = HERE
first = [bar for group in prev["score"] for bar in group[3]]
second = ["-"] * 144
violin = ["-"] * 144

# Let the other instruments carry whole phrases. Keep the song and both flights intact.
for start, end in [(1, 8), (13, 16), (21, 28), (33, 36), (65, 68),
                   (73, 80), (85, 88), (97, 100), (121, 124), (137, 144)]:
    first[start-1:end] = ["-"] * (end-start+1)
first[103] = "(E4 A4/2) r/3"
first[135] = "p (F3/3 D3/3)"
for bar, dynamic in [(17,"mp"),(29,"mp"),(69,"mp"),(81,"mp"),(125,"mp")]:
    first[bar-1] = dynamic+" "+first[bar-1]


def passage(track, start, text):
    bars = text.split("|")
    assert all(b == "-" for b in track[start-1:start-1+len(bars)])
    track[start-1:start-1+len(bars)] = bars


# Answer the high cello from below on the second half of the bar.
passage(second, 45, "mp r/3 (F2/2 A2)|(C3/3 E3/2 G3)|(E3/3 B2/2 D3)|(C3/3 A2/3)")
passage(second, 49, "p (F2/3 C3/2 F3)|(E3/3 C3/3)|(G2/2 B2 D3/3)|(F3/3 D3/3)|"
        "mp r/3 (E3/2 G3)|(A3/3 F3/2 C3)|(G2/3 D3/2 G3)|(E3/3 A2/3)")
passage(second, 57, "p (D3/3 A2/3)|(C3/2 E3 G3/3)|(G2/3 D3/3)|(F3/3 D3/3)")
# The second flight lifts cello I, leaving room for a short bass cantilena.
passage(second, 113, "mp (D3/3 A2/3)|(G2/3 D3/2 G3)|(F3/3 D3/2 A2)|(F2/3 C3/3)|"
        "(D3/2 F3 A3/3)|(G3/3 D3/3)|(A2/3 E3/2 C3)|(D3/3 A2/3)")

# Violin II enters below the first, then takes a rhythm of its own.
passage(violin, 69, "p r/3 (G4 B4/2)|(C5/3 G4/2 E4)|(E4/2 G4 C5/3)|(A4/3 F4/2 D4)")
passage(violin, 107, "mp (F4/2 A4 C5/3)|(C5/3 A4/2 G4)|r/3 (F4 A4/2)|"
        "r/3 (G4 B4/2)|(A4/2 C5 E5/3)|(F5/2 E5 D5/3)")
passage(violin, 113, "mp r/3 (F4 A4/2)|(G4/2 B4 D5/3)|(A4/3 F5/2 E5)|(C5/3 A4/3)|"
        "r (D5/2 C5/2 A4)|r (B4/2 D5/2 G4)|(A4/3 E5/2 C5)|(A4/2 F4 D4/3)")


def write():
    for label, rows in (("cello",first),("cello2",second),("violin2",violin)):
        part = label.rstrip("2")
        assert len(rows) == 144
        bars = [base["expand"](s) for s in rows]
        for s in bars:
            if part == "cello" and s != "r:3 r:3":
                assert "*" not in s and ">" not in s and "(" in s and ")" in s
        writer.write_score(label, (*base["old"]["PARTS"][part][:3], bars))
        path = HERE / (label+".musicxml")
        doc = ET.parse(path)
        doc.find("movement-title").text = "Slime | 星火追风 06 | "+label
        doc.find(".//attributes/key/fifths").text = "0"
        for bar in doc.findall(".//measure"):
            assert sum(int(n.text) for n in bar.findall("note/duration")) == 6
        doc.write(path, encoding="utf-8", xml_declaration=True)
        print(label, "active measures:", sum(s!="-" for s in rows))


if __name__ == "__main__":
    write()
