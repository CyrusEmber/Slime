"""Play existing A07/A16 takes at the shared bar clock through Decent Sampler."""
from pathlib import Path
import runpy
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
        (101,dive,[2,2,2.4,2.9],[.85,.88,.66])]
    playback = source['playback']
    playback.__globals__['PASSES'] = [(i,p,np.cumsum([0]+clock),touch)
                                    for i,p,clock,touch in passes]
    events = playback()
    player = runpy.run_path(str(HERE.parent/'water-ocarina-06/render.py'))
    player['prior']['events'] = events
    player['perform'].__globals__['HERE'] = HERE
    player['perform'](duration=114)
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
        assert len(errors)==4*29+3*13 and max(errors)<45


if __name__=='__main__':
    record()
