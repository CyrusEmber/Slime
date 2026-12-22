"""Concert pitch, eighth-note units. Two new voices in each quartet."""
from pathlib import Path
import sys
import xml.etree.ElementTree as ET

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'stone-fire-01'))
import score

opening = score.refrain(4)[:2]
MARIMBA = {
    1:opening[0], 2:opening[1],
    5:"p Bb3:2 r:1 F4:1 D4:2", 7:"r:4 G4:1 E4:1", 8:"A3:2 r:4",
    10:"mp r:3 D4:2 F4:1", 12:"r:3 C4:1 F4:2",
    14:"r:2 G4:1 r:2 D4:1", 16:"r:3 A3:1 D4:2",
    19:"p r:2 D5:1 r:1 Bb4:2", 20:"r:3 C5:2 A4:1",
    23:"r:3 E4:2 C#4:1", 24:"D4:2 r:4",
    25:"mf A4:2 G4:1 F4:2 C4:1", 26:"F4:3 A4:1 C5:2",
    27:"Bb4:2 G4:1 r:3", 28:"mp r:3 E4:1 A4:2",
    29:"mf D5:2 C5:1 Bb4:2 F4:1", 30:"A4:3 r:3",
    32:"mp r:3 C#4:1 E4:2", 34:"r:4 F4:1 G4:1",
    35:"A4:2 F4:1 C5:2 G4:1", 36:"E4:3 r:3",
    38:"p r:3 F4:1 A4:2", 40:"r:4 E4:1 C#4:1",
    41:"mp r:2 A3:1 r:3", 42:"r:2 G3:1 r:3", 43:"r:2 C4:1 r:2 F4:1",
    44:"G4:2 r:1 D4:2 r:1", 45:"mf r:2 F4:1 r:2 A4:1",
    46:"r:2 G4:1 r:2 E4:1", 47:"A4:1 C5:1 F5:1 r:2 C5:1",
    48:"E5:2 r:1 A4:2 E4:1", 49:"mp A3:2 r:4",
    51:"mp r:3 F4:2 r:1", 52:"r:3 D4:2 r:1", 53:"r:3 A4:2 r:1",
    54:"r:3 D4:1 F4:1 A4:1", 55:"C5:2 r:4", 56:"D5:2 r:4",
    58:"mf r:3 F4:2 A4:1", 59:"C5:2 r:4", 60:"r:3 F5:2 D5:1",
    61:"mp r:3 A4:2 F4:1", 62:"G4:3 r:3", 66:"p r:4 E4:1 C#4:1",
    67:"mp F4:2 E4:1 D4:3", 68:"G4:2 F4:1 D4:3", 69:"C4:2 r:4",
    72:"p r:3 D4:2 F4:1", 74:"r:3 F4:2 E4:1",
    75:"D4:2 r:4", 78:"pp r:3 Bb3:2 r:1", 80:"D4:3 r:3",
}
HORN = {
    9:"p A3:5 r:1", 10:"(G3:3 D3:3)", 11:"E3:5 r:1", 12:"F3:4 r:2",
    16:"p r:3 D3:3", 17:"mp C4:5 r:1", 18:"(A3:3 F3:3)",
    19:"(G3:3 Bb3:3)", 20:"A3:4 r:2", 22:"p D3:5 r:1", 23:"A2:4 r:2",
    28:"p A3:4 r:2", 29:"F3:5 r:1", 30:"D3:4 r:2",
    33:"mp C4:5 r:1", 34:"A3:4 r:2", 35:"(F3:3 A3:3)", 36:"G3:4 r:2",
    39:"p E3:3 r:3", 40:"A2:4 r:2",
    43:"mp C4:3 r:3", 44:"D4:3 r:3", 45:"(A3:3 D4:3)",
    46:"(B3:3 E4:3)", 47:"mf F4:4 r:2", 48:"(E4:3 C#4:3)", 49:"A3:2 r:4",
    51:"mf A3:5 r:1", 52:"(D4:3 B3:3)", 53:"A3:5 r:1", 54:"(F3:3 A3:3)",
    55:"mp C4:5 r:1", 56:"D4:5 r:1", 57:"(E4:3 C#4:3)", 58:"mf D4:5 r:1",
    59:"(C4:3 A3:3)", 60:"F3:5 r:1", 62:"mp D4:4 r:2",
    63:"(G3:3 D3:3)", 64:"F3:5 r:1", 65:"E3:5 r:1", 66:"p A2:3 r:3",
    71:"p F3:4 r:2", 72:"G3:4 r:2", 73:"A3:5 r:1", 74:"D3:4 r:2",
    77:"pp A2:3 r:3", 78:"Bb2:4 r:2", 79:"D3:5 r:1",
}
CLARINET = {
    1:opening[0], 2:opening[1], 4:"p C#4:2 r:4", 5:"mp (F4:2 E4:1 D4:2) r:1",
    8:"r:1 (*A4:1 C#5:1 E5:1) r:2",
    10:"p r:3 (*A4:1 G4:1 F4:1)", 12:"mp r:4 *C#5:1 *E5:1",
    14:"(D4:3 G4:2) r:1", 16:"r:3 (E4:1 G4:1 A4:1)",
    17:"mf (A4:3 C5:3)", 18:"D5:3 r:3", 19:"(G4:3 Bb4:3)", 20:"C5:2 r:1 *G4:2 r:1",
    23:"mp E4:3 r:3", 24:"r:4 *A4:1 *C5:1",
    25:"p F4:4 r:2", 26:"r:3 (G4:1 A4:1 C5:1)",
    27:"mf (D5:2 C5:1 Bb4:2 G4:1)", 28:"(A4:3 E4:2) r:1",
    30:"mp r:3 (D4:2 F4:1)", 31:"(C5:2 A4:1 G4:2 F4:1)", 32:"E4:2 r:4",
    35:"p Bb4:4 r:2", 36:"r:3 (G4:1 A4:1 C5:1)",
    37:"mp *F4:1 *A4:1 r:4", 38:"*G4:1 *Bb4:1 r:4", 40:"r:3 F4:2 *E4:1",
    41:"mp r:3 *F4:1 *A4:1 r:1", 42:"r:3 *G4:1 *Bb4:1 r:1",
    43:"r:3 *G4:1 *C5:1 r:1", 44:"r:3 *A4:1 *D5:1 r:1",
    45:"mf D5:3 r:3", 46:"E5:3 r:3", 47:"(F5:3 D5:3)", 48:"(E5:3 C#5:3)",
    49:"A4:2 r:4",
    51:"mp F4:5 r:1", 52:"(G4:3 D4:3)", 53:"F4:4 r:2",
    54:"r:3 (F4:1 G4:1 A4:1)", 55:"C5:3 r:3", 56:"D5:3 r:3",
    57:"(E5:3 C#5:3)", 58:"mf D5:3 (A4:1 C5:1 D5:1)",
    59:"E5:2 r:4", 60:"r:3 (C5:1 D5:1 F5:1)", 61:"(F5:2 D5:1 Bb4:2) r:1",
    62:"mp r:3 (G4:1 A4:1 C5:1)", 65:"F4:3 r:3", 66:"r:4 *C#5:1 *E5:1",
    67:"mp F5:3 (E5:2 C5:1)", 68:"(D5:3 Bb4:2) r:1", 69:"p E4:3 r:3",
    72:"r:3 (*A4:1 G4:1 F4:1)", 74:"r:4 *F4:1 *A4:1",
    76:"p (*F4:1 E4:1 D4:1) r:3", 78:"pp A4:3 r:3", 80:"D4:3 r:3",
}
CELLO = {
    3:"p *F3:2 r:1 *C3:1 r:2", 4:"A2:2 r:4", 6:"*F3:2 r:1 *C3:2 r:1",
    7:"(G2:3 D3:2) r:1", 8:"A2:2 r:4",
    9:"mp >D3:2 r:1 *A2:1 r:1 *C3:1", 10:"*F3:2 r:1 *C3:2 r:1",
    11:">G2:2 r:1 *D3:1 r:1 *G3:1", 12:"*A2:2 r:1 *E3:2 r:1",
    13:"F3:3 *C3:1 r:1 *F3:1", 14:"G3:3 *D3:2 r:1",
    15:"(C3:3 G2:3)", 16:"A2:3 r:3",
    17:"mf >F2:2 r:1 *C3:2 r:1", 18:">D3:2 r:1 *A2:2 r:1",
    19:">G2:2 r:1 *D3:2 r:1", 20:"C3:4 r:2",
    21:"mp *D3:2 r:1 *A2:1 r:1 *C3:1", 22:"Bb2:3 *F3:2 r:1",
    23:"(A2:3 E3:3)", 24:"D3:3 r:3",
    25:"p C3:5 r:1", 26:"(G2:3 C3:3)", 27:"D3:4 r:2", 28:"A2:3 r:3",
    31:"F3:5 r:1", 32:"A2:3 r:3", 33:"mp (D3:3 G3:3)", 34:"(A3:3 F3:3)",
    35:"(Bb2:3 F3:3)", 36:"G3:4 r:2", 39:"p C3:4 r:2", 40:"D3:2 r:4",
    41:"mp >D3:2 r:1 *A2:2 r:1", 42:">G2:2 r:1 *D3:2 r:1",
    43:">C3:2 r:1 *G2:1 r:1 *C3:1", 44:">D3:2 r:1 *A2:1 r:1 *D3:1",
    45:"mf *G2:1 *D3:1 *G3:1 >Bb3:2 *G3:1", 46:"*A2:1 *E3:1 *A3:1 >C#4:2 *A3:1",
    47:"(Bb2:2 F3:1) >Bb3:2 *F3:1", 48:"(A2:2 E3:1) >A3:2 *E3:1",
    49:"f A2:3 r:3", 50:"p r:4 *E3:1 *C#3:1",
    51:"mf >D3:3 *A2:2 r:1", 52:"G2:3 *D3:2 r:1",
    53:">D3:3 *A2:2 r:1", 54:"(F2:3 C3:3)",
    55:"*F3:2 r:1 >C3:2 *F3:1", 56:"*G3:2 r:1 >D3:2 *G3:1",
    57:"(A2:3 E3:3)", 58:"D3:5 r:1",
    59:"*A2:2 r:1 *E3:2 r:1", 60:">F2:2 r:1 *C3:1 r:1 *F3:1",
    61:"Bb2:3 *F3:2 r:1", 62:"C3:4 r:2", 63:"mp D3:3 *A2:2 r:1",
    64:"Bb2:3 *F3:2 r:1", 65:"F3:5 r:1", 66:"A2:3 r:3",
    69:"p A2:5 r:1", 70:"D3:4 r:2",
    71:"mp *D3:2 r:1 *A2:1 r:1 *C3:1", 72:"*F3:2 r:1 *C3:2 r:1",
    73:"p A2:4 r:2", 74:"D3:3 r:3", 77:"pp A2:2 r:4", 78:"D3:4 r:2",
}
PARTS = {
    'marimba': ('Marimba',13,'G',MARIMBA),
    'horn': ('Horn in F',61,'G',HORN),
    'clarinet': ('Clarinet in B♭',72,'G',CLARINET),
    'cello': ('Violoncello',43,'F',CELLO),
}


