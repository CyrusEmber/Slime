"""Let the cello sustain the climax D under the returning clarinet."""
from pathlib import Path
import runpy
import xml.etree.ElementTree as ET

HERE = Path(__file__).resolve().parent
source = runpy.run_path(str(HERE.parent / "fire-09/score.py"))
writer = source["writer"]
writer.HERE = HERE


def write():
    lines = source["parts"]["cello"].copy()
    assert lines[71:74] == ["D3/5 r", "-", "-"]
    # Tie across the boundary, give A4-C5 room to jump, then move in thirds.
    lines[71:74] = ["D3/3 D3/3", "D3/3 F3/3", "mp (A3/3 G3/2 E3)"]
    bars = [source["base"]["expand"](row) for row in lines]
    writer.write_score("cello", (*source["base"]["old"]["PARTS"]["cello"][:3], bars))
    path = HERE / "cello.musicxml"
    tree = ET.parse(path)
    tree.find("movement-title").text = "Slime | 星火追风 11 | cello"
    tree.find(".//attributes/key/fifths").text = "0"
    measures = tree.findall(".//measure")
    assert len(measures) == 80
    assert all(sum(int(n.text) for n in m.findall("note/duration"))==6 for m in measures)
    chain = measures[71].findall("note") + measures[72].findall("note")
    for note, kinds in zip(chain[:3], [("start",), ("stop","start"), ("stop",)], strict=True):
        marks = ET.SubElement(note,"notations")
        for j, kind in enumerate(kinds):
            note.insert(2+j,ET.Element("tie",type=kind))
            ET.SubElement(marks,"tied",type=kind)
    ET.SubElement(chain[2].find("notations"),"slur",type="start",number="1")
    ET.SubElement(ET.SubElement(chain[3],"notations"),"slur",type="stop",number="1")
    tree.write(path,encoding="utf-8",xml_declaration=True)


if __name__ == "__main__":
    write()
