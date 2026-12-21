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
mode.add_argument('--lab', action='store_true')
layers = 'piano cello shore bass steel banjo arp pad sub clean kit sky'.split()
mode.add_argument('--layer', choices=layers, help='Export just one lab track')
mode.add_argument('--only', choices=['A','B','C','ABC'])
mode.add_argument('--all', action='store_true', help='Write mixes, comparison and lab layers together')
parser.add_argument('--base', type=Path, default=source.parent/'Island-01', help='Aligned base WAV directory')
parser.add_argument('--lossless', action='store_true', help='Local FLAC references for sample checks')
args = parser.parse_args()
out = args.out
out.mkdir(parents=True, exist_ok=True)
prev = args.base
root=Path('production/.local/instruments').resolve()
sys.path.insert(0,str(root/'python'))
import mido,numpy as np,soundfile as sf
from pedalboard import Reverb,LowpassFilter,HighpassFilter,Compressor
voicings=dict(A=[45,52,57,61,64,71],D=[50,57,62,66,69,76],Bm=[47,54,59,62,66,69],Es=[40,47,52,57,59,66],E=[40,47,52,56,59,66],Dm=[50,57,62,65,69,76],Am=[45,52,57,60,64,71],Em=[40,47,52,55,59,66],C=[48,52,55,60,64,71],G=[43,50,55,59,62,69],Ac=[49,52,57,61,64,71])
voicings['F#m']=[42,49,54,57,61,68]
H=[voicings[c] for c in chords]
assert len(H)==40
def midi(name,program,events,channel=0):
 if args.layer:return
 mid=mido.MidiFile(type=0,ticks_per_beat=480);tr=mid.add_track(name)
 tr.append(mido.MetaMessage('set_tempo',tempo=mido.bpm2tempo(bpm)))
 tr.append(mido.MetaMessage('time_signature',numerator=4,denominator=4))
 tr.append(mido.Message('program_change',program=program,channel=channel))
 tick=0
 for t,v,n in sorted((round(pos*480),v1,n) for b,n,v,d in events for pos,v1 in [(b,v),(b+d,0)]):
  tr.append(mido.Message('note_on',channel=channel,note=n,velocity=v,time=t-tick));tick=t
 tr.append(mido.MetaMessage('end_of_track',time=max(0,len(H)*4*480-tick)))
 mid.save(out/(name+'.mid'))
def scores():
 acoustic=[];elec=[];drums=[]
 for i,a in enumerate(H[:-1]):
  t=i*4
  pat=([0,2,3,1,4,2,3,1],[0,2,4,1,3,2,4,3],[0,1,3,2,4,1,3,2],[0,2,3,4,2,1,3,4])[i%4]
  if i in [6,7,12,13,14,15,18,19,22,23,30,31,34,35,36,37]:pat=[0,None,2,None,4,None,3,None]
  if i==38:pat=[0,1,2,3,4]
  for j,k in enumerate(pat):
   if k is not None: acoustic.append((t+j*.5,a[k], [77,52,63,49,71,54,64,46][j],min(4-j*.5,1 if len(pat)==8 else 2)))
  if i in [0,3,4,7,8,10,12,14,16,18,20,22,32,34,36,38]:
   elec.extend([(t,a[2],65,3.75),(t,a[4],62,3.75)])
  elif i<32:
   for j,k in enumerate(([2,4,3,1,4,3,2,4] if i>=24 else [3,4,2,3])):
    step=.5 if i>=24 else 1
    elec.append((t+step*j,a[k]+(12 if k<=2 else 0),72 if j%2==0 else 59,step))
  if 8<=i<34:
   heavy=24<=i<32
   thin=12<=i<16 or i in [18,19,22,32,33]
   for j in ([0] if thin else ([0,3,4,7] if heavy else [0,3,5])):
    drums.append((t+j*.5,36,88 if j==0 else 68,.25))
   if not thin:
    for j in ([2,6] if heavy else [4]):drums.append((t+j*.5,38 if i>=20 else 37,83 if heavy else 60,.25))
    for j in range(8):drums.append((t+j*.5,51 if heavy else 42,(58 if j%2==0 else 38),.25))
   if i in [8,16,24,28,32]:drums.append((t,49,62 if heavy else 46,1))
   if i in [23,31]:
    for j,n in enumerate([48,45,43]):drums.append((t+3+j*.25,n,66+j*6,.25))
 midi('Steel',25,acoustic);midi('Clean',27,elec);midi('Kit',0,drums,9)
