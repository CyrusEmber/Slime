"""Water | Returning ripple. Piano sketch, 3/4, quarter = 84, two eighths pickup.
Salamander Grand Piano by Alexander Holm, CC BY 3.0
https://github.com/Tonejs/audio/tree/master/salamander
https://creativecommons.org/licenses/by/3.0/
Samples transposed, enveloped, balanced and mixed for this original study.
"""
from pathlib import Path
import numpy as np
import soundfile as sf

OUT = Path(__file__).resolve().parent
PIANO = Path("production/.local/instruments/Salamander")
SR = 44100
STEP = SR * 60 // 168
# MIDI pitch, eighths, relative intensity. Zero pitch marks a breath.
pickup = [(69,1,65),(71,1,72)]
ripple = [(72,3,86),(67,1,55),(69,2,70)]
bars = [
    pickup,
    ripple, [(62,4,53), *pickup],
    ripple, [(76,3,81),(74,2,68),(0,1,0)],
    [(72,2,72),(74,1,76),(76,2,83),(72,1,63)],
    [(74,3,75),(67,1,50), *pickup],
    ripple, [(62,6,54)]
]
bass = [50,53,48,55,53,55,50,50]
assert [sum(d for _,d,_ in b) for b in bars] == [2]+[6]*8
size = 50*STEP + 2*SR
solo = np.zeros((size,2))
left = np.zeros_like(solo)

def play(track, start, pitch, length, level):
    root = 3*round(pitch/3)
    name = ("C","Ds","Fs","A")[root%12//3]+str(root//12-1)
    sound, rate = sf.read(PIANO/(name+".mp3"))
    assert rate == SR
    offset = np.flatnonzero(abs(sound).max(axis=1)>.001)[0]
    tail = int(.42*SR)
    n = length*STEP+tail
    x = max(0,offset-90)+np.arange(n)*2**((pitch-root)/12)
    idx = np.arange(len(sound))
    y = np.column_stack([np.interp(x,idx,ch) for ch in sound.T])
    y[-tail:] *= np.linspace(1,0,tail)[:,None]**2
    track[start*STEP:start*STEP+n] += y*(level/86)**1.6

t = 0
for i, bar in enumerate(bars):
    if i:
        base = bass[i-1]
        play(left,t,base,6,40)
        play(left,t+2,base+7,4,32)
        if i<8:
            play(left,t+4,base+12,2,27)
    for p,d,v in bar:
        if p:
            play(solo,t,p,d,v)
        t += d
for name, track in [('melody',solo),('piano',solo+left)]:
    assert np.isfinite(track).all() and abs(track).max()>.01
    path = OUT/(name+'.mp3')
    sf.write(path,track*.76/abs(track).max(),SR)
    audio, rate = sf.read(path)
    assert rate == SR and len(audio)==size and .4<abs(audio).max()<1
    print(name,len(audio)/rate,abs(audio).max())
