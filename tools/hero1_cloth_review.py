"""Compare GPU captures with the matching camera in the previous fitting."""
from pathlib import Path
import subprocess
import sys
import os

import imageio_ffmpeg
import numpy as np
from PIL import Image, ImageDraw, ImageFont

root = Path(__file__).resolve().parents[1]
out = Path(os.environ['SLIME_CLOTH_CAPTURE'])
baseline = Path(sys.argv[1])
art = root / 'ref/models/hero1/artwork/定稿四视图-V3'
font = ImageFont.truetype('msyh.ttc', 21)
frames = range(0, 420, 4)


def panel(i, ref=None):
    shot = Image.open(out / f'take_{i:03}.png').convert('RGB')
    with Image.open(baseline / f'take_{i:03}.png') as old:
        assert shot.size == (480, 800) and old.size in [shot.size, (1440, 800)]
        before = (old if old.size == shot.size else old.crop((480, 0, 960, 800))).convert('RGB')
    images = [('修复前', before), ('修复后', shot)]
    if ref:
        image = Image.open(art / ref).convert('RGB')
        scale = 1.15 if 'front' in ref else 1.2
        foot = 1368 if 'front' in ref else 1416
        image = image.transform((480, 800), Image.Transform.AFFINE,
                                (scale * 1.65, 0, 512 - 396 * scale, 0, scale * 1.65, foot - 1238 * scale),
                                Image.Resampling.BICUBIC)
        images.insert(0, ('定稿参考', image))
    board = Image.new('RGB', (480 * len(images), 888), '#161518')
    draw = ImageDraw.Draw(board)
    for column, (label, image) in enumerate(images):
        board.paste(image, (480 * column, 46))
        draw.text((480 * column + 18, 8), label, font=font, fill='#f3dfbf')
    cue = next(label for end, label in [(30, '静止'), (120, '行走'), (173, '急停'),
                                         (249, '转身与抬头'), (325, '阵风'), (420, '落定')] if i < end)
    draw.text((18, 853), f'HERO 1     /     {i / 60:.2f} s     /     {cue}', font=font, fill='#f3dfbf')
    return board


def compare_upper():
    frames_upper = []
    outlines = []
    for frame in range(60, 420, 4):
        board = Image.new('RGB', (960, 526), '#161518')
        draw = ImageDraw.Draw(board)
        for col, (folder, label) in enumerate([(baseline, '修复前'), (out, '修复后')]):
            with Image.open(folder / f'run/run_{frame:03}.png') as image:
                assert image.size == (1280, 720)
                if 144 <= frame <= 200:
                    r, g, b = np.asarray(image.crop((500, 32, 665, 210)).convert('RGB'), dtype=float).T
                    red = (r > 1.45 * g) & (r > 48) & (r < 170) & (b > .78 * g) & (b < 1.45 * g)
                    if col == 0:
                        crown = np.flatnonzero(red.any(axis=0))[0]
                    outline = np.where(red, np.arange(len(red))[:, None], -1).max(axis=0)
                    outlines.append(outline[crown + 46:crown + 102])
                crop = image.crop((460, 18, 780, 338)).resize((480, 480), Image.Resampling.LANCZOS)
            board.paste(crop, (480 * col, 46))
            draw.text((480 * col + 18, 8), label, font=font, fill='#f3dfbf')
        frames_upper.append(board)
    edges = np.array(outlines).reshape(-1, 2, 56)
    delta = edges[:, 1] - edges[:, 0]
    for part, band in [('hood', slice(0, 22)), ('mantle', slice(37, 56))]:
        valid = (edges[:, :, band] >= 0).all(axis=1)
        shift = np.nanmedian(np.where(valid, delta[:, band], np.nan), axis=1)
        print(part, 'matched silhouette shift (px)', np.nanmin(shift), np.nanmax(shift))
        assert np.isfinite(shift).all() and np.ptp(shift) >= 1, part
    frames_upper[8].save(out / 'upper.jpg', quality=95)
    frames_upper[0].save(out / 'upper.gif', save_all=True, append_images=frames_upper[1:],
                         duration=[70, 60, 70] * 30, loop=0)


# A cleaned workspace retains keyframes and the encoded review only.
# Check both sequences before replacing any review output.
for folder in (baseline, out):
    missing = [i for i in frames if not (folder / f'take_{i:03}.png').is_file()]
    if missing:
        raise FileNotFoundError(f'Recapture {len(missing)} missing cloth frames in {folder} before encoding')

for frame, side in [(4, '04-back'), (416, '01-front')]:
    panel(frame, side + '.png').save(out / (side + '.jpg'), quality=95)
panel(92).save(out / 'walk.jpg', quality=95)
if (baseline / 'run/run_000.png').is_file() and (out / 'run/run_000.png').is_file():
    compare_upper()
with subprocess.Popen([imageio_ffmpeg.get_ffmpeg_exe(), '-loglevel', 'error', '-y', '-f', 'rawvideo',
                       '-pix_fmt', 'rgb24', '-s', '960x888', '-r', '15', '-i', '-', '-an',
                       '-vcodec', 'libx264', '-pix_fmt', 'yuv420p', '-crf', '16', '-movflags', '+faststart',
                       str(out / 'motion.mp4')], stdin=subprocess.PIPE) as encoder:
    for frame in frames:
        encoder.stdin.write(panel(frame).tobytes())
    encoder.stdin.close()
    assert encoder.wait() == 0
assert imageio_ffmpeg.count_frames_and_secs(str(out / 'motion.mp4'))[0] == len(frames)
data = np.loadtxt(out / 'motion.csv', delimiter=',', skiprows=1)
assert data.shape == (420, 7) and np.isfinite(data).all()
assert np.array_equal(data[:, 0], np.arange(420))
assert data[:, 4].max() <= .001 and data[:, 5].min() >= 0 and data[:, 6].max() <= .05
print('pin mm, min gap mm, max width delta %', data[:, 4].max() * 1000,
      data[:, 5].min() * 1000, data[:, 6].max() * 100)
