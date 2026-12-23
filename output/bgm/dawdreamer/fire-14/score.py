"""Starfire 14: carry the M + spring audition through the five-note returns."""
from pathlib import Path
import xml.etree.ElementTree as ET

HERE = Path(__file__).resolve().parent
LEAPS = {"clarinet": (1, 3, 7, 9, 33, 35, 39, 73), "violin": (49, 51, 53, 68)}


def write(name, middle=False):
    src = ("fire-13" if middle else "fire-12") if name == "clarinet" else "fire-09"
    tree = ET.parse(HERE.parent / src / (name+".musicxml"))
    tree.find("movement-title").text = "Starfire 14 | " + name
    part = tree.find("part")
    preview = ET.parse(HERE.parent/"fire-13-melody/03-spring.musicxml").find("part")
    assert len(part) == 80
    pitches = [ET.tostring(x) for x in part.findall("measure/note/pitch")]
    part[0].find("attributes/divisions").text = "4"
    for i, bar in enumerate(part, 1):
        if name == "clarinet" and i <= 8:
            part[i-1] = preview[i-1]
            continue
        for d in bar.findall("note/duration"):
            d.text = str(2*int(d.text))
        if i in LEAPS[name]:
            notes = bar.findall("note")
            assert [n.findtext("duration") for n in notes] == ["2","2","4","2","2"]
            high = notes[2]
            high.find("duration").text = "3"
            high.find("type").text = "eighth"
            high.insert(list(high).index(high.find("type"))+1, ET.Element("dot"))
            bar.insert(list(bar).index(high), ET.fromstring(
                "<note><rest/><duration>1</duration><type>16th</type></note>"))
    assert pitches == [ET.tostring(x) for x in part.findall("measure/note/pitch")]
    for i, bar in enumerate(part, 1):
        lengths = [int(x.text) for x in bar.findall("note/duration")]
        assert sum(lengths) == 12, (name, i)
        if i in LEAPS[name]:
            assert lengths == [2,2,1,3,2,2] and bar.findall("note")[2].find("rest") is not None
    dest = "clarinet" if middle else "clarinet-main" if name == "clarinet" else name
    tree.write(HERE/(dest+".musicxml"), encoding="utf-8", xml_declaration=True)


if __name__ == "__main__":
    for instrument in LEAPS:
        write(instrument)
    # Follow the album's two full takes. Its reduced middle part changes
    # the sampler's phrasing even after the removed passages.
    write("clarinet", middle=True)
