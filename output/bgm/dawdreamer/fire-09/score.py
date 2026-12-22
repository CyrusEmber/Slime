"""Starfire 09. A sustained handoff in an 80-bar 6/8 arrangement."""
from pathlib import Path
import runpy
import xml.etree.ElementTree as ET

HERE = Path(__file__).resolve().parent
bridge = runpy.run_path(str(HERE.parent/"fire-bridge-01/score.py"))
previous = runpy.run_path(str(HERE.parent/"fire-08-banjo/score.py"))
base = previous["base"]
writer = base["writer"]
writer.HERE = HERE
spark = previous["spark"]
parts = {name: ["-"]*80 for name in previous["parts"]}


def put(name, start, bars):
    lines = bars.split("|") if isinstance(bars, str) else bars
    assert parts[name][start-1:start-1+len(lines)] == ["-"]*len(lines)
    parts[name][start-1:start-1+len(lines)] = lines


# Carry the accepted 24 bars into one continuous performance. The D at their end
# resolves into a fresh cello line while the reed rests.
put("clarinet",1,bridge["REED"])
put("cello",1,bridge["CELLO"])
put("cello",25,
    "mp (D3/2 F3 A3/2 C4)|(E4/3 D4 C4/2)|(B3/2 D4 G4/2 F4)|(E4/3 C4/2 A3)|"
    "(A3/2 C4 F4/3)|(E4/2 C4 G3/3)|p (B3/3 G3/2 E3)|(A3/3 E3/2 C3)")
put("cello2",25,
    "p r/3 (D2/2 A2)|C3/5 r|G2/5 r|(A2/3 E3/3)|F2/5 r|C3/5 r|G2/4 r/2|-")
# The banjo resumes first. The reed borrows the cello's A-C, then springs upward.
put("clarinet",31,"p r/3 *G4 r *B4|r/2 *A4 (C5/2 A4)")
put("clarinet",33,bridge["REED"][:8])
put("cello",33,"mp D3/3 r/3|F3/3 r/3|*F3/2 r *C3 r/2|D3/4 r/2|-|-|p A2/3 r/3|D3/5 r")

# The complete slime tune remains a countermelody under long, quiet notes.
# The last sustained A4 meets violin I on the very same pitch.
put("clarinet",41,
    "mp (F4/2 A4 D5/3)|(B4/3 G4/2 B4)|(A4/2 C5 F5/3)|(E5/2 C5 A4/3)|"
    "p (D5/3 A4/2 F4)|(G4/3 B4/3)|(E5/3 C5/2 A4)|A4/5 r")
put("cello",45,"p D3/4 r/2|G2/4 r/2|A2/3 r/3|(D3/3 A2/3)")
for name in parts:
    put(name,49,previous["parts"][name][48:72])

# The bowed D dissolves into another statement of the opening pair. The last
# six beats are left for the room and the final pluck.
put("clarinet",73,
    f"mp {spark}|(F5/2 E5 D5/3)|p (A4/2 C5 F5/3)|(E5/3 C5/2) r|"
    "*A4 *C5 r/4|pp (G4/2 F4 E4/3)|D4/3 r/3")
put("cello",75,"p (F3/3 A3/2 C4)|(G3/3 E3/2 C3)|A2/3 r/3|r/3 E3/3|D3/3 r/3")
assert parts["violin"][:48] == ["-"]*48
assert all(line[-1]=="-" for line in parts.values())


def write():
    for label, lines in parts.items():
        ident = label.rstrip("2")
        bars = [base["expand"](line, ident == "clarinet") for line in lines]
        writer.write_score(label, (*base["old"]["PARTS"][ident][:3], bars))
        path = HERE / (label + ".musicxml")
        xml = ET.parse(path)
        xml.find("movement-title").text = "Slime | 星火追风 09 | "+label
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
