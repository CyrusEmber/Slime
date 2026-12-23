"""24-bar studies with two lead-in bars. Preserve all concert pitches and onsets."""
from copy import deepcopy
from pathlib import Path
import xml.etree.ElementTree as ET

HERE = Path(__file__).resolve().parent
PARTS = ("clarinet", "violin")
SWAP = {37, 38, 43, 44, 47, 48, 49, 50}


def pitch(note, part):
    p = note.find("pitch")
    value = 12*int(p.findtext("octave")) + "C D EF G A B".index(p.findtext("step"))
    return value + int(p.findtext("alter", "0")) - (2 if part=="clarinet" else 0)


def transposed(note, src, dst):
    n = deepcopy(note)
    if src != dst and n.find("pitch") is not None:
        key = pitch(n, src) + (2 if dst=="clarinet" else 0)
        letter = "C D EF G A B"[key % 12]
        if letter == " ":
            letter = "C D EF G A B"[key % 12 - 1]
        p = n.find("pitch")
        p.find("step").text = letter
        p.find("alter").text = str(key % 12 - "C D EF G A B".index(letter))
        p.find("octave").text = str(key//12)
        assert pitch(note,src) == pitch(n,dst)
    return n


# One character per sounded note. Brackets join a bow or breath, dots detach.
TOUCH = {
    "clarinet": {33:"..(-)",34:"(-).",35:"..-()",36:"-()",37:"..-()",38:"()()",
                 39:"..(-)",40:"(-)",41:"()-",42:"-()",43:"..-",44:"(-)",
                 45:"-()",46:"()",47:"-()",52:"(-)",54:"(-)"},
    "violin": {49:"**-()",50:"(-)",51:"**-**",52:"()",53:"**(-)",54:"(-)",
               55:"***()",56:"-"},
}


def articulate(notes, marks):
    sounded = [n for n in notes if n.find("pitch") is not None]
    assert len(sounded) == len(marks)
    for note, mark in zip(sounded, marks, strict=True):
        for item in note.findall("notations"):
            note.remove(item)
        if mark == "-":
            continue
        notation = ET.SubElement(note,"notations")
        if mark in "()":
            ET.SubElement(notation,"slur",number="1",type="start" if mark=="(" else "stop")
        else:
            ET.SubElement(ET.SubElement(notation,"articulations"),"spiccato" if mark=="*" else "staccato")


def events(bars):
    result = []
    for part,bar in bars.items():
        at = 0
        for note in bar.findall("note"):
            length = int(note.findtext("duration"))
            if note.find("pitch") is not None:
                result.append((at, length, pitch(note,part)))
            at += length
        assert at == 6
    return sorted(result)


def write(study):
    trees = {part:ET.parse(HERE.parent/folder/(part+".musicxml"))
             for part,folder in zip(PARTS,("fire-12","fire-09"), strict=True)}
    parts = {k:t.find("part") for k,t in trees.items()}
    for part,root in parts.items():
        attrs, tempo = root[0].find("attributes"), root[0].find("direction")
        root[:] = list(root)[30:56]
        root[0].insert(0,attrs)
        root[0].insert(1,tempo)
        trees[part].find("movement-title").text = "Starfire | "+study+" "+part
    for j,i in enumerate(range(31,57)):
        bars = {k:x[j] for k,x in parts.items()}
        before = events(bars)
        raw = {k:bar.findall("note") for k,bar in bars.items()}
        for part,bar in bars.items():
            bar.set("number",str(j+1))
            src = PARTS[1-PARTS.index(part)] if study in ("C","E") and i in SWAP else part
            notes = [transposed(n,src,part) for n in raw[src]]
            for note in raw[part]:
                bar.remove(note)
            if study in ("C","E"):
                for direction in bar.findall("direction"):
                    if direction.find(".//dynamics") is not None:
                        bar.remove(direction)
                dynamics = {32:"p",33:"mp",37:"mp",39:"mp",41:"p",43:"p",45:"p",
                            47:"p",49:"mf",51:"mp",53:"mf"}
                if i in dynamics and any(n.find("pitch") is not None for n in notes):
                    dt = ET.SubElement(ET.SubElement(bar,"direction"),"direction-type")
                    ET.SubElement(ET.SubElement(dt,"dynamics"),dynamics[i])
            if study in ("D","E") and i in TOUCH[src]:
                marks = TOUCH[src][i]
                if src != part:
                    # The phrasing travels with the melody. Translate the
                    # detached attacks to the receiving instrument.
                    marks = marks.replace(".", "*") if part == "violin" else marks.replace("*", ".")
                articulate(notes, marks)
            bar.extend(notes)
        assert events(bars) == before, (study,i)
    for part in PARTS:
        if study=="A" and part=="clarinet":
            continue
        trees[part].write(HERE/(study+"-"+part+".musicxml"),encoding="utf-8",xml_declaration=True)


if __name__=="__main__":
    for label in "ACD":
        write(label)
