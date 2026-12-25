"""Listening transcription for the supplied 89.09-second recording. Times in seconds."""
from analyze import root, file, key
import csv,runpy,subprocess,imageio_ffmpeg,mido
import numpy as np
import soundfile as sf

ff=imageio_ffmpeg.get_ffmpeg_exe()
events=[]
def put(track,section,t,end,k,v,certainty):
    assert 0<=t<end<=89.09
    events.append((round(t,3),round(end,3),track,section,k,v,certainty))
# Inferred sustain lengths, no claim about pedal up or exact string divisi.
F=[41,48,53,57,62,64]
C=[36,43,52,59,62,64]
rolls=[
[.223,.297,.373,.455,.527,.632],
[3.707,3.865,3.965,4.038,4.127,4.215],
[9.05,9.60,10.06,10.40,10.69,10.99],
[12.76,13.19,13.60,13.91,14.18,14.52],
[16.61,17.03,17.43,17.73,17.99,18.29],
[19.98,20.43,20.86,21.14,21.40,21.70],
[23.40,23.84,24.27,24.58,24.84,25.16],
[26.89,27.33,27.75,28.08,28.36,28.69],
[30.41,30.86,31.28,31.60,31.87,32.19],
[33.90,34.33,34.75,35.05,35.32,35.62],
[37.28,37.71,38.14,38.45,38.71,39.03],
[40.73,41.17,41.62,41.95,42.23,42.5],
[73.559,74.109,74.569,74.909,75.199,75.499],
[77.285,77.715,78.125,78.435,78.705,79.045],
[81.122,81.56,81.993,82.283,82.563,82.879],
[84.591,85.027,85.484,85.923,86.097,86.54]]
for j,row in enumerate(rolls):
    label=['序奏快','序奏慢','主题一','主题二','主题三','主题四','尾声一','尾声二'][j//2]
    end={1:8.35,11:44.87,15:89.03}.get(j,rolls[(j+1)%16][0]-.05)
    for i,(t,k) in enumerate(zip(row,C if j%2 else F)):
        put(1,label,t,end,k,[54,49,51,49,53,57][i]-(10 if j>13 else 0),
            '较高' if j<4 or j in (12,13) else '中')
    # One supporting pad per harmonic change, simplified from the mix.
    anchor=row[0]+(1.24 if j<2 else 1.04)
    for i,k in enumerate(([36,43,55,59] if j%2 else [41,48,57,60])):
        put(2,label,anchor+i*.045,end-.16,k,31 if j<14 else 23,'推定')
def tune(label,start,sequence,end):
    for i,(t,k) in enumerate(sequence):
        stop=sequence[i+1][0] if i+1<len(sequence) else end
        put(0,label,t,stop-.018,k,66 if k>=83 else 61,'中' if t<start or k==85 else '较高')
for j,(d,e,high,cs,c,b,tail,stop) in enumerate([
(14.61,15.53,16.63,17.83,18.05,18.32,[(21.29,81),(21.76,79)],22.37),
(22.74,23.05,23.53,24.75,24.97,25.24,[(26.73,84),(27.03,83)],29.09),
(29.66,30.04,30.54,31.68,31.95,32.18,[(35.10,81),(35.62,79)],36.23),
(36.50,36.94,37.33,38.56,38.85,39.05,[(40.34,88),(40.74,83)],44.24)]):
    tune('主题'+'一二三四'[j],high,[(d,74),(e,76),(high,86),(cs,85),(c,84),(b,83)]+tail,stop)
for i,(seq,end) in enumerate([
([(45.23,81),(46.06,76),(48.52,74),(49.32,79)],52.04),
([(52.27,81),(53.14,76),(55.76,83),(56.66,79)],59.14),
([(59.21,81),(60.14,76),(62.72,74),(63.51,79)],65.98),
([(66.0,84),(66.79,79),(69.25,77),(70.08,79)],72.85)]):
    tune('展开'+'一二三四'[i],seq[0][0],seq,end)
# The clearest bass and upper chord tones, reduced to a playable pad.
chords=[
(45.4,48.68,[41,53,57,64,69]),(48.68,52.26,[43,50,55,59,62]),
(52.38,55.84,[41,53,57,60,64]),(55.84,57.46,[43,52,55,59]),
(57.46,59.31,[40,52,59,67]),(59.31,60.24,[40,48,53,57,60]),
(60.24,62.77,[41,48,57,60,64]),(62.77,66.06,[43,50,55,59,62]),
(66.06,69.45,[44,51,56,60,67]),(69.45,73.16,[46,50,58,62,65,67])]
for i,(t,end,notes) in enumerate(chords):
    for k in notes:
        put(2,'展开和声'+str(i+1),t,end,k,39 if i<5 else 47,'中' if k==notes[0] else '推定')
events.sort()
tracks=['主旋律','钢琴琶音','低音与和声缩编']
with (root/'notes.csv').open('w',encoding='utf-8-sig',newline='') as f:
    out=csv.writer(f)
    out.writerow(['起秒','止秒估计','声部','乐句','音名','MIDI','音高把握','试听力度'])
    for t,u,l,s,k,v,q in events:out.writerow([t,u,tracks[l],s,key(k),k,q,v])
mid=mido.MidiFile(ticks_per_beat=1000)
for layer,name in enumerate(['Lead','Piano','Bass and harmony reduction']):
    tr=mid.add_track(name)
    tr.append(mido.MetaMessage('set_tempo',tempo=1000000))
    es=[]
    for t,u,l,s,k,v,q in events:
        if l!=layer:continue
        es.extend([(round(t*1000),1,k,v),(round(u*1000),0,k,0)])
    prev=0
    for tick,on,k,v in sorted(es):
        tr.append(mido.Message('note_on' if on else 'note_off',note=k,velocity=v,channel=layer,time=tick-prev))
        prev=tick
    tr.append(mido.MetaMessage('end_of_track',time=89090-prev))
mid.save(root/'study.mid')
assert abs(mido.MidiFile(root/'study.mid').length-89.09)<.001
# All-piano listening reduction. Extend the piano sample range at the high end.
bank=runpy.run_path(str(root.parent/'water-motif-02/render.py'))
sr=bank['SR']
def play(layer):
    data=np.zeros((round(89.09*sr),2))
    for t,u,l,s,k,v,q in events:
        if l!=layer:continue
        src=bank['sample'](min(k,84))
        n=round(t*sr)
        length=min(len(data)-n,round((u-t+.2)*sr))
        pos=np.arange(length)*2**((k-min(k,84))/12)
        wav=np.column_stack([np.interp(pos,np.arange(len(ch)),ch,right=0) for ch in src.T])
        decay=min(length,round((.22 if l==0 else .48)*sr))
        wav[-decay:]*=np.linspace(1,0,decay)[:,None]**2
        data[n:n+length]+=wav*(v/80)**1.55
    return data/np.max(abs(data))
def save(name,x):
    x=x/max(.01,np.max(abs(x)))*.8
    assert np.isfinite(x).all() and x.std()>.005
    proc=subprocess.run([ff,'-v','error','-y','-f','f32le','-ar',str(sr),'-ac','2','-i','-','-q:a','2',str(root/(name+'.mp3'))],input=x.astype('<f4').tobytes(),check=True)
lead,piano,pad=[play(i) for i in range(3)]
save('reduction',lead+.72*piano+.36*pad)
save('melody',lead[14*sr:73*sr])
save('arpeggios',piano[:round(16.6*sr)])
print(len(events),[sum(r[2]==j for r in events) for j in range(3)])