if args.score:scores();sys.exit()
import re
N=song['duration']*sr
def empty():return np.zeros((N,2),'f')
def at(t):return round((lead+t*beat)*sr)
def add(x,t,y):
 i=at(t);x[i:i+len(y)]+=y[:N-i]
def scale(x):
 r=np.sqrt(np.mean(x.reshape(-1,9600)**2,1))
 assert np.percentile(r,96)>0
 return x/np.percentile(r,96)
def stem(name):
 folder=prev if name in ('Piano','Strings','Bass','Shore','Sky') else source
 a,r=sf.read(folder/(name+'.wav'),dtype='float32')
 if r!=sr:
  axis=np.arange(0,len(a)-1,r/sr)
  a=np.column_stack([np.interp(axis,np.arange(len(a)),ch) for ch in a.T]).astype('f')
 x=empty();add(x,0 if folder==source else -lead/beat,a)
 return scale(x)
def gain(points):
 return np.interp(np.arange(N),[at(i*4) for i,g in points],[g for i,g in points]).astype('f')[:,None]
def verb(x,size,amount):
 return Reverb(room_size=size,damping=.55,wet_level=amount,dry_level=.5,width=1)(x.T.copy(),sr).T.copy()
def high(x,hz):return HighpassFilter(hz)(x.T.copy(),sr).T.copy()
def low(x,hz):return LowpassFilter(hz)(x.T.copy(),sr).T.copy()
def delay(x,span,amount):
 y=x.copy()
 for j in range(1,5):
  offset=round(j*span*beat*sr)
  y[offset:]+=amount**j*x[:-offset,::-1 if j%2 else 1]
 return y
def ganjo():
 rng=np.random.default_rng(322)
 folder=root/'ganjo-main'
 regions=[dict(re.findall(r'([a-z_]+)=(.+)',v)) for v in (folder/'ganjo.sfz').read_text().split('<region>')[1:]]
 events=[]
 for i in [2,3,5,7,8,9,10,11,16,17,19,20,21,23,24,25,26,27,28,29,31,32,33,36]:
  a=H[i]
  pattern=[(.5,2),(1.5,3),(2.75,4),(3.5,3)] if i%2==0 else [(1,4),(1.5,3),(3,2)]
  if i in [2,3,5,7,19,23,31,36]:pattern=pattern[-2:]
  if i in (25,27,29):pattern=[(.5,4),(1,3),(1.5,2),(2.5,3),(3,1),(3.5,2)]
  for t,k in pattern:events.append((4*i+t+rng.uniform(-.02,.023),a[k],int(rng.integers(59,79)),.6))
 midi('Ganjo',105,events)
 x=empty()
 for idx,(t,k,v,d) in enumerate(events):
  choices=[a for a in regions if int(a['lokey'])<=k<=int(a['hikey'])]
  a=choices[idx%len(choices)]
  y,r=sf.read(folder/a['sample'],always_2d=True)
  rate=r/sr*2**((k-int(a.get('pitch_keycenter',a['lokey']))-{57:14,64:8,61:32,59:33}.get(k,0)/100)/12)
  pos=np.arange(0,len(y)-1,rate)
  z=np.interp(pos,np.arange(len(y)),y.mean(1))
  z*=np.exp(-np.maximum(0,np.arange(len(z))/sr-d*beat)*14)*np.minimum(1,np.arange(len(z))[::-1]/1200)
  z*=v/78/np.sqrt(np.mean(z[:9000]**2))
  add(x,t,z[:,None]*np.array([.74,1.08]))
 return scale(verb(low(high(x,220),5100),.56,.15))
