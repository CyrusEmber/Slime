"""Concert pitch. Durations are eighth notes; * detached, > accent, ( ) slur."""
from pathlib import Path

HERE = Path(__file__).resolve().parent
PARTS = {
    'water': ('Flute', 74, 'G', [
        'mp (D5:1 A5:2 C6:2 A5:1)', '(B5:3 G5:2 A5:1)',
        '(F5:2 A5:1 G5:2 E5:1)', 'D5:4 r:2',
        'p r:1 (F5:1 G5:1 A5:2 C6:1)', '(B5:2 G5:1 E5:3)',
        'mp (D5:1 E5:1 F5:1 A5:2 G5:1)', 'A5:4 r:2',
        'mf (D5:1 A5:2 D6:2 C6:1)', '(B5:3 A5:2 G5:1)',
        'mp (F5:2 A5:1 G5:1 F5:1 E5:1)', 'p D5:5 r:1',
    ]),
    'stone': ('Bassoon', 71, 'F', [
        'mf >D3:2 A3:1 *D4:2 *C4:1', 'B3:3 *G3:2 r:1',
        '>D3:2 A3:1 *C4:2 *A3:1', '(G3:2 F3:1 D3:2) r:1',
        'mp r:1 *F3:1 *G3:1 A3:3', 'r:1 *G3:1 *A3:1 B3:3',
        'mf >C4:3 A3:2 G3:1', '(F3:3 E3:2) r:1',
        'f >D3:2 A3:1 >D4:2 C4:1', 'mf B3:2 *C4:1 (B3:1 A3:1 G3:1)',
        'A3:2 *F3:1 *E3:2 r:1', 'mp >D3:5 r:1',
    ]),
    'fire': ('Violin', 41, 'G', [
        'mf *D4:1 *A4:1 *A4:1 >C5:2 A4:1', '(*Bb4:1 A4:1 G4:1) *E4:2 r:1',
        '*D4:1 *A4:1 *A4:1 >D5:2 C5:1', '(C#5:2 A4:1 E5:2) r:1',
        'mp r:1 *F4:1 *G4:1 >A4:1 *C5:1 *A4:1', 'mf r:1 *G4:1 *A4:1 >Bb4:1 *D5:1 *Bb4:1',
        '(*C5:1 D5:1 E5:1) >F5:2 E5:1', '(D5:2 C#5:1) *A4:2 r:1',
        'f *D5:1 *A5:1 *A5:1 >C6:2 A5:1', 'mf (Bb5:1 A5:1 G5:1) >E5:2 G5:1',
        '(F5:1 E5:1 D5:1) >C#5:2 A4:1', '>D5:3 *D4:1 r:2',
    ]),
}


def tokens(bars):
    dynamic = 'mf'
    for index, text in enumerate(bars):
        pos = 0
        for token in text.split():
            if ':' not in token:
                dynamic = token
                continue
            pitch, length = token.strip('()*>').split(':')
            length = int(length)
            yield index, pos, pitch, length, token, dynamic
            pos += length
        assert pos == 6, text


def write_score(label, part):
    name, program, clef, bars = part
    line = 2 if clef == 'G' else 4
    xml = f'''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="4.0"><movement-title>Slime | {label}</movement-title>
<part-list><score-part id="P1"><part-name>{name}</part-name>
<score-instrument id="P1-I1"><instrument-name>{name}</instrument-name></score-instrument>
<midi-instrument id="P1-I1"><midi-channel>1</midi-channel><midi-program>{program}</midi-program></midi-instrument>
</score-part></part-list><part id="P1">'''
    previous = None
    for i, pos, pitch, n, token, dynamic in tokens(bars):
        if pos == 0:
            xml += f'<measure number="{i+1}">'
        if not i and not pos:
            xml += f'''<attributes><divisions>2</divisions><key><fifths>-1</fifths></key>
<time><beats>6</beats><beat-type>8</beat-type></time><clef><sign>{clef}</sign><line>{line}</line></clef></attributes>
<direction><direction-type><metronome><beat-unit>quarter</beat-unit><beat-unit-dot/>
<per-minute>80</per-minute></metronome></direction-type><sound tempo="120"/></direction>'''
        if dynamic != previous:
            xml += f'<direction><direction-type><dynamics><{dynamic}/></dynamics></direction-type></direction>'
            previous = dynamic
        note = '<rest/>'
        if pitch != 'r':
            alter = pitch.count('#') - pitch.count('b')
            note = f'<pitch><step>{pitch[0]}</step><alter>{alter}</alter><octave>{pitch[-1]}</octave></pitch>'
        for j, dur in enumerate([4,1] if n == 5 else [n]):
            kind = {1:'eighth',2:'quarter',3:'quarter',4:'half'}[dur]
            tie = ('stop' if j else 'start') if n == 5 else ''
            xml += f'<note>{note}<duration>{dur}</duration>'
            if tie:
                xml += f'<tie type="{tie}"/>'
            xml += f'<type>{kind}</type>' + ('<dot/>' if dur == 3 else '')
            marks = f'<tied type="{tie}"/>' if tie else ''
            if '(' in token:
                marks += '<slur type="start" number="1"/>'
            if ')' in token:
                marks += '<slur type="stop" number="1"/>'
            if not j and ('*' in token or '>' in token):
                art = 'staccato' if '*' in token else 'accent'
                marks += f'<articulations><{art}/></articulations>'
            if marks:
                xml += '<notations>'+marks+'</notations>'
            xml += '</note>\n'
        if pos+n == 6:
            xml += '</measure>'
    (HERE/(label+'.musicxml')).write_text(xml+'</part></score-partwise>',encoding='utf8')


if __name__ == '__main__':
    for label, part in PARTS.items():
        write_score(label, part)
