"""Play the existing A07 and A16 performances through their original sampler.

The two registers are recorded in separate passes. No MIDI or notes are
written. The time maps below are playback automation in seconds.
"""
from pathlib import Path
import runpy

import mido
import numpy as np
import soundfile as sf

HERE = Path(__file__).resolve().parent
THEME = HERE.parent/'water-ocarina-07/A07.mid'
DIVE = HERE.parent/'water-ocarina-16/lead.mid'
ORIGINAL = [0,1.83,3.71,5.51,7.50,9.32,11.21,13.05,15.20]
DESCENT = [0,1.96,3.96,6.08,8.4]
# Pass start, recording, bar clock, relative touch across the phrase.
PASSES = [
    (0, THEME, [0,2.21,4.47,6.55,9.16,11.32,13.54,15.72,18.20], [.83,.73,.94,.78]),
    (22, DIVE, [0,2,4,6.14,8.18], [.82,.92,1.12]),
    (34, DIVE, [0,1.83,3.71,5.51,7.50], [1.1,1.16,.91]),
    (45, THEME, [0,1.83,3.71,5.51,7.50,9.37,11.27,12.99,15.05], [.84,.91,1.07,.85]),
    (64, THEME, [0,1.78,3.70,5.46,7.48,9.22,11.18,12.94,15.35], [1.08,.94,1.14,1.04]),
    (84, DIVE, [0,2,4,6.2,9.1], [.83,.85,.68]),
]


def playback():
    events = []
    for start, source, clock, touch in PASSES:
        original = ORIGINAL if source == THEME else DESCENT
        elapsed = 0
        for msg in mido.MidiFile(source):
            elapsed += msg.time
            if msg.is_meta:
                continue
            assert msg.type in ('note_on','note_off') and elapsed <= original[-1]
            scale = np.interp(elapsed, np.linspace(0,original[-1],len(touch)), touch)
            # A16 was saved at sounding pitch. The player expects the lower register.
            msg = msg.copy(note=msg.note-(12 if source==DIVE else 0),
                           velocity=round(msg.velocity*scale))
            events.append((msg, start+float(np.interp(elapsed,original,clock))))
    return events


if __name__ == '__main__':
    player = runpy.run_path(str(HERE.parent/'water-ocarina-06/render.py'))
    events = playback()
    player['prior']['events'] = events
    player['perform'].__globals__['HERE'] = HERE
    player['perform'](duration=96)
    for name, shift in [('Peruvian',0),('Upper',12)]:
        x, rate = sf.read(HERE/(name+'.wav'))
        errors = []
        for msg, time in events:
            if msg.type != 'note_on' or not msg.velocity:
                continue
            w = x[round((time+.08)*rate):round((time+.21)*rate)].mean(axis=1)
            assert w.std()>.001
            hz = np.argmax(abs(np.fft.rfft(w*np.hanning(len(w)),rate)))
            errors.append(abs(1200*np.log2(hz/440)-100*(msg.note+shift-69)))
        print(name,len(errors),max(errors))
        assert len(errors)==3*(29+13) and max(errors)<45
