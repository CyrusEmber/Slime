"""D2: leave the Ganjo quotations intact and give them space in the other parts."""
from pathlib import Path
import runpy
import xml.etree.ElementTree as ET

HERE = Path(__file__).resolve().parent
bridge = runpy.run_path(str(HERE.parent / "fire-bridge-01/score.py"))
writer, base = bridge["writer"], bridge["base"]
writer.HERE = HERE
REED = bridge["REED"].copy()
CELLO = bridge["CELLO"].copy()
# Concert pitch. Keep the high A and the following E but release the C against B.
REED[4:6] = ["mf (D5/3 A5/3)", "(E5/3 D5/2) r"]
CELLO[4:6] = ["mp G2/5 r", "C3/5 r"]
# Longer notes across the Ganjo's rising fourth-transposed opening figure.
REED[10:12] = ["mp (G5/3 D5/3)", "E5/5 r"]
CELLO[10:12] = ["G2/5 r", "(C3/4 E3/2)"]


def write():
    for name, lines in (("clarinet", REED), ("cello", CELLO)):
        bars = [base["expand"](s,name=="clarinet") for s in lines]
        writer.write_score(name, (*base["old"]["PARTS"][name][:3],bars))
        path = HERE/(name+".musicxml")
        tree = ET.parse(path)
        tree.find("movement-title").text = "Slime | 星火追风 D2 | "+name
        attrs = tree.find(".//attributes")
        attrs.find("key/fifths").text = "0"
        if name=="clarinet":
            attrs.find("key/fifths").text = "2"
            shift = ET.SubElement(attrs,"transpose")
            ET.SubElement(shift,"diatonic").text = "-1"
            ET.SubElement(shift,"chromatic").text = "-2"
        measures = tree.findall(".//measure")
        assert len(measures)==24
        assert all(sum(int(n.text) for n in m.findall("note/duration"))==6 for m in measures)
        tree.write(path,encoding="utf-8",xml_declaration=True)


if __name__=="__main__":
    write()
