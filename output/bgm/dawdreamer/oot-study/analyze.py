from pathlib import Path
import numpy as np
from scipy.signal import find_peaks
import subprocess,imageio_ffmpeg
root=Path(__file__).resolve().parent
file=Path(r'C:/Users/yanke03/Downloads/bilibili_BV1yKYJ61ENB_%E9%9F%B3%E9%A2%91.mp4')
sr=12000
x=np.frombuffer(subprocess.check_output([imageio_ffmpeg.get_ffmpeg_exe(),'-v','error','-i',str(file),'-ac','2','-ar',str(sr),'-f','f32le','-']),dtype='f').reshape(-1,2)
mid=x.mean(axis=1)
side=x[:,0]-x[:,1]
def key(k):
    return 'C C# D Eb E F F# G Ab A Bb B'.split()[k%12]+str(k//12-1)
def freq(k):return 440*2**((k-69)/12)
def spec(t,sig=mid,w=.19):
    y=sig[max(0,round((t-w/2)*sr)):round((t+w/2)*sr)]
    return abs(np.fft.rfft(y*np.hanning(len(y)),24000))[:10000]
def peaks(t,sig=mid,w=.19,low=46,hi=980,n=7):
    a=spec(t,sig,w)
    ks=find_peaks(a,distance=18)[0]
    return [(key(round(69+12*np.log2(i/880))),round(20*np.log10(a[i])),i/2) for i in sorted([j for j in ks if low*2<j<hi*2],key=lambda j:-a[j])[:n]]
def show(start,end,step=.25,**kw):
    for t in np.arange(start,end,step):
        print('%5.2f'%t,' '.join(k+':'+str(v) for k,v,hz in peaks(t,**kw)))
