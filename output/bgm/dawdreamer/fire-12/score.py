"""Fire 12: carry D2's open responses into the complete Fire 11 performances."""
from copy import deepcopy
from pathlib import Path
import xml.etree.ElementTree as ET

HERE = Path(__file__).resolve().parent
EDITS = (5, 6, 11, 12)


def write():
    for name, folder in [("clarinet","fire-09"),("cello","fire-11")]:
        tree = ET.parse(HERE.parent/folder/(name+".musicxml"))
        part = tree.find("part")
        source = ET.parse(HERE.parent/"fire-lines-02"/(name+".musicxml"))
        for i in EDITS:
            part[i-1] = deepcopy(source.find(f".//measure[@number='{i}']"))
        tree.find("movement-title").text = "Slime | 星火追风 12 | "+name
        bars = part.findall("measure")
        assert len(bars)==80
        for i,bar in enumerate(bars,1):
            assert int(bar.get("number"))==i
            assert sum(int(d.text) for d in bar.findall("note/duration"))==6
        assert all(ET.tostring(a)==ET.tostring(b) for a,b in
                   zip(bars[:16],source.findall(".//measure")[:16],strict=True))
        tree.write(HERE/(name+".musicxml"), encoding="utf-8", xml_declaration=True)


if __name__=="__main__":
    write()
