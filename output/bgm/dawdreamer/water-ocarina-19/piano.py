"""Conform the new stereo piano performance to the existing 5/8 bar clock."""
from pathlib import Path
import subprocess

import imageio_ffmpeg
import numpy as np
import soundfile as sf

HERE = Path(__file__).resolve().parent
TAKE = Path('production/.local/water-19/music-60s-704080d5e04d.wav')
SR = 44100


def conform():
    src, rate = sf.read(TAKE)
    assert src.shape==(60*rate,2) and np.isfinite(src).all()
    output = np.zeros((89*SR,2))

    def passage(a,b,start,end,db):
        # Process continuous phrases with a short preroll for the hammer attack.
        lead = min(a,.065)
        source = src[round((a-lead)*rate):round((b-.012)*rate)]
        ratio = (b-a)/(end-start)
        result = subprocess.run([imageio_ffmpeg.get_ffmpeg_exe(),'-v','error',
            '-f','f32le','-ar',str(rate),'-ac','2','-i','pipe:0','-af',
            f'rubberband=tempo={ratio}:transients=crisp:channels=together',
            '-ar',str(SR),'-f','f32le','pipe:1'],input=source.astype('<f4').tobytes(),
            stdout=subprocess.PIPE,check=True)
        x = np.frombuffer(result.stdout,'<f4').reshape(-1,2).astype(float)
        dur = len(x)/SR
        assert abs(dur-(end-start+lead/ratio))<.09
        fade = .05 if lead else .003
        t = np.arange(len(x))/SR
        shape = np.interp(t,[0,fade,dur-.075,dur],[0,1,1,0])
        x *= shape[:,None]*10**(db/20)/x.std()
        pos = round((start-lead/ratio)*SR)
        output[pos:pos+len(x)] += x

    # D pedal across the dive. C/D and G/D turn back to D minor.
    passage(0,6,14.22,22.41,-36)
    passage(6,12,22.41,26.75,-35)
    passage(12,18,26.75,33.74,-36.5)
    # F, G and A bass. The leading tone in the last swell resolves at 50.4.
    passage(18,24,42.4,46.58,-35)
    passage(24,30,46.58,50.4,-32.8)
    # Hold the pedal through the first call. Leave the second pickup on A.
    passage(0,3,50.4,52.23,-33.5)
    passage(6,12,52.23,55.91,-33)
    passage(12,15,55.91,57.9,-33)
    passage(37.5,40.5,57.9,61.61,-32)
    passage(40.5,45,61.61,65.6,-30.5)
    # Open the bass out on the reprise. The recording holds D twice as
    # long as the score, so enter the next phrase on its F downbeat.
    passage(45,49.5,65.6,71.11,-29.8)
    passage(49.5,52.5,71.11,73.1,-30.5)
    passage(52.5,57,73.1,78.65,-29)
    passage(57,60,78.65,83.5,-31.5)
    assert np.isfinite(output).all() and .05<abs(output).max()<.95
    sf.write(HERE/'grand.wav',output,SR,subtype='FLOAT')


if __name__=='__main__':
    conform()
