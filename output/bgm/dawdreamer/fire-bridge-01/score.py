"""Hand the fire theme from the clarinet to the cello over a shared A."""
from pathlib import Path
import runpy
import xml.etree.ElementTree as ET

HERE = Path(__file__).resolve().parent
study = runpy.run_path(str(HERE.parent / "fire-timbre-01/score.py"))
writer, base = study["writer"], study["base"]
writer.HERE = HERE

# Concert pitches. Keep the established lead for twelve bars, then let the
# clarinet stretch out its last A while the cello begins a slower A-C-F.
REED = study["REED"][:12] + [
    "mp (A4/2 C5 F5/3)", "(E5/3 D5 C5/2)", "p (B4/2 C5 A4/3)", "A4/4 r/2",
    "-", "-", "pp r/3 (D5/2 B4)", "A4/3 r/3", "-", "-", "r/3 (G4/2 E4)", "D4/4 r/2",
]
CELLO = study["CELLO"][:12] + [
    "(F3/3 A3/2 C4)", "(G3/3 E3/2 G3)", "mp (G3/2 B3 E3/3)", "(A3/2 C4 F4/3)",
    "(E4/3 D4 C4/2)", "(B3/2 D4 G3/2 A3)", "(F3/4 G3/2)", "mf (A3/2 C4 F4/2 G4)",
    "(E4/3 C4/2 G3)", "(B3 C4 D4 E4/2 B3)", "mp (A3/3 G3/2 E3)", "D3/5 r",
]


def write():
    for name, lines in (("clarinet",REED), ("cello",CELLO)):
        bars = [base["expand"](s,name=="clarinet") for s in lines]
        writer.write_score(name, (*base["old"]["PARTS"][name][:3], bars))
        path = HERE / (name+".musicxml")
        tree = ET.parse(path)
        tree.find("movement-title").text = "Slime | 星火追风 · 交接 | "+name
        attrs = tree.find(".//attributes")
        attrs.find("key/fifths").text = "0"
        if name=="clarinet":
            attrs.find("key/fifths").text = "2"
            shift = ET.SubElement(attrs, "transpose")
            ET.SubElement(shift, "diatonic").text = "-1"
            ET.SubElement(shift, "chromatic").text = "-2"
        measures = tree.findall(".//measure")
        assert len(measures)==24
        assert all(sum(int(n.text) for n in m.findall("note/duration"))==6 for m in measures)
        tree.write(path,encoding="utf-8",xml_declaration=True)


if __name__=="__main__":
    write()