def stars():
 arp=empty();pad=empty();sub=empty();notes=[];lows=[]
 for i,a in enumerate(H[:-1]):
  rootnote=a[0]-(12 if a[0]>=47 else 0)
  u=np.arange(round(beat*sr*7))/sr
  for j,k in enumerate([a[1],a[3],a[4]]):
   f=440*2**((k-69)/12)
   ph=2*np.pi*f*u
   env=np.sin(np.pi*u/u[-1])**2
   data=[]
   for side in [-1,1]:
    q=ph*(1+side*.0017)+.28*np.sin((2+j*.5)*u)
    data.append((np.sin(q)+.38*np.sin(2*q)+.17*np.sin(3*q))*env)
   add(pad,4*i-0.6,np.column_stack(data))
  if i>=36:continue
  for t0,d,g in [(0,2.45,1),(2.75,.66,.72),(3.5,.4,.55)][:1 if i<8 or i in [14,15,18,19,31,34,35] else 3]:
   f=440*2**((rootnote-69)/12)
   u=np.arange(round((d*beat+.24)*sr))/sr
   p=2*np.pi*f*u
   z=(np.sin(p)+.3*np.sin(2*p)+.15*np.sin(3*p))*np.minimum(1,u/.044)*np.exp(-np.maximum(0,u-d*beat)*20)*g
   add(sub,i*4+t0,z[:,None]);lows.append((i*4+t0,rootnote,int(g*85),d))
  pattern=([1,3,2,4,3,2,4,2],[1,2,3,4,2,4,3,2])[i%2]
  for j,idx in enumerate(pattern):
   if (i<4 or i in [12,13,14,15,32,33,34,35]) and j%2==0:continue
   k=a[idx]+(12 if idx<=2 else 0)
   t0=4*i+j*.5
   if 24<=i<30 and j in [3,6]:k+=12
   notes.append((t0,k,78 if j%3==0 else 56,.38))
   u=np.arange(round(sr*.84))/sr
   f=440*2**((k-69)/12)
   p=2*np.pi*f*u
   bright=.3+.8*np.clip((i-14)/12,0,1)
   z=np.sin(p+bright*np.exp(-u*13)*np.sin(2*p))+.21*np.sin(2.005*p)
   z*=np.minimum(1,u/.014)*np.exp(-u*7)*(1 if j%3==0 else .62)
   pan=.34*np.sin(t0*2.4)
   add(arp,t0,z[:,None]*np.array([1-pan,1+pan]))
 midi('Pulse',81,notes);midi('Sub',38,lows)
 return scale(verb(delay(arp,.75,.39),.76,.22)),scale(verb(pad,.85,.26)),scale(sub)
def finish(x):
 x[-4*sr:]*=np.linspace(1,0,sr*4)[:,None]**1.5
 assert x.shape==(N,2) and np.isfinite(x).all()
 return x

def master(name,x):
 x=high(x,29)
 x*=.122/np.percentile(np.mean(x.reshape(-1,9600)**2,1)**.5,96)
 x=.92*np.tanh(x/.92)
 finish(x)
 assert abs(x).max()<.95
 print(name,np.round(np.mean(x*x)**.5,4),abs(x).max())
 if args.lossless or name=='BirthMusic':
  sf.write(out/(name+'.flac'),x,sr,subtype='PCM_16')
 else:
  sf.write(out/(name+'.ogg'),x,sr,subtype='VORBIS',compression_level=.4)

names = {'A':'A-Field', 'B':'B-Starlight', 'C':'C-Horizon'}

def comparison():
 # Keep the original lead-in, fades and pause for the eight-bar listening test.
 clips=[]
 start=at(song['sections']['展开']*4)-round(.16*sr)
 end=at(song['sections']['归静']*4)+round(.23*sr)
 for name in names.values():
  path=(out if args.all else source)/(name+('.flac' if args.lossless else '.ogg'))
  clip,rate=sf.read(path,start=start,stop=end,dtype='float32')
  assert rate==sr and clip.shape==(end-start,2)
  clip[:5400]*=np.linspace(0,1,5400)[:,None]
  clip[-41000:]*=np.linspace(1,0,41000)[:,None]
  clips.extend([clip,np.zeros((round(.42*sr),2),'f')])
 if args.lossless:
  sf.write(out/'ABC.flac',np.concatenate(clips),sr,subtype='PCM_16')
 else:
  sf.write(out/'ABC.ogg',np.concatenate(clips),sr,subtype='VORBIS',compression_level=.4)

