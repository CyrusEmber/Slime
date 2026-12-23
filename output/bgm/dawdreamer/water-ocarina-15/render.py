"""A15. See A14 and A09 for source recordings and licenses."""
from pathlib import Path
import json,runpy,sys,subprocess,zipfile
import xml.etree.ElementTree as ET
import numpy as np
import soundfile as sf
here=Path(__file__).resolve().parent
prev=here.parent/'water-ocarina-14'
mode=sys.argv[1:]
sys.argv[1:]=[]
try:
    p=runpy.run_path(str(prev/'render.py'))
finally:
    sys.argv[1:]=mode
T,N,sr,match,loud,old,a=(p[k] for k in ('T','N','sr','match','loud','old','a'))
tag=ET.SubElement
# One pickup bar, eight bars of tutti, two resolving bars.
lines=[
('Violins I','violin',40,'0 | 77 81 | 79 76 | 74 79 81 | 77 76 74 | 81 84 | 83 81 79 | 76 79 81 | 77 76 74 | 69 | 74'),
('Violins II','violin',40,'0 | 69 74 | 72 67 | 71 74 | 69 72 | 72 77 | 74 79 | 72 71 | 69 65 | 64 | 69'),
('Violas','viola',41,'0 | 65 64 65 | 64 67 | 62 67 65 | 65 64 | 69 67 65 | 67 71 | 64 67 64 | 65 64 62 | 60 | 62'),
('Violoncellos','cello',42,'45 50 52 | 50 57 | 48 55 52 | 43 50 55 | 50 57 | 53 60 57 | 55 62 59 | 57 52 48 | 50 45 | 45 52 | 50'),
('Contrabasses','contrabass',43,'0 | 38 | 36 | 31 | 38 | 41 | 43 | 45 | 38 | 33 | 38')]
def write():
    root=ET.Element('score-partwise',version='4.0')
    plist=tag(root,'part-list')
    for i,(title,inst,gm,line) in enumerate(lines):
        pid='P'+str(i+1)
        sp=tag(plist,'score-part',id=pid)
        tag(sp,'part-name').text='Violins' if i<2 else title
        ins=tag(sp,'score-instrument',id=pid+'-I1')
        tag(ins,'instrument-name').text='Violins' if i<2 else title
        tag(ins,'instrument-sound').text='strings.group.'+inst
        tag(ins,'ensemble').text=str(14-i*2)
        mid=tag(sp,'midi-instrument',id=pid+'-I1')
        tag(mid,'midi-channel').text=str(i+1)
        tag(mid,'midi-program').text=str(gm+1)
        part=tag(root,'part',id=pid)
        for j,bar in enumerate(line.split('|')):
            m=tag(part,'measure',number=str(j+1))
            if not j:
                attr=tag(m,'attributes')
                tag(attr,'divisions').text='4'
                time=tag(attr,'time')
                tag(time,'beats').text='5'
                tag(time,'beat-type').text='8'
                clef=tag(attr,'clef')
                tag(clef,'sign').text='GGCFF'[i]
                tag(clef,'line').text='22344'[i]
                if i==4:
                    tr=tag(attr,'transpose')
                    tag(tr,'diatonic').text='0'
                    tag(tr,'chromatic').text='0'
                    tag(tr,'octave-change').text='-1'
            if i==0:
                d=tag(m,'direction')
                tag(tag(d,'direction-type'),'words').text=' '
                tag(d,'sound',tempo=str(round(150/(T[24+j]-T[23+j]),5)))
            dyn={0:'p',1:'mf',4:'mp',5:'f',8:'mp',9:'p',10:'pp'}.get(j)
            if dyn and bar.strip()!='0':
                tag(tag(tag(tag(m,'direction'),'direction-type'),'dynamics'),dyn)
            keys=list(map(int,bar.split()))
            tied=len(keys)==1 and keys[0]!=0
            if tied: keys*=2
            for q,(k,n) in enumerate(zip(keys,{1:[10],2:[6,4],3:[4,2,4]}[len(keys)])):
                nt=tag(m,'note')
                if not k:
                    tag(nt,'rest',measure='yes')
                else:
                    pitch=tag(nt,'pitch')
                    tag(pitch,'step').text='C D EF G A B'[k%12]
                    tag(pitch,'octave').text=str(k//12-1+(i==4))
                tag(nt,'duration').text=str(n)
                action='start' if not q else 'stop'
                if tied: tag(nt,'tie',type=action)
                if k:
                    tag(nt,'type').text='quarter' if n>2 else 'eighth'
                    if n==6: tag(nt,'dot')
                    if q in (0,len(keys)-1):
                        mark=tag(nt,'notations')
                        if tied: tag(mark,'tied',type=action)
                        else: tag(mark,'slur',type=action,number='1')
    ET.indent(root)
    ET.ElementTree(root).write(here/'strings.musicxml',encoding='utf-8',xml_declaration=True)
def strings(tmp):
    write()
    def muse(*args):
        subprocess.run(['C:/Program Files/MuseScore 4/bin/MuseScore4.exe',*args],cwd=here,
            creationflags=subprocess.CREATE_NO_WINDOW,check=True,timeout=150)
    muse('-o',tmp/'sections.mscz','strings.musicxml')
    with zipfile.ZipFile(tmp/'sections.mscz') as src,zipfile.ZipFile(tmp/'orchestra.mscz','w') as dst:
        for key in src.namelist():
            data=src.read(key)
            if key=='audiosettings.json':
                settings=json.loads(data)
                tracks=[]
                for i,(inst,title) in enumerate(zip(['violins','violins','violas','violoncellos','contrabasses'],
                                                  ['Violins 1','Violins 2','Violas','Violoncellos','Contrabasses'])):
                    uid=str(91+i)
                    attrs=dict(museUID=uid,museCategory='Muse Strings',musePack='Muse Strings',
                               museVendorName='Muse',museName=title,playbackSetupData='strings.'+lines[i][1]+'.section')
                    meta=dict(id=uid,type='muse_sampler_sound_pack',vendor='MuseSounds',attributes=attrs)
                    tracks.append(dict(instrumentId=inst,partId=str(i+1),out=dict(balance=[-24,-10,8,22,10][i],fxChain={},volumeDb=[0,-1,-1,0,-2][i]),
                        soloMuteState=dict(mute=False,solo=False),**{'in':dict(resourceMeta=meta,unitConfiguration={})}))
                settings['tracks']=tracks
                data=json.dumps(settings).encode()
            dst.writestr(key,data)
    muse('--tracks-diff','strings.json','-o','strings.wav',tmp/'orchestra.mscz')
    tracks=json.loads((here/'strings.json').read_text(encoding='utf-8-sig'))['newTracks']
    print(tracks,flush=True)
    assert sum(t.get('category')=='Muse Strings' and 'solo' not in t['name'].lower() for t in tracks)==5
    assert [t['soundId'] for t in tracks if t['partId']!='999']==list(map(str,range(91,96)))
    p['export'].__globals__['here']=here
    p['export']('bass',p['bass'][:12]+['-10']*8+p['bass'][20:],tmp)
if 'strings' in sys.argv: strings(Path(sys.argv[-1]))

def mix():
    def read(name):
        x,r=sf.read((prev if name=='flute' else here)/(name+'.wav'))
        assert r==sr and len(x)>=N-sr
        return np.pad(x[:N],((0,max(N-len(x),0)),(0,0)))
    def curve(points):
        return np.interp(np.arange(N)/sr,*np.array(points).T)[:,None]
    def at(i,p):
        if 12<=i<20:
            return 24.9+a['starts'][i-12]+p*.1*(a['starts'][i-11]-a['starts'][i-12])
        return T[i]+(T[i+1]-T[i])*p/10
    space=old['take']['space']
    water=curve([(16,0),(23,1),(40,1),(49,0)])
    # Full original takes, with a shorter late decay on crowded beats.
    _,lead=old['lead']()
    dry=old['lead'](dry_only=True)
    late=match(space(dry),-30.5)
    out=np.zeros((N,2))
    ch=round(T[24]*sr)
    out[:len(lead)]=lead+a['harp'](True)
    decay=np.ones((len(lead),1))
    for t in [0,.37,.73,3.71,4.07,4.43,7.5,7.86,8.23,9.32,10.45,11.21,11.58,11.95]:
        dt=np.arange(len(lead))/sr-t
        decay[:,0]*=1-.36*np.exp(-((dt-.06)/.16)**2)
    out[ch:ch+len(lead)]=1.22*(lead-late*(1-decay))
    # Ripple figures thin out under the resting bass flute.
    bars=[
      '43 50 59 62','41 48 53 57','38 45 52 57','45 52 55',
      '38 45 53','36 43','43 50 59','38 45 53',
      '41 48','43 50 53','45 52','38 45 53',
      '41 48 57 60','43 50 59 62','45 52 57 62','45 52 55 64',
      '38 45 53 57','43 50 55','43 50 59 62 69','38 45 53 57',
      '41 48 53 60','43 50 55 62','45 52 55 60 64','38 45 53 57',
      '45 52 55','38 45 53 62']
    h=np.zeros_like(out)
    rr={}
    def pluck(t,k,v):
        note='C C# D D# E F F# G G# A A# B'.split()[k%12]+str(k//12-2)
        rr[k]=3-rr.get(k,2)
        x,r=sf.read(Path('production/.local/instruments/Harp/Samples')/f'EWHarp_Normal_{note}_v2_RR{rr[k]}.wav',always_2d=True)
        assert r==sr
        start=round(t*sr)
        power=abs(x).max(axis=1)
        x=x[max(0,int(np.argmax(power>.04*power.max()))-140):][:min(N-start,4*sr)]
        x*=.084/np.sqrt(np.mean(x[:sr//6]**2))*(v/64)**1.38
        x*=np.exp(-np.maximum(np.arange(len(x))/sr-.55,0)/(.6 if t<67 else 1.1))[:,None]
        h[start:start+len(x)]+=x
    for i,line in enumerate(bars,8):
        keys=list(map(int,line.split()))
        positions={2:[0,6],3:[0,4,7],4:[0,2,5,8],5:[0,2,4,6,8]}[len(keys)]
        if i in (24,25,28,29): positions=[0,4]
        for j,(pos,k) in enumerate(zip(positions,keys)):
            v=np.interp(i,[8,11,13,19,23,24,28,31,33],[54,39,38,42,65,59,66,51,39])
            pluck(at(i,pos)+.015,k,v*[1,.81,.9,1,.94][j])
        if i in (24,25,28,29):
            p=0
            for j,token in enumerate(a['theme'][i-24].split()):
                if token[0]!='-':
                    pluck(at(i,p)+.034,a['keys'][token[0]],a['levels'][i-24][j]*1.24)
                p+=int(token[1:])
    h=match(h,-28)
    piano=old['src']['piano']['render']([(at(i,p),1.7,k,v) for i,p,k,v in
          [(11,6,69,48),(13,5,67,42),(15,4,69,41),(16,7,69,37),
           (18,4,64,42),(19,6,62,42),(20,3,69,39)]],int(T[-1])+4)[:N]
    piano=match(piano,-31)
    h+=piano
    # Soften the plucked transients underwater while retaining pitch.
    soft=h.copy()
    for j in range(1,11):
        soft+=np.roll(h,j,axis=0)
    h=h*(1-.78*water)+soft/11*.78*water
    out+=h+match(space(h),-41)*(1+1.55*water)
    b=match(read('bass'),-29)
    b*=curve([(0,.68),(8,.68),(14,.55),(17,.8),(22,.93),(24,1.05),(40,1.12),
              (43,1.02),(48,.95),(50,.88),(57,.86),(59,.74),(65,.72),(68,.9)])
    out+=b+match(space(b),-39)*(1+.45*water)
    f=match(read('flute'),-30)
    out+=f+match(space(f),-36)
    # Same uncut performance as the surface. Diffuse, dark reflections
    # smudge the attacks without shifting the pitches or the phrasing.
    def submerged(x):
        size=1<<(len(x)+sr*4).bit_length()
        freq=np.fft.rfftfreq(size,1/sr)[:,None]
        def filter_band(z,hz):
            return np.fft.irfft(np.fft.rfft(z,size,axis=0)/(1+(freq/hz)**5),axis=0)[:len(z)]
        direct=filter_band(x,1280)
        t=np.arange(len(x))/sr
        fog=np.zeros_like(x)
        for j,delay in enumerate([.038,.083,.142,.212,.292,.39]):
            u=t-delay-.003*np.sin(t*(1.45+j*.36))
            for c in range(2):
                fog[:,c]+=np.interp(u,t,direct[:,(c+j)%2],left=0)*(.82**j)
        fog=filter_band(fog,1050)
        tail=filter_band(space(direct+fog*.34),1180)
        return match(match(direct,-27)+match(fog,-29)+match(tail,-25),-25)
    wet=submerged(dry)
    w=round(24.9*sr)
    out[w:w+len(wet)]+=wet
    strings,r=sf.read(here/'strings.wav')
    assert r==sr and len(strings)>22*sr
    start=round(T[23]*sr)
    strings=match(np.pad(strings,((0,(-len(strings))%(sr//10)),(0,0))),-25.5)
    # Bring the quiet fourth bar forward and leave room for the high winds.
    strings*=np.interp(np.arange(len(strings))/sr,[0,2,6,7.6,8.9,9.4,14,16,18,22],
                       [1.6,1.1,1.1,1.45,1.45,.95,.95,1.25,1.1,.8])[:,None]
    out[start:]+=strings[:N-start]
    width=curve([(0,.93),(16,.93),(23,.73),(41,.73),(47,.9),(50,.8),(72,.8)])
    out=width*out+(1-width)*out.mean(axis=1,keepdims=True)
    out[-sr:]*=np.linspace(1,0,sr)[:,None]
    out=match(out,-20)
    assert abs(out).max()<.97
    for ext in ['wav','mp3']:
        path=here/('A15.'+ext)
        sf.write(path,out,sr,subtype='PCM_24' if ext=='wav' else None)
        x,r=sf.read(path)
        print(ext,loud(x),abs(x).max(),np.corrcoef(x.T)[0,1],
              [round(loud(x[round(T[i]*sr):round(T[j]*sr)]),2) for i,j in [(0,8),(8,12),(12,20),(20,24),(24,32)]])
        assert r==sr and x.shape==out.shape and abs(loud(x)+20)<.2 and abs(x).max()<.98
        assert np.corrcoef(x.T)[0,1]>.5 and all(x[i*sr:(i+1)*sr].std()>.0006 for i in range(69))

if 'mix' in sys.argv:
    mix()
