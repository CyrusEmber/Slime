"""Trim two clarinet decorations while keeping the answer and the pickup."""
from pathlib import Path
import xml.etree.ElementTree as ET

HERE = Path(__file__).resolve().parent


def write():
    tree = ET.parse(HERE.parent/"fire-12/clarinet.musicxml")
    tree.find("movement-title").text = "Slime | 星火追风 13 | clarinet"
    bars = tree.findall(".//measure")
    assert len(bars) == 80
    for i in (19, 20, 31):
        bar = bars[i-1]
        # Keep dynamics, including pp for the reply in 23 and p for the pickup in 32.
        for n in bar.findall("note"):
            bar.remove(n)
        for _ in range(2):
            n = ET.SubElement(bar, "note")
            ET.SubElement(n, "rest")
            ET.SubElement(n, "duration").text = "3"
            ET.SubElement(n, "type").text = "quarter"
            ET.SubElement(n, "dot")
    assert all(sum(int(d.text) for d in bar.findall("note/duration")) == 6 for bar in bars)
    tree.write(HERE/"clarinet.musicxml", encoding="utf-8", xml_declaration=True)


if __name__ == "__main__":
    write()