def render():
 mixes=set() if args.lab or args.layer else set(args.only or 'ABC')
 tracks=set(layers) if args.lab or args.all else {args.layer} if args.layer else set()
 def layer(name,audio):
  if name not in tracks:return
  folder=out/'layers'
  folder.mkdir(exist_ok=True)
  x=finish(high(audio.astype('f'),29)*.09)
  peak=float(abs(x).max())
  assert .001<peak<1,(name,peak)
  sf.write(folder/(name+'.flac'),x,sr,subtype='PCM_16')

 # Preserve the summation order of each approved master. Each accompaniment
 # goes to both outputs before being released, without an intermediate encode.
 if mixes or 'piano' in tracks:
  piano=stem('Piano')
  layer('piano',piano*.75)
 if mixes or 'cello' in tracks:
  cello=stem('Strings')
  layer('cello',cello*.40)
 if mixes or 'shore' in tracks:
  shore=stem('Shore')*.06
  layer('shore',shore)
 if mixes & {'A','C'} or 'bass' in tracks:
  bass=stem('Bass')
  layer('bass',bass*.50)
 if mixes & {'A','C'} or 'steel' in tracks:
  steel=scale(verb(high(stem('Steel'),125),.59,.14))
 if 'A' in mixes or 'steel' in tracks:
  acoustic=steel*gain([(0,.45),(4,.61),(7,.49),(9,.69),(12,.45),(16,.54),(24,.78),(31,.57),(35,.43),(38,.3),(39,0)])*np.array([1.05,.82])
  layer('steel',acoustic)
 if 'A' in mixes or 'banjo' in tracks:
  banjo=ganjo()*gain([(0,.21),(8,.32),(15,.22),(24,.39),(31,.31),(37,.16)])
  layer('banjo',banjo)
  if 'A' in mixes:
   x=shore+piano*.75+cello*.39+bass*.39
   x+=acoustic
   x+=banjo
   master(names['A'],x)
   del x
   del acoustic,banjo
 if 'B' in mixes or tracks & {'arp','pad','sub'}:
  arp,pad,sub=stars()
  arp=arp*gain([(0,.28),(4,.42),(8,.53),(12,.27),(16,.4),(24,.65),(30,.54),(32,.27),(35,0)])
  layer("arp",arp)
  pad=pad*gain([(0,.13),(4,.32),(12,.18),(18,.36),(24,.46),(32,.26),(37,.12),(39,0)])
  layer("pad",pad)
  sub=sub*gain([(0,.15),(4,.28),(8,.57),(12,.31),(16,.47),(23,.59),(29,.63),(32,.35),(35,0)])
  layer("sub",sub)

  if 'B' in mixes:
   x=shore+piano*.78+cello*.34
   x+=arp
   x+=pad
   x+=sub
   master(names['B'],x)
   del x
  del arp,pad,sub
 if 'C' in mixes or 'clean' in tracks:
  g=high(stem('Clean'),155)
  wet=verb(delay(g,.75,.49),.87,.34)
  clean=scale(wet)*gain([(0,.29),(4,.44),(8,.48),(12,.32),(16,.42),(23,.59),(24,.8),(30,.71),(33,.34),(36,.19),(39,0)])*np.array([.76,1.04])
  layer('clean',clean)
 if 'C' in mixes or 'kit' in tracks:
  kit=scale(verb(stem('Kit'),.57,.11))*gain([(0,.24),(8,.32),(14,.22),(20,.48),(23,.53),(24,.71),(30,.76),(32,.39),(34,0)])
  layer('kit',kit)
 if 'C' in mixes or 'sky' in tracks:
  sky=stem('Sky')*.21
  layer('sky',sky)
  if 'C' in mixes:
   x=shore+piano*.72+cello*.44+bass*.61
   # C has a separate steel performance envelope and stereo balance.
   x+=steel*gain([(0,.18),(4,.34),(8,.41),(14,.24),(20,.43),(24,.54),(30,.4),(34,.16),(36,0)])*np.array([1.07,.65])
   x+=clean
   x+=kit
   x+=sky
   master(names['C'],x)

if args.only!='ABC':
 render()
if args.all or args.only=='ABC':
 comparison()
