from pathlib import Path
import subprocess
import imageio_ffmpeg
from PIL import Image
import numpy as np

out = Path(__file__).resolve().parents[1] / 'hero1_cloth_v3/run'
log = np.loadtxt(out/'stride.csv', delimiter=',')
assert log.shape == (450, 9) and np.isfinite(log).all()
assert log[:, 8].max() <= .2 and log[:, 7].min() >= 0 and log[:, 6].max() <= .001
assert np.max(log[:, 2]) >= 2 and abs(log[-1, 5]) < .005
assert all((out/f'run_{i:03}.png').is_file() for i in range(450))
ff = imageio_ffmpeg.get_ffmpeg_exe()
subprocess.run([ff, '-loglevel','error','-y','-framerate','60','-i',str(out/'run_%03d.png'),'-frames:v','450','-c:v','libx264','-crf','15','-pix_fmt','yuv420p','-movflags','+faststart',str(out/'run.mp4')],check=True)
assert imageio_ffmpeg.count_frames_and_secs(str(out/'run.mp4')) == (450,7.5)
frames = []
for i in range(0,450,4):
    with Image.open(out/f'run_{i:03}.png') as im:
        frames.append(im.resize((640,360),Image.Resampling.LANCZOS))
palette = Image.new('RGB',(640,360*8))
for i in range(8):
    palette.paste(frames[10+i*13],(0,i*360))
palette = palette.quantize(256)
frames = [im.quantize(palette=palette,dither=Image.Dither.NONE) for im in frames]
frames[0].save(out/'run.gif',save_all=True,append_images=frames[1:],duration=[70,60,70]*37+[70,30],loop=0,optimize=False)
with Image.open(out/'run.gif') as im:
    assert im.n_frames >= 105
    print(im.n_frames)
print('mp4, gif', [(out/name).stat().st_size for name in ['run.mp4','run.gif']])
