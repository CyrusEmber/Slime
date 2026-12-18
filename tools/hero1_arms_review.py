"""Run with system Python and Pillow after the two Blender passes."""
from pathlib import Path
import json
import sys
from PIL import Image, ImageDraw, ImageFont

root = Path(__file__).resolve().parents[1]
revision = int(sys.argv[1]) if len(sys.argv) > 1 else 12
out = root / f'production/.local/hero1/build/hero1_arms_v{revision}'
labels = ['V5 原画', f'V{revision-1}', f'V{revision}']
refs = root / 'ref/models/hero1/artwork/Tripo-v5-final-HD'
views = {
    'Front': ('01-front', 470, 540, 1.33),
    'Left': ('02-left', 502, 566, 1.34),
    'Right': ('03-right', 424, 589, 1.40),
    'Back': ('04-back', 467, 542, 1.34),
    'Top': ('05-top', 887, 445, 2.45),
}
font = ImageFont.truetype('C:/Windows/Fonts/msyh.ttc', 20)
background = (246, 244, 244)


def panels(images, headers, width):
    height = round(width*images[0].height/images[0].width)
    board = Image.new('RGB', ((width+3)*len(images)-3, height+46), '#202329')
    draw = ImageDraw.Draw(board)
    for i, (im, label) in enumerate(zip(images, headers)):
        x = i*(width+3)
        draw.text((x+16, 8), label, font=font, fill='#f8e7c9')
        board.paste(im.resize((width, height), Image.Resampling.LANCZOS), (x, 46))
    return board


def render(key, version):
    path = out/f'{version}-{key}.png'
    if version == 'Before' and not path.exists():
        path = out.parent/f'hero1_arms_v{revision-1}'/f'After-{key}.png'
    src = Image.open(path).convert('RGBA')
    dest = Image.new('RGB', src.size, background)
    dest.paste(src, mask=src.getchannel('A'))
    return dest


rows = []
for key, (filename, x, y, scale) in views.items():
    old, new = [render(key, v) for v in ('Before', 'After')]
    assert old.size == new.size
    art = Image.open(refs/(filename+'.png')).convert('RGB')
    k = scale/2
    ref = art.transform(new.size, Image.Transform.AFFINE, (k, 0, x-k*new.width/2, 0, k, y-k*new.height/2), Image.Resampling.BICUBIC, fillcolor=background)
    comparison = panels([ref, old, new], labels, min(780, new.width))
    comparison.save(out/f'Compare-{key}.png')
    overlay = Image.blend(ref, new, .5)
    overlay.save(out/f'Overlay-{key}.png')
    if key == 'Right':
        elbows = [im.crop((95, 190, 403, 471)) for im in (ref, old, new)]
        panels(elbows, labels, 390).save(out/'Elbow.png')
    if key == 'Front':
        crops = [im.crop((948, 189, 1468, 776)) for im in (ref, old, new)]
        panels(crops, labels, 420).save(out/'Review.png')
    rows.append(panels([ref, new, overlay], [f'V5   /   {key}', '双臂甲', '原画叠图   /   50%'], 472 if key in ('Left', 'Right') else 610))
board = Image.new('RGB', (max(r.width for r in rows), sum(r.height+8 for r in rows)), '#181a1e')
y = 0
for row in rows:
    board.paste(row, ((board.width-row.width)//2, y))
    y += row.height+8
board.save(out/'FiveViews.png')
board.thumbnail((1000, 1500))
board.save(out/'Preview.png')
panels([render('Detail', v) for v in ('Before', 'After')], labels[1:], 600).save(out/'Compare-Detail.png')
if revision in (5, 6, 7):
    record = dict(version=f'v{revision}', parent=f'v{revision-1}', status='candidate',
                  evidence=['tripo_v5/01-front', 'tripo_v5/02-left', 'hero1_arms_v4/Preview.png',
                            'hero1_arms_v4/Compare-Left.png', 'exports/arms-glb.png',
                            'body_6e4fc3ec4e59284d0f55:elbow_l', 'body_6e4fc3ec4e59284d0f55:wrist_l',
                            'hero1_arms_v4/sections.csv:740,700,665,635', f'hero1_arms_v{revision-1}/Hero1-Arms.blend'])
elif 8 <= revision <= 12:
    record = dict(version=f'v{revision}', parent=f'v{revision-1}', status='candidate',
                  evidence=['tripo_v5/03-right', 'hero1_arms_v7/Compare-Right.png',
                            'body_6e4fc3ec4e59284d0f55:elbow_l', 'body_6e4fc3ec4e59284d0f55:wrist_l',
                            'hero1_arms_v7/sections.csv:810-740', f'hero1_arms_v{revision-1}/Hero1-Arms.blend',
                            '20261218-000723-hero1-angle/original/Right.png',
                            '20261218-000723-hero1-angle/original/Sleeve.png',
                            '16ba05a3-90a0-44dc-97d7-5a598770106e_0.glb'])
if 5 <= revision <= 12:
    (out/'fit-evidence.json').write_text(json.dumps(record, indent=2)+'\n', encoding='utf-8')
