"""Fire B, eight bars, one continuous MuseSounds performance per part."""
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path
import xml.etree.ElementTree as ET

HERE = Path(__file__).resolve().parent
spec = spec_from_file_location("elements", HERE.parent / "element-themes-01" / "score.py")
elements = module_from_spec(spec)
spec.loader.exec_module(elements)
elements.HERE = HERE

SPARK = "*A4:1 *C5:1 A5:2 *G5:1 *E5:1"
PARTS = {
    "violin": ("Violin", 41, "G", [
        "mp " + SPARK, "(F5:3 E5:1 D5:1 C5:1)",
        "mf " + SPARK, "mp (F5:2 E5:1 D5:3)",
        "p r:3 B4:2 r:1", "G4:2 r:1 E4:2 r:1",
        "mf " + SPARK, "mp (F5:2 E5:1 D5:3)",
    ]),
    "cello": ("Violoncello", 43, "F", [
        "mp >D3:2 r:1 *A2:1 r:1 *C3:1", "(F3:3 C3:2) r:1",
        "F3:2 r:1 *C3:1 r:2", "(D3:3 A2:2) r:1",
        "mf >G2:2 r:1 D3:2 r:1", "mp C3:2 r:1 G2:2 r:1",
        "A2:3 E3:2 r:1", "D3:2 r:1 D3:3",
    ]),
    # Written a major second above concert pitch for B-flat clarinet.
    "clarinet": ("Clarinet in B♭", 72, "G", [
        "p r:1 G4:3 r:2", "B4:2 r:1 *A4:1 B4:2",
        "r:1 (D5:2 B4:2) r:1", "G4:2 r:1 B4:2 r:1",
        "mf (E5:1 F#5:1 G5:1) (B5:2 A5:1)", "(G5:2 F#5:1 D5:2 C#5:1)",
        "p r:1 (A4:2 D5:2) r:1", "B4:2 r:1 G4:3",
    ]),
}

if __name__ == "__main__":
    for name, part in PARTS.items():
        assert len(part[-1]) == 8
        elements.write_score(name, part)
        path = HERE / (name + ".musicxml")
        tree = ET.parse(path)
        attrs = tree.find(".//attributes")
        attrs.find("key/fifths").text = "0"
        if name == "clarinet":
            attrs.find("key/fifths").text = "2"
            shift = ET.SubElement(attrs, "transpose")
            ET.SubElement(shift, "diatonic").text = "-1"
            ET.SubElement(shift, "chromatic").text = "-2"
        tree.write(path, encoding="utf-8", xml_declaration=True)
