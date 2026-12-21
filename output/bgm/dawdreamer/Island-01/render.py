from pathlib import Path
import argparse
import json
import sys

source = Path(__file__).resolve().parent
song = json.loads((source.parent / 'wanderer.json').read_text(encoding='utf8'))
sr = song['sampleRate']
bpm = song['bpm']
beat = 60 / bpm
lead = song['firstBeat']
chords = song['chords']
parser = argparse.ArgumentParser()
parser.add_argument('--out', type=Path, default=source, help='Write outputs here, read recordings from the project')
mode = parser.add_mutually_exclusive_group()
mode.add_argument('--score', action='store_true')
mode.add_argument('--only', choices=['birth','wanderer','cello','birth_music'])
parser.add_argument('--lossless', action='store_true', help='Local FLAC references for sample checks')
args = parser.parse_args()
out = args.out
out.mkdir(parents=True, exist_ok=True)
root=Path('production/.local/instruments').absolute()
sys.path.insert(0,str(root/'python'))
def score():
 head=Path('output/bgm/dawdreamer/D-life-02/O5-cello-legato.musicxml').read_text('utf8').split('<part id="P1">')[0].replace('O5 · Cello 33–38','Wanderer')
 s=head+'<part id="P1">'
 lines={5:'r4 A3:2 B3:2',6:'C#4:3 B3:1 A3:4',7:'F#3:4 E3:2 r2',
 12:'r2 A3:2 D4:4',13:'F4:3 E4:1 D4:2 B3:2',14:'C4:4 B3:2 A3:2',15:'G3:4 E3:2 r2',
 18:'r2 E3:2 G3:4',19:'B3:3 A3:1 G3:2 r2',
 22:'D3:3 E3:1 F#3:4',23:'B3:4 E3:2 r2',
 26:'r4 C#3:4',27:'G#3:4 B3:2 r2',
 30:'r2 B3:2 D4:4',31:'C#4:2 B3:2 E3:3 r1',
 34:'B2:2 F#3:2 D3:2 C#3:2',35:'E3:3 F#3:1 G#3:2 r2',36:'A3:6 r2'}
 for i in range(len(chords)):
  s+=f'<measure number="{i+1}">'
  if i==0:s+=f'<attributes><divisions>2</divisions><key><fifths>0</fifths></key><time><beats>4</beats><beat-type>4</beat-type></time><clef><sign>F</sign><line>4</line></clef></attributes><direction><direction-type><metronome><beat-unit>quarter</beat-unit><per-minute>{bpm}</per-minute></metronome></direction-type><sound tempo="{bpm}"/></direction>'
  if i in [0,12,18,22,26,30,34,36]:
   dyn={12:'mp',22:'mp',30:'mp',34:'mp',36:'p'}.get(i,'p')
   s+=f'<direction placement="below"><direction-type><dynamics><{dyn}/></dynamics></direction-type></direction>'
  seq=lines.get(i,'r8').split()
  sounding=[j for j,n in enumerate(seq) if n[0]!='r']
  length=0
  for j,n in enumerate(seq):
   d=int(n[-1]);length+=d
   if n.startswith('r'):pitch='<rest/>'
   else:
    alt='<alter>1</alter>' if '#' in n else ''
    pitch=f'<pitch><step>{n[0]}</step>{alt}<octave>{n[-3]}</octave></pitch>'
   typ={1:'eighth',2:'quarter',3:'quarter',4:'half',6:'half',8:'whole'}[d]
   s+=f'<note>{pitch}<duration>{d}</duration><type>{typ}</type>'
   if d in [3,6]:s+='<dot/>'
   if len(sounding)>1 and j in [sounding[0],sounding[-1]]:
    tag='start' if j==sounding[0] else 'stop'
    s+=f'<notations><slur type="{tag}" number="1"/></notations>'
   s+='</note>'
  assert length==8
  s+='</measure>'
 (out/'Cello.musicxml').write_text(s+'</part></score-partwise>',encoding='utf8')
