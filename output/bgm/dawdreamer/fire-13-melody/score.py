"""Four clarinet readings over the unchanged M backing, in concert pitch."""
from pathlib import Path
import xml.etree.ElementTree as ET

HERE = Path(__file__).resolve().parent
SOURCE = HERE.parent / "fire-12/clarinet.musicxml"

# Sixteenths. A dot after the pitch marks a short attack; parentheses mark slurs.
LEAP = "A4.2 C5.2 r1 A53 G5.2 E5.2"
EDITS = {
    "01-release": {
        2: "F5.2 r4 (E52 D52 C52)",
        4: "(F54 E52 D53) r3",
        5: "D5.2 r4 A54 r2",
        6: "E5.2 r4 D54 r2",
    },
    "02-reply": {
        2: "r4 (F52 E52 D52 C52)",
        5: "r4 (D54 A54)",
        6: "r4 (E52 D54) r2",
    },
    "03-spring": {
        1: LEAP, 3: LEAP, 5: "D54 r2 A56", 7: LEAP,
    },
    "04-dialogue": {
        5: "D5.2 r2 B4.2 (D52 G54)",
        6: "E5.2 r2 G5.2 (E52 C54)",
    },
}


def add_note(bar, token):
    name = token.strip("()")
    units = int(name[-1])
    pitch = name[:-1].rstrip(".")
    note = ET.SubElement(bar, "note")
    if pitch == "r":
        ET.SubElement(note, "rest")
    else:
        # Keep the score's written B-flat clarinet transposition and D major key.
        written = {"A4":"B4","B4":"C5","C5":"D5","D5":"E5","E5":"F5",
                   "F5":"G5","G5":"A5","A5":"B5"}[pitch]
        el = ET.SubElement(note, "pitch")
        ET.SubElement(el, "step").text = written[0]
        ET.SubElement(el, "alter").text = "1" if written[0] in "FC" else "0"
        ET.SubElement(el, "octave").text = written[1]
    ET.SubElement(note, "duration").text = str(units)
    ET.SubElement(note, "type").text = {1:"16th",2:"eighth",3:"eighth",4:"quarter",6:"quarter"}[units]
    if units in (3, 6):
        ET.SubElement(note, "dot")
    if "." in token:
        arts = ET.SubElement(ET.SubElement(note, "notations"), "articulations")
        ET.SubElement(arts, "staccato")
    if "(" in token or ")" in token:
        ET.SubElement(ET.SubElement(note, "notations"), "slur",
                      type="start" if "(" in token else "stop", number="1")


def write(name, edits):
    tree = ET.parse(SOURCE)
    tree.find("movement-title").text = "Starfire M | " + name
    bars = tree.findall(".//measure")
    assert len(bars) == 80
    # Restore original divisions after the opening so the rest is unchanged.
    bars[0].find("attributes/divisions").text = "4"
    attrs = ET.Element("attributes")
    ET.SubElement(attrs, "divisions").text = "2"
    bars[8].insert(0, attrs)
    for i, bar in enumerate(bars[:8], 1):
        before = [ET.tostring(p) for p in bar.findall("note/pitch")]
        if i in edits:
            for note in bar.findall("note"):
                bar.remove(note)
            for token in edits[i].split():
                add_note(bar, token)
        else:
            for d in bar.findall("note/duration"):
                d.text = str(2 * int(d.text))
        if name != "04-dialogue" or i not in (5, 6):
            assert before == [ET.tostring(p) for p in bar.findall("note/pitch")]
        assert sum(int(d.text) for d in bar.findall("note/duration")) == 12
    tree.write(HERE / (name + ".musicxml"), encoding="utf-8", xml_declaration=True)


if __name__ == "__main__":
    for name, edits in EDITS.items():
        write(name, edits)
