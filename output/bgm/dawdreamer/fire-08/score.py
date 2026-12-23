"""Starfire 08. Eighty bars, dotted quarter = 80. All lines in concert pitch."""
from pathlib import Path
import runpy
import xml.etree.ElementTree as ET

HERE = Path(__file__).resolve().parent
prior = runpy.run_path(str(HERE.parent / "fire-07/score.py"))
base = prior["base"]
writer = base["writer"]
writer.HERE = HERE
spark = base["S"]
parts = {name: ["-"]*80 for name in prior["PARTS"]}


def put(name, start, bars):
    lines = bars.split("|") if isinstance(bars, str) else bars
    room = parts[name][start-1:start-1+len(lines)]
    assert room == ["-"]*len(lines)
    parts[name][start-1:start-1+len(lines)] = lines


# First eight bars: piano alone on the tune. Violin repeats the same full sentence.
put("violin", 9,
    f"mp {spark}|(F5/3 E5 D5 C5)|{spark}|(F5/2 E5 D5/3)|"
    f"mf (D5 E5 F5) (A5/2 G5)|(F5/2 E5 C5/2 B4)|{spark}|mp (F5/2 E5 D5/3)")
put("cello", 9, "mp *D3/2 r *A2 r/2|(F3/3 C3/2) r|*F3/2 r *C3 r/2|D3/4 r/2")

# First statement of slime in the banjo. The wind stays above the plucked line.
put("clarinet", 17,
    f"mp {spark}|(G5/3 D5/2 B4)|{spark}|(F5/2 E5 C5/3)|"
    "(A4/3 D5/2 F5)|(G5/2 D5 B4/2) r|(C5/2 E5 A4/3)|D5/3 r/3")
put("cello", 21, "p D3/3 r/3|G2/3 r/3|A2/3 r/3|D3/4 r/2")

# Let the low instrument carry the full 24-second song. The second cello
# answers its first breath and recedes before piano re-enters.
put("cello", 25, prior["cello"][40:55])
put("cello", 40, "mp (E4/3 C4/2 A3)")
put("cello2", 29, prior["low"][44:48])
put("cello2", 33, "p F2/5 r|C3/5 r|G2/5 r|D3/5 r")

# Leave the head of the piano quotation exposed. In the second half the
# clarinet plays a slower answer instead of tracing the same rhythm.
put("clarinet", 45, "p A4/4 r/2|B4/3 r/3|(E5/3 C5/2 A4)|D5/4 r/2")
put("violin", 49, f"mp {spark}|(F5/2 E5 D5/3)|*G4 *B4 G5/2 *F5 *D5|"
    "(E5/3 C5/2) r|mf *A4 *C5 A5/2 *G5 *E5|(E5/2 C5 A4/3)|"
    "(A4 C5 E5) (A5/2 G5)|>E5/3 r/3")
put("clarinet", 52, "p r/3 *G4 *A4 *C5|-|r/3 *A4 *C5 *E5|C5/3 r/3|A4/3 r/3")
put("cello", 49, "mp *D3/2 r *A2 r/2|F3/3 r/3|*G2/2 r *D3 r/2|C3/3 r/3|"
    "(D3/3 F3/2 A3)|(E3/3 C3/2 A2)|mf (E3 A3 C4 E4/2 G4)|(E4 A4/2) r/3")

# Two flights of the original climax, including the octave doubling.
for name in parts:
    put(name, 57, prior["PARTS"][name][104:120])

# No attack in bar 80. The last note can ring inside the two-minute limit.
put("clarinet", 73, f"mp {spark}|(F5/3 E5 D5 C5)|p (A4/2 C5 F5/3)|"
    "(E5/3 C5/2) r|*A4 *C5 r/4|pp (G4/2 F4 E4/3)|D4/3 r/3")
put("cello", 75, "p (A3/2 C4 F4/3)|(E4/3 D4 C4/2)|(A3/3 F3/2 D3)|(A2/3 E3/3)|D3/3 r/3")


def write():
    for label, lines in parts.items():
        ident = label.rstrip("2")
        bars = [base["expand"](line, ident == "clarinet") for line in lines]
        writer.write_score(label, (*base["old"]["PARTS"][ident][:3], bars))
        path = HERE / (label + ".musicxml")
        xml = ET.parse(path)
        xml.find("movement-title").text = "Slime | 星火追风 08 | "+label
        attrs = xml.find(".//attributes")
        attrs.find("key/fifths").text = "0"
        if ident == "clarinet":
            attrs.find("key/fifths").text = "2"
            shift = ET.SubElement(attrs, "transpose")
            ET.SubElement(shift,"diatonic").text = "-1"
            ET.SubElement(shift,"chromatic").text = "-2"
        measures = xml.findall(".//measure")
        assert len(measures)==80
        assert all(sum(int(d.text) for d in m.findall("note/duration"))==6 for m in measures)
        xml.write(path, encoding="utf-8", xml_declaration=True)


if __name__ == "__main__":
    write()
