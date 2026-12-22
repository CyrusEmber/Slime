"""A shared sixteen-bar melody and a cello that grows from steps to song."""
from pathlib import Path
import runpy
import xml.etree.ElementTree as ET

HERE = Path(__file__).resolve().parent
study = runpy.run_path(str(HERE.parent/"fire-08-banjo/score.py"))
writer = study["writer"]
writer.HERE = HERE
base = study["base"]
spark = study["spark"]
REED = study["parts"]["clarinet"][8:16] + [
    f"mp {spark}", "(F5/2 E5 D5/2) r",
    "*G4 *B4 G5/2 *F5 *D5", "(E5/3 C5/2) r",
    "mp (A4/2 C5 F5/3)", "(E5/3 D5 C5/2)",
    "p (B4/2 A4 G4/2 E4)", "D4/5 r",
]
CELLO = [
    "mp *D3/2 r *A2 r/2", "(F3/3 C3/2) r", "*F3/2 r *C3 r/2", "D3/4 r/2",
    "(G2/3 D3/3)", "C3/3 r/3", "*A2/2 r *E3 r/2", "(D3/3 A2/2) r",
    "mp *D3/2 r/4", "F3/3 r/3", "G2/3 r/3", "r/3 (C3/2 E3)",
    "(F3/3 A3/2 C4)", "(G3/3 E3/2 C3)", "(G2/3 B2/2 D3)", "D3/5 r",
]


def write():
    for label, lines in (("clarinet", REED), ("cello", CELLO)):
        bars = [base["expand"](s,label=="clarinet") for s in lines]
        writer.write_score(label, (*base["old"]["PARTS"][label][:3], bars))
        path = HERE/(label+".musicxml")
        xml = ET.parse(path)
        xml.find("movement-title").text = "Slime | 星火追风 · 音色对照 | "+label
        attrs = xml.find(".//attributes")
        attrs.find("key/fifths").text = "0"
        if label == "clarinet":
            attrs.find("key/fifths").text = "2"
            shift = ET.SubElement(attrs,"transpose")
            ET.SubElement(shift,"diatonic").text = "-1"
            ET.SubElement(shift,"chromatic").text = "-2"
        measures = xml.findall(".//measure")
        assert len(measures)==16
        assert all(sum(int(d.text) for d in m.findall("note/duration"))==6 for m in measures)
        xml.write(path, encoding="utf-8", xml_declaration=True)


if __name__ == "__main__":
    write()
