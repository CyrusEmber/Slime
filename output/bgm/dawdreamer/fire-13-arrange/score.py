"""Eight-bar string parts for the opening arrangement auditions."""
from pathlib import Path
import xml.etree.ElementTree as ET

HERE = Path(__file__).resolve().parent
SOURCE = HERE.parent / "fire-12/cello.musicxml"
VIOLIN = HERE.parent / "fire-09/violin.musicxml"
HANDOFF = (1, 2, 3, 5, 6, 7)


def direction(bar, tag, value):
    d = ET.SubElement(bar, "direction", placement="above")
    kind = ET.SubElement(d, "direction-type")
    if tag == "words":
        ET.SubElement(kind, tag).text = value
    else:
        ET.SubElement(ET.SubElement(kind, "dynamics"), value)
    return d


def phrase(name, bars, violin=False):
    tree = ET.parse(VIOLIN if violin else SOURCE)
    tree.find("movement-title").text = "Starfire | " + name
    part = tree.find("part")
    for bar in list(part)[8:]:
        part.remove(bar)
    for i, (bar, row) in enumerate(zip(part, bars, strict=True)):
        for child in list(bar):
            if child.tag != "attributes" and child.find(".//metronome") is None:
                bar.remove(child)
        if i == 0:
            direction(bar, "dyn", "p" if violin else "mp")
            if name == "pizz":
                ET.SubElement(direction(bar, "words", "pizz."), "sound", pizzicato="yes")
            if violin:
                direction(bar, "words", "spicc.")
        if i == 4 and name == "sparse":
            direction(bar, "dyn", "mf")
        for token in row.split():
            key, n = token[:-1], int(token[-1])
            note = ET.SubElement(bar, "note")
            if key == "r":
                ET.SubElement(note, "rest")
            else:
                pitch = ET.SubElement(note, "pitch")
                ET.SubElement(pitch, "step").text = key[0]
                ET.SubElement(pitch, "octave").text = key[1]
            ET.SubElement(note, "duration").text = str(n)
            ET.SubElement(note, "type").text = {1:"eighth",2:"quarter",3:"quarter",4:"half",6:"half"}[n]
            if n in (3, 6):
                ET.SubElement(note, "dot")
            if key != "r" and name != "pizz" and n <= 2:
                arts = ET.SubElement(ET.SubElement(note, "notations"), "articulations")
                ET.SubElement(arts, "spiccato" if violin else "staccato")
        assert sum(int(x.text) for x in bar.findall("note/duration")) == 6
    tree.write(HERE / (name + ".musicxml"), encoding="utf-8", xml_declaration=True)


if __name__ == "__main__":
    phrase("pizz", ["D32 r1 A21 r2", "F33 C32 r1", "F32 r1 C31 r2", "D34 r2",
                    "G24 r2", "C34 r2", "A22 r1 E31 r2", "D33 A22 r1"])
    phrase("relay", ["D31 r2 A21 r2", "F31 r2 C31 r2", "F31 r2 C31 r2", "D31 r2 r3",
                     "G21 r2 r3", "C31 r2 r3", "A21 r2 E31 r2", "D31 r2 A21 r2"])
    phrase("sparse", ["D32 r4", "r6", "F32 r4", "D32 r4",
                      "G23 r3", "C34 r2", "A22 r1 E31 r2", "D33 A22 r1"])
    phrase("violin", ["r2 C41 A31 r2", "r2 A31 C41 r2", "r2 C41 A31 r2", "r6",
                      "r2 B31 D41 r2", "r2 B31 G31 r2", "r2 C41 E41 r2", "r6"], True)
