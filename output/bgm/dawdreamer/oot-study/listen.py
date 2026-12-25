from analyze import root,file
import csv,base64,json,imageio_ffmpeg,subprocess
data=list(csv.DictReader((root/'notes.csv').open(encoding='utf-8-sig')))
notes=[[float(r['起秒']),float(r['止秒估计']),r['声部'],r['乐句'],r['音名'],r['音高把握']] for r in data]
def encode(b):return 'data:audio/mpeg;base64,'+base64.b64encode(b).decode()
orig=subprocess.check_output([imageio_ffmpeg.get_ffmpeg_exe(),'-v','error','-i',str(file),'-vn','-codec:a','libmp3lame','-b:a','192k','-f','mp3','-'])
songs=[encode(orig)]+[encode((root/(f+'.mp3')).read_bytes()) for f in ['reduction','melody','arpeggios']]
tpl=(root/'listen.template').read_text(encoding='utf-8')
(root/'listen.html').write_text(tpl.replace('NOTESDATA',json.dumps(notes,ensure_ascii=False)).replace('AUDIODATA',json.dumps(songs)),encoding='utf-8')