if args.score:
 score()
 sys.exit(0)
import numpy as np,soundfile as sf,mido
from pedalboard import LowpassFilter,HighpassFilter,Compressor
from functools import lru_cache

def frames(t):return int(round(sr*t))
def blank(t):return np.zeros((frames(t),2),np.float32)
def rms(x):return np.mean(x*x)**.5
def level(x,g):
 r=np.sqrt(np.mean(x[:len(x)//4800*4800].reshape(-1,9600)**2,axis=1))
 assert np.max(r)>1e-8
 return x*(g/max(np.percentile(r,95),np.max(r)*.22))
def add(x,t,y):
 j=frames(t)
 x[j:j+len(y)]+=y[:len(x)-j]
def res(a,r,ratio=1):
 idx=np.arange(0,len(a)-1,r*ratio/sr)
 return np.stack([np.interp(idx,np.arange(len(a)),c) for c in a.T],axis=1).astype('f')
def lp(a,f):return LowpassFilter(f)(a.T,sr).T
def room(a,size,wet):
 from pedalboard import Reverb
 return Reverb(room_size=size,damping=.55,wet_level=wet,dry_level=.5,width=1.)(a.T.copy(),sr).T.copy()
def sea(d,rng):
 x=blank(d)
 for name,g in [('wind',.45),('surf',1.)]:
  a,r=sf.read('assets/audio/'+name+'.ogg',always_2d=True)
  y=blank(d);t=0.
  while t<d:
   b=res(a,r,rng.uniform(.78,1.02));n=len(b)
   b*=np.minimum(1,np.minimum(np.arange(n),np.arange(n)[::-1])/(sr*2.3))[:,None]
   add(y,t,b*rng.uniform(.65,1.));t+=n/sr-2.3
  x+=level(y,g)
 return level(lp(x,4650),1.)
@lru_cache(None)
def piano(k):
 a,r=sf.read(root/'Salamander'/(['C','Ds','Fs','A'][k%12//3]+str(k//12-1)+'.mp3'),always_2d=True)
 v=abs(a).max(1);a=a[max(0,np.argmax(v>v.max()*.025)-220):]
 a*=.10/rms(a[:13230])
 return a,r
def keys(d,events):
 x=blank(d)
 for t,n,v,dur in events:
  k=round(n/3)*3
  a,r=piano(k)
  a=res(a[:int((dur+2)*r*1.1)],r,2**((n-k)/12))
  a=lp(a,1250+v*v*.87)
  axis=np.arange(len(a))/sr
  a*=((v/80)**1.65*np.minimum(1,axis/.003)*np.exp(-np.maximum(0,axis-dur)/.31)*np.minimum(1,(axis[-1]-axis)/.09))[:,None]
  add(x,max(0,t),a)
 return x
def master(name,x,g):
 x=level(x,g)
 x=HighpassFilter(29)(x.T,sr).T
 x*=min(1.,.90/abs(x).max())
 x[-sr*3:]*=np.linspace(1,0,sr*3)[:,None]**1.6
 print(name,len(x)/sr,rms(x),abs(x).max())
 assert np.isfinite(x).all()
 if args.lossless or name=='BirthMusic':
  sf.write(out/(name+'.flac'),x,sr,subtype='PCM_16')
 else:
  sf.write(out/(name+'.ogg'),x,sr,subtype='VORBIS',compression_level=.4)
def midi(name,parts):
 mid=mido.MidiFile(ticks_per_beat=480)
 for c,(label,program,notes) in enumerate(parts):
  tr=mid.add_track(label)
  tr.append(mido.MetaMessage('set_tempo',tempo=mido.bpm2tempo(bpm)))
  tr.append(mido.Message('program_change',program=program,channel=c))
  prev=0
  for tick,vel,n in sorted((round(t0*480/beat),w,n) for t,n,v,d in notes for t0,w in [(t,v),(t+d,0)]):
   tr.append(mido.Message('note_on',note=n,channel=c,velocity=vel,time=tick-prev));prev=tick
 mid.save(out/(name+'.mid'))
def birth():
 rng=np.random.default_rng(142)
 d=62
 events=[(4.7,69,52,4.6),(15.35,69,38,3.9),(23.53,69,47,4.4),(30.36,69,60,5.1),(36.5,69,67,4.4),(43.32,69,51,3.2),(51.51,69,39,5.4)]
 x=keys(d,events)
 wash=room(lp(x,1700),.94,.48)-lp(x,1700)
 swell=room(res(x,sr,.5)[:len(x)],.92,.4)
 # Resonance from the same note, one octave down.
 axis=np.arange(len(x))/sr
 air=sea(d,rng)*np.interp(axis,[0,5,17,30,39,51,58,62],[.06,.12,.13,.08,.07,.11,.13,0])[:,None]
 tone=level(x,.8)+level(wash,.38)+level(lp(swell,500),.22)*np.interp(axis,[0,18,32,39,49,62],[0,0,.8,1,0,0])[:,None]
 if args.only=='birth_music':
  master('BirthMusic',tone,.090)
  return
 master('Birth',tone+air,.090)
 midi('Birth',[('Solitary A',0,events)])
def strings():
 d=song['duration']
 c,r=sf.read(source/'Cello.wav',always_2d=True)
 cello=blank(d);add(cello,lead,res(c,r))
 axis=np.arange(len(cello))/sr
 bars=(axis-lead)/(beat*4)
 cello*=np.interp(bars,[0,8,11,16,18,20,22,24,26,28,30,34,37],[1.65,1.65,.73,.85,1.7,1.6,.69,.65,1.4,1.4,.9,.76,.84])[:,None]
 return level(cello,.46)

def wander():
 import dawdreamer as daw, time
 # The original sequence consumed 18 float64 draws for Birth's waves.
 # Keep the precise performance independent of future edits to Birth.
 rng=np.random.default_rng(142)
 rng.bit_generator.advance(18)
 d=song['duration']
 harmony=dict(A=[45,52,59,61,64],D=[38,45,54,57,64],Bm=[47,54,57,62,66],Es=[40,47,54,57,59],E=[40,47,56,59,66],Dm=[38,45,53,57,64],Am=[45,52,59,60,64],Em=[40,47,55,59,62],C=[48,55,59,62,64],G=[43,50,57,59,62],Ac=[49,52,57,59,64])
 harmony['F#m']=[42,49,56,57,61]
 # in eighth notes
 m={0:'69:3 76:2 73:1 71:2',1:'76:2 78:6',2:'73:3 71:1 69:3 68:1',3:'71:5 64:2',
 4:'69:3 76:2 73:1 71:2',5:'76:2 78:2',
 8:'69:3 76:2 73:1 71:2',9:'76:2 78:3 81:2 80:1',10:'78:3 76:1 73:2 71:2',11:'68:2 71:4 76:2',
 12:'69:2',16:'69:3 76:2 72:1 71:2',17:'76:2 78:5 76:1',18:'72:2',
 20:'69:3 76:2 72:1 71:2',21:'76:2 78:3 81:2 78:1',23:'0:5 71:1 73:1 76:1',
 24:'69:3 76:2 73:1 71:2',25:'76:2 78:3 81:3',26:'85:3 83:1 81:2 76:2',27:'80:3 78:1 76:4',
 28:'78:2 81:3 76:2 74:1',29:'73:3 76:2 71:1 69:2',30:'71:2',
 32:'69:3 76:2 73:1 71:2',33:'76:2 78:6',36:'0:5 76:1 78:2',37:'76:3 73:1 71:4',38:'69:8'}
 keysheet=[];bass=[];pad=blank(d);air=sea(d,rng)
 for i,s in enumerate(chords):
  a=harmony[s];t=lead+i*4*beat
  v=int(np.interp(i,[0,3,5,7,8,11,14,16,19,21,23,25,28,31,32,35,38],[70,61,66,53,75,71,53,65,56,76,72,86,80,60,71,54,48]))
  tick=0
  for event in m.get(i,'').split():
   n,l=map(int,event.split(':'))
   if n:keysheet.append((t+tick*.5*beat+rng.uniform(-.012,.017),n,v+{0:2,3:5,5:-7,6:-3}.get(tick,0),l*.49*beat+.055))
   tick+=l
  if i==39:continue
  pattern=[(0,0),(1,1),(2,3)]
  if i in [0,1,36,37,38]:pattern=[(0,0),(1.5,1)] if i else [(2,1)]
  if i in [5,6,7,12,13,14,15,18,19,22,23,30,31,34,35]:pattern=[(0,0),(.09,2),(2.5,4)]
  if i in [8,9,10,11,16,17,20,21,24,25,26,27,28,29]:
   pattern=[(0,0),(.51,1),(1,2),(1.51,3),(2.5,4),(3,3),(3.52,1)]
  if i==38:pattern=[(0,0),(.06,1),(.12,3),(.18,4)]
  for dt,j in pattern:
   keysheet.append((t+dt*beat+rng.uniform(-.013,.013),a[j],int(v*.59)+rng.integers(-4,4).item(),(4.9 if i==38 else min(3.8-dt,1.7 if len(pattern)>4 else 3.6))*beat))
  if 8<=i<32 and i not in [14,15,18,19,22,23,30,31]:
   low=a[0] if a[0]>=40 else a[0]+12
   if low>51:low-=12
   bass.append((t,low,65,2.25*beat))
   if i in [8,9,10,16,17,20,21,24,25,26,27,28,29]:
    bass.append((t+2.76*beat,low+12,49,.43*beat))
    bass.append((t+3.5*beat,low,55,.37*beat))
  if 16<=i<32:
   u=np.arange(frames(6.7))/sr
   for j in [2,3,4]:
    f=440*2**((a[j]+12-69)/12)
    phase=rng.uniform(0,6.28)
    env=np.sin(np.pi*u/6.7)**2
    y=np.stack([np.sin(6.283185*f*u+phase+side*.63*np.sin(.85*u+phase)) for side in [-1,1]],1)
    add(pad,t-1.45,y*env[:,None])
 midi('Wanderer',[('Piano',0,keysheet),('Bass',33,bass)])
 x=room(keys(d,keysheet),.76,.19)
 bars=(np.arange(len(x))/sr-lead)/(beat*4)
 e=daw.RenderEngine(sr,512)
 p=e.make_plugin_processor('bass',str(root/'BassPlugin/app/ABPL2.dll'))
 time.sleep(3)
 for t,n,v,l in bass:p.add_midi_note(n,v,t-.021,l)
 e.load_graph([(p,[])]);e.render(d)
 b=lp(e.get_audio()[:2].T.copy(),780)
 assert rms(b)>.00001
 pad=room(pad,.86,.35)
 pad*=np.interp(bars,[0,15,19,23,25,29,32,40],[0,0,.32,.55,1,.9,0,0])[:,None]
 air*=np.interp(bars,[-1,0,4,31,36,39,42],[.7,.65,.15,.11,.39,.88,0])[:,None]
 parts=[level(x,1),strings(),level(b,.48),level(pad,.16),air*.075]
 mix=sum(parts)
 for label,tr in zip(['Piano','Strings','Bass','Sky','Shore'],parts):
  sf.write(out/(label+'.wav'),tr*.11,sr,subtype='FLOAT')
 master('Wanderer',mix,.133)
if args.only=='cello':
 sf.write(out/'Strings.wav',strings()*.11,sr,subtype='FLOAT')
else:
 if args.only != 'wanderer':
  birth()
 if args.only not in ('birth','birth_music'):
  wander()
