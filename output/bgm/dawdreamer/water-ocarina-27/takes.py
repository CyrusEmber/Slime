"""Play existing A07/A16 takes at the shared bar clock through Decent Sampler."""
from pathlib import Path
import runpy, mido
import numpy as np
import soundfile as sf
from parts import HERE, WATER, RISE, AIR, THEME


def record():
    source = runpy.run_path(str(HERE.parent/'water-ocarina-18/takes.py'))
    theme, dive = source['THEME'],source['DIVE']
    passes = [
        (0,dive,[1.83,1.88,1.91,1.98],[.98,.9,.79]),
        (11,theme,WATER,[.91,.81,.85,.76]),
        (34,dive,RISE[:4],[.84,.95,1.02]),
        (45,theme,WATER,[.86,.88,.96,1.03]),
        (63,theme,AIR+THEME[4:],[.92,.94,.88]),
        (82,theme,THEME,[1.06,.93,1.13,1.02]),
        ]
    playback = source['playback']
    playback.__globals__['PASSES'] = [(i,p,np.cumsum([0]+clock),touch)
                                    for i,p,clock,touch in passes]
    events = playback()
    # Airy low-register variation. Positions and lengths in eighth notes.
    motif=[[(0,69,2.8),(3,74,1.85)],[(0,72,2.7),(3,67,1.4)],
           [(1,69,.92),(2,71,.96),(3,74,1.83)],[(0,69,3.4)],
           [(0,65,1.9),(2,69,.95),(3,72,1.88)],
           [(0,71,1.95),(2,74,.95),(3,76,1.77)],
           [(0,76,1.9),(2,74,1),(3,72,1.8)],[(0,69,3.25)]]
    for j,bar in enumerate(motif):
        for pos,key,dur in bar:
            t=98+sum(THEME[:j])+pos*THEME[j]/5
            events.append((mido.Message('note_on',note=key,velocity=68+j*3),t))
            events.append((mido.Message('note_off',note=key,velocity=0),t+dur*THEME[j]/5))

    from parts import CODA
    peak=[[(0,67,.94),(1,69,.94),(2,71,2.76)],
          [(0,72,1.86),(2,76,2.62)],
          [(0,74,.91),(1,76,1.89),(3,72,1.91)],
          [(0,71,1.85),(2,69,2.48)]]
    for j,bar in enumerate(peak):
        for pos,key,dur in bar:
            t=115+sum(CODA[:j])+pos*CODA[j]/5
            events.append((mido.Message('note_on',note=key,velocity=[81,89,94,83][j]),t))
            events.append((mido.Message('note_off',note=key,velocity=0),t+dur*CODA[j]/5))
    player = runpy.run_path(str(HERE.parent/'water-ocarina-06/render.py'))
    player['prior']['events'] = events
    player['perform'].__globals__['HERE'] = HERE
    player['perform'](duration=125)
    for name,shift in [('Peruvian',0),('Upper',12)]:
        x,rate = sf.read(HERE/(name+'.wav'))
        errors = []
        for msg,t in events:
            if msg.type!='note_on' or not msg.velocity:
                continue
            w = x[round((t+.08)*rate):round((t+.21)*rate)].mean(axis=1)
            assert w.std()>.001
            hz = np.argmax(abs(np.fft.rfft(w*np.hanning(len(w)),rate)))
            errors.append(abs(1200*np.log2(hz/440)-100*(msg.note+shift-69)))
        print(name,len(errors),max(errors))
        assert len(errors)==4*29+2*13+sum(map(len,motif))+sum(map(len,peak)) and max(errors)<45


if __name__=='__main__':
    record()
