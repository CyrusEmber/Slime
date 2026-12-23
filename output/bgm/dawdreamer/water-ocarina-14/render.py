"""A14. Full Peruvian take from A11, Muse Woodwinds 122/119.
Harp and Salamander sample credits and licenses as in A09/render.py.
"""
from pathlib import Path
import json,runpy,subprocess,sys,zipfile
import xml.etree.ElementTree as ET
import numpy as np
import soundfile as sf
here=Path(__file__).resolve().parent
base=here.parent/'water-ocarina-11'
a=runpy.run_path(str(base/'render.py'))
old,sr,match,loud=(a[k] for k in ('old','sr','match','loud'))
dur=list(np.diff(a['starts']))
T=np.cumsum([0]+dur+[1.96,2,2.12,2.32]+[2.36,2.34,2.28,2.42]*2+
            [2.14,2.04,1.98,1.84]+dur+[2.2,2.6])
N=round((T[-1]+3)*sr)
rest='-10'
bass=a['flute']+[
 'B4 A2 G2 -2','-2 F4 E4','D6 A2 G2','E4 -6',
 'D4 A2 c2 A2','B6 G2 -2','D4 A2 d2 c2','A6 -4',
 'F4 G2 A2 F2','G4 A2 B2 G2','c4 A2 G2 E2','D6 -4',
 'F4 A2 c4','B4 G2 -4','A4 d2 e2 B2','A4 E2 -4',
 'D6 -4','C4 G2 A2 -2','G4 D4 -2','D6 -4',
 'F4 A2 c4','G4 B2 d4','A4 E2 G2 -2','D8 -2',rest,'D6 -4']
fl=[rest]*34
for i,line in [(8,'-2 d2 e2 B4'),(22,'-4 A2 d2 e2'),(32,'-2 A2 E2 D4')]:
    fl[i]=line

