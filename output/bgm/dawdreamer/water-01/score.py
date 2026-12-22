"""Creek to sea. 80 bars of 6/8, dotted quarter = 80."""
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path
import xml.etree.ElementTree as ET

HERE = Path(__file__).resolve().parent
LIB = HERE.parent / "element-themes-01"
spec = spec_from_file_location("elements", LIB / "score.py")
elements = module_from_spec(spec)
spec.loader.exec_module(elements)
elements.HERE = HERE

REST = "r:3 r:3"
FLUTE = [
    # 1-8. Let the harp establish the surface. First breath, then a pickup.
    REST, REST, REST, REST,
    "p r:3 (A4:2 C5:1", "D5:3) r:3", REST, "mp r:4 (A4:1 C5:1)",
    # 9-24. The stream: a held sixth above the bass and a descending third.
    "(F5:3 E5:1 C5:2)", "(D5:3 A4:2 C5:1)",
    "(E5:2 D5:1 C5:2 G4:1)", "A4:4 r:1 C5:1",
    "(F5:3 E5:1 C5:2)", "(D5:2 F5:1 G5:2 E5:1)",
    "(C5:2 D5:1 E5:2 C5:1)", "D5:4 r:2",
    "mf (A5:3 G5:1 E5:2)", "(F5:2 E5:1 D5:2 B4:1)",
    "(G4:1 B4:1 D5:1 G5:2 F5:1)", "E5:4 r:1 C5:1",
    "mp (F5:3 E5:1 C5:2)", "(D5:3 A4:2 C5:1)",
    "(B4:2 G4:1 A4:1 B4:1 G4:1)", "p A4:4 r:2",
    # 25-40. Piano crosses under the flute. Answer only in its gaps.
    REST, REST, "p r:3 (E5:2 D5:1", "C5:3) r:3",
    REST, REST, "r:3 (D5:2 C5:1", "A4:3) r:3",
    "mp (Bb4:2 C5:1 D5:2 F5:1)", "(E5:3 C5:2) r:1",
    REST, "r:3 (A4:1 C5:1 D5:1)",
    "(F5:2 E5:1 D5:2 A4:1)", "(G4:2 B4:1 D5:2 E5:1)",
    "p (C5:3 B4:2 G4:1)", "A4:4 r:2",
    # 41-50. Ascending sequences; leave the crest to the returning theme.
    "mp r:2 (D5:1 E5:1 F5:1 A5:1)", "(G5:3 E5:2) r:1",
    "r:2 (E5:1 F5:1 G5:1 B5:1)", "(A5:3 F5:2) r:1",
    "mf (D5:1 E5:1 F5:1 A5:1 G5:1 F5:1)",
    "(E5:1 F5:1 G5:1 B5:1 A5:1 G5:1)",
    "(F5:1 G5:1 A5:1 C6:2 B5:1)", "A5:4 r:2",
    "mp (E5:2 D5:1 C#5:2) r:1", REST,
    # 51-58. 06+C at the original rhythm, one octave higher. Tie bar 54
    # and bar 58 across both pulses. No other complete statement.
    "mf *D5:1 (A5:2 C6:2 A5:1)", "(B5:3 G5:3)",
    "f *D5:1 (A5:2 D6:2 C6:1)", "mf A5:3 A5:3",
    "r:1 *F5:1 *G5:1 (A5:2 F5:1)", "r:1 *G5:1 *A5:1 (B5:2 G5:1)",
    "(C6:2 A5:1 G5:1 F5:1 E5:1)", "D5:3 D5:3",
    # 59-66. A high answer in the water melody's own rhythm.
    "r:3 (A5:1 B5:1 C6:1)", "(D6:3 C6:1 A5:2)",
    "(B5:2 G5:1 E5:2 G5:1)", "A5:4 r:2",
    "(C6:3 B5:1 G5:2)", "(A5:2 E5:1 F5:2 D5:1)",
    "mp (C5:2 E5:1 D5:1 C5:1 A4:1)", "G4:3 r:3",
    # 67-74. Hand the stream melody to the piano, then finish it together.
    REST, REST, "p r:3 (G5:2 E5:1", "C5:3) r:3",
    "mp (F5:3 E5:1 C5:2)", "(D5:3 A4:2 C5:1)",
    "p (B4:2 D5:1 C5:2 A4:1)", "D5:4 r:2",
    # 75-80. One breath over the opening ripples.
    REST, "pp r:3 (A4:2 C5:1", "D5:4) r:2", REST, REST, REST,
]


def write_score():
    assert len(FLUTE) == 80
    elements.write_score("water", ("Flute", 74, "G", FLUTE))
    path = HERE / "water.musicxml"
    xml = ET.parse(path)
    xml.find("movement-title").text = "Slime | 溪水入海"
    measures = xml.findall(".//measure")
    for number in (54, 58):
        a, b = measures[number-1].findall("note")
        for note, action in [(a,"start"), (b,"stop")]:
            note.insert(2, ET.Element("tie", type=action))
            ET.SubElement(ET.SubElement(note, "notations"), "tied", type=action)
    xml.write(path, encoding="utf-8", xml_declaration=True)


if __name__ == "__main__":
    write_score()
