"""Run with system Python and Pillow after the two Blender passes."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

root = Path(__file__).resolve().parents[1]
out = root / 'assets/models/production/hero1/work/hero1_arms_v4'
refs = root / 'ref/art-direction/传奇/Ashen Pilgrim/Tripo-v5-final-HD'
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
        path = root/'assets/models/production/hero1/work/hero1_arms_v3'/f'After-{key}.png'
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
    comparison = panels([ref, old, new], ['V5 原画', 'V3 原角度', 'V4 角度校正'], min(780, new.width))
    comparison.save(out/f'Compare-{key}.png')
    overlay = Image.blend(ref, new, .5)
    overlay.save(out/f'Overlay-{key}.png')
    if key == 'Right':
        elbows = [im.crop((95, 190, 403, 471)) for im in (ref, old, new)]
        panels(elbows, ['V5 原画', 'V3 原角度', 'V4 角度校正'], 390).save(out/'Elbow.png')
    if key == 'Front':
        crops = [im.crop((948, 189, 1468, 776)) for im in (ref, old, new)]
        panels(crops, ['V5 原画', 'V3 原角度', 'V4 角度校正 · 正面局部'], 420).save(out/'Review.png')
    rows.append(panels([ref, new, overlay], [f'V5   /   {key}', '双臂甲', '原画叠图   /   50%'], 472 if key in ('Left', 'Right') else 610))
board = Image.new('RGB', (max(r.width for r in rows), sum(r.height+8 for r in rows)), '#181a1e')
y = 0
for row in rows:
    board.paste(row, ((board.width-row.width)//2, y))
    y += row.height+8
board.save(out/'FiveViews.png')
board.thumbnail((1000, 1500))
board.save(out/'Preview.png')
panels([render('Detail', v) for v in ('Before', 'After')], ['V3 原角度', 'V4 角度校正 · 斜侧面'], 600).save(out/'Compare-Detail.png')