def export(name,lines,scratch):
    low=name=='bass'
    title,uid,inst=('Bass Flute','122','bass-flute') if low else ('Flute','119','flute')
    root=ET.parse(base/'bass.musicxml').getroot()
    part=root.find('part')
    attr=part[0].find('attributes')
    if not low:
        attr.remove(attr.find('transpose'))
        for key in ('part-name','instrument-name'):
            root.find('.//'+key).text=title
        root.find('.//instrument-sound').text='wind.flutes.flute'
    part[:]=[]
    tag=ET.SubElement
    assert len(lines)==len(T)-1
    for i,line in enumerate(lines):
        bar=tag(part,'measure',number=str(i+1))
        if i==0: bar.append(attr)
        direction=tag(bar,'direction')
        tag(tag(direction,'direction-type'),'words').text=' '
        tag(direction,'sound',tempo=str(round(150/(T[i+1]-T[i]),6)))
        dyn={1:'p',5:'mp',7:'p',10:'pp',12:'mp',15:'p',16:'mp',19:'p',22:'mp',24:'p',28:'mf',31:'p',33:'pp'} if low else {8:'p',22:'mp',32:'pp'}
        if i in dyn:
            tag(tag(tag(tag(bar,'direction',placement='below'),'direction-type'),'dynamics'),dyn[i])
        tokens=line.split()
        active=[j for j,v in enumerate(tokens) if v[0]!='-']
        assert sum(int(v[1:]) for v in tokens)==10
        for j,v in enumerate(tokens):
            k,n=v[0],int(v[1:])
            note=tag(bar,'note')
            if k=='-':
                tag(note,'rest',**({'measure':'yes'} if n==10 else {}))
            else:
                pitch=tag(note,'pitch')
                tag(pitch,'step').text=k.upper()
                tag(pitch,'octave').text=str(a['keys'][k]//12-1)
            tag(note,'duration').text=str(n)
            if n<10:
                tag(note,'type').text={2:'eighth',4:'quarter',6:'quarter',8:'half'}[n]
                if n==6: tag(note,'dot')
            if len(active)>1 and j in (active[0],active[-1]):
                marks=tag(note,'notations')
                tag(marks,'slur',type='start' if j==active[0] else 'stop',number='1')
                if j==active[-1] and tokens[-1][0]=='-':
                    tag(tag(marks,'articulations'),'breath-mark')
    ET.indent(root)
    xml=here/(name+'.musicxml')
    ET.ElementTree(root).write(xml,encoding='utf-8',xml_declaration=True)
    def muse(*args):
        subprocess.run(['C:/Program Files/MuseScore 4/bin/MuseScore4.exe',*args],cwd=here,
                       creationflags=subprocess.CREATE_NO_WINDOW,check=True,timeout=160)
    src=scratch/(name+'.mscz')
    mapped=scratch/(name+'-mapped.mscz')
    muse('-o',src,xml)
    attrs=dict(museUID=uid,museCategory='Muse Woodwinds',musePack='Muse Woodwinds',
               museVendorName='Muse',museName=title if low else 'Flute 2',
               playbackSetupData='winds.flute.bass' if low else 'winds.flute')
    meta=dict(id=uid,type='muse_sampler_sound_pack',vendor='MuseSounds',attributes=attrs)
    with zipfile.ZipFile(src) as z,zipfile.ZipFile(mapped,'w') as target:
        for entry in z.namelist():
            data=z.read(entry)
            if entry=='audiosettings.json':
                settings=json.loads(data)
                settings['tracks']=[dict(instrumentId=inst,partId='1',out=dict(balance=0,fxChain={},volumeDb=0),
                    soloMuteState=dict(mute=False,solo=False),**{'in':dict(resourceMeta=meta,unitConfiguration={})})]
                data=json.dumps(settings).encode()
            target.writestr(entry,data)
    report=here/(name+'.json')
    muse('--tracks-diff',report,'-o',here/(name+'.wav'),mapped)
    tracks=json.loads(report.read_text(encoding='utf-8-sig'))['newTracks']
    print(tracks,flush=True)
    assert [(t.get('category'),t.get('soundId')) for t in tracks if t['partId']=='1']==[('Muse Woodwinds',uid)]

if 'winds' in sys.argv:
    for name,lines in [('flute',fl),('bass',bass)]:
        export(name,lines,Path(sys.argv[-1]))

def mix():
    def read(name):
        x,r=sf.read(here/(name+'.wav'))
        assert r==sr and len(x)>=N-sr
        return np.pad(x[:N],((0,max(N-len(x),0)),(0,0)))
    def curve(points):
        return np.interp(np.arange(N)/sr,*np.array(points).T)[:,None]
    def at(i,p):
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
      '38 45 53','43 50','38 45 52','41 48 52',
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
                    pluck(at(i,p)+.034,a['keys'][token[0]],a['levels'][i-24][j]*1.07)
                p+=int(token[1:])
    h=match(h,-28)
    piano=old['src']['piano']['render']([(at(i,p),1.7,k,v) for i,p,k,v in
          [(11,6,69,48),(13,5,74,42),(15,4,64,46),(16,7,69,37),
           (18,4,72,46),(19,6,62,42),(20,3,69,39)]],int(T[-1])+4)[:N]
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
    out=.93*out+.07*out.mean(axis=1,keepdims=True)
    out[-sr:]*=np.linspace(1,0,sr)[:,None]
    out=match(out,-20)
    assert abs(out).max()<.97
    for ext in ['wav','mp3']:
        path=here/('A14.'+ext)
        sf.write(path,out,sr,subtype='PCM_24' if ext=='wav' else None)
        x,r=sf.read(path)
        print(ext,loud(x),abs(x).max(),np.corrcoef(x.T)[0,1],
              [round(loud(x[round(T[i]*sr):round(T[j]*sr)]),2) for i,j in [(0,8),(8,12),(12,20),(20,24),(24,32)]])
        assert r==sr and x.shape==out.shape and abs(loud(x)+20)<.2 and abs(x).max()<.98
        assert np.corrcoef(x.T)[0,1]>.5 and all(x[i*sr:(i+1)*sr].std()>.0006 for i in range(69))

if 'mix' in sys.argv:
    mix()
