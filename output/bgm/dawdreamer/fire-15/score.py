"""Assemble full performances from the selected opening, relay and landing."""
from pathlib import Path
import xml.etree.ElementTree as ET

HERE = Path(__file__).resolve().parent


def score(path):
    return ET.parse(HERE.parent/(path+".musicxml"))


def write(name):
    wind = name == "clarinet"
    tree = score("fire-13/clarinet" if wind else "fire-09/violin")
    tree.find("movement-title").text = "Starfire 15 | " + name
    part = tree.find("part")
    middle = score("fire-15-middle/E-"+name).find("part")
    part[32:56] = list(middle)[2:]
    if wind:
        opening = score("fire-13-melody/03-spring").find("part")
        part[:8] = list(opening)[:8]
        part[8].insert(0, ET.fromstring("<attributes><divisions>2</divisions></attributes>"))
        part[72:] = list(score("fire-14-landing/landing").find("part"))[4:]
        # Resume the original piano dynamic for the sparse pre-climax answers.
        part[51].insert(0,ET.fromstring(
            "<direction><direction-type><dynamics><p/></dynamics></direction-type></direction>"))
    assert len(part) == 80
    for i,bar in enumerate(part,1):
        bar.set("number",str(i))
        assert sum(int(x.text) for x in bar.findall("note/duration")) == (12 if wind and i<=8 else 6)
    tree.write(HERE/(name+".musicxml"),encoding="utf-8",xml_declaration=True)


if __name__ == "__main__":
    for instrument in ("clarinet","violin"):
        write(instrument)
