"""Two local additions over the approved A27 PCM. Run from repository root."""
from pathlib import Path
import sys
import numpy as np
import soundfile as sf
HERE=Path(__file__).resolve().parent
BASE=HERE.parent/'water-ocarina-27'
sys.path.insert(0,str(BASE))
from render import sr,idx,local,level,room,soften,gain,loud
from instruments import LIB,trim

def sustain(name,start,points,db):
    # Keep the original bow and release. Only send more of the existing lows.
    y=local(name)
    y=soften(y,235)-soften(y,42)
    y=level(y,db)
    y=(y*.8+y.mean(axis=1,keepdims=True)*.2)
    y=np.pad(y,((0,sr),(0,0)))
    y+=level(room(y),db-7)
    return start,y*gain(y,points)

def echo():
    y=np.zeros((idx(7),2))
    for j,(t,k,v) in enumerate([(0,69,1),(.47,74,.88),(.94,76,.68)]):
        note='C C# D D# E F F# G G# A A# B'.split()[k%12]+str(k//12-2)
        path=LIB/'Harp/Samples'/f'EWHarp_Normal_{note}_v2_RR{1+j%2}.wav'
        x,r=sf.read(path,always_2d=True)
        assert r==sr
        i=idx(t)
        x=trim(x)[:len(y)-i]
        x*=.04*v/x[:sr//6].std()
        x*=np.exp(-np.maximum(np.arange(len(x))/sr-.43,0)/.62)[:,None]
        y[i:i+len(x)]+=x
    y=soften(y,3100)
    return (level(y,-38.2)*[1.13,.87]+level(room(y),-40))*gain(y,[(0,0),(.005,1),(2,1),(5.3,0)])

def mix():
    ref,r=sf.read(BASE/'A27.wav')
    assert r==sr
    out=ref.copy()
    for t,layer in [
        sustain('crossing',42.8,[(0,0),(5.35,0),(6.3,.28),(7.4,.75),(8.2,.83),(9.1,0)],-35),
        sustain('swell',46.8,[(0,0),(5.1,0),(5.9,.16),(6.95,.55),(7.76,.74),(8.38,.52),(9.1,0)],-34),
        (99.54,echo())]:
        i=idx(t)
        out[i:i+len(layer)]+=layer
    assert abs(out).max()<.97
    for ext in ('wav','mp3'):
        f=HERE/('A28.'+ext)
        sf.write(f,out,sr,subtype='PCM_24' if ext=='wav' else None)
        x,r=sf.read(f)
        assert r==sr and x.shape==ref.shape==(sr*109,2) and np.isfinite(x).all()
        stats=loud(x),abs(x).max(),np.corrcoef(x.T)[0,1]
        print(ext,stats)
        assert abs(stats[0]+20)<.2 and stats[1]<.98 and stats[2]>.5
        assert min(x[i*sr:(i+1)*sr].std() for i in range(104))>.0006
        assert abs(x[-100:]).max()<.001
        if ext=='wav':
            for a,b in [(0,48.15),(55.9,99.54),(104.84,109)]:
                assert np.array_equal(x[idx(a):idx(b)],ref[idx(a):idx(b)])
            for a,b in [(48.15,51),(52,55),(99.54,101.3)]:
                sl=slice(idx(a),idx(b))
                print(a,[round(20*np.log10(y[sl].std()),2) for y in (ref,x,x-ref)])

if __name__=='__main__':
    mix()