def bars(lines):
    return [lines.get(bar,score.R) for bar in range(1,81)]


def transpose_part(label, steps, semitones, fifths):
    # MuseSounds identifies the instrument by written transposition.
    path = HERE / (label+'.musicxml')
    tree = ET.parse(path)
    attrs = tree.find('.//attributes')
    attrs.find('key/fifths').text = str(fifths)
    trans = ET.SubElement(attrs,'transpose')
    ET.SubElement(trans,'diatonic').text = str(-steps)
    ET.SubElement(trans,'chromatic').text = str(-semitones)
    names, offsets = 'CDEFGAB', [0,2,4,5,7,9,11]
    for pitch in tree.iter('pitch'):
        old = names.index(pitch.findtext('step'))
        up,new = divmod(old+steps,7)
        alter = int(pitch.findtext('alter'))+offsets[old]+semitones-12*up-offsets[new]
        pitch.find('step').text = names[new]
        pitch.find('alter').text = str(alter)
        pitch.find('octave').text = str(int(pitch.findtext('octave'))+up)
    tree.write(path,encoding='utf-8',xml_declaration=True)


if __name__ == '__main__':
    score.elements.HERE = HERE
    for label, (name,program,clef,lines) in PARTS.items():
        score.elements.write_score(label,(name,program,clef,bars(lines)))
    transpose_part('horn',4,7,0)
    transpose_part('clarinet',1,2,1)
