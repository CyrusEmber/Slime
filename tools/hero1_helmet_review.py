"""Run with system Python after both Blender passes."""
from pathlib import Path
import sys

from PIL import Image, ImageDraw, ImageFont

root = Path(__file__).resolve().parents[1]
previous = root / 'assets/models/production/hero1/work/hero1_helmet_v3'
out = root / 'assets/models/production/hero1/work/hero1_helmet_v4'
art = root / 'ref/art-direction/传奇/Ashen Pilgrim/Tripo-v5-final-HD'
version = 'Draft' if '--draft' in sys.argv else 'After'
anchors = [
    ('Front','正面',468.5,52+82.6*1.344,1.344),
    ('Left','左侧',472,54+82.6*1.35,1.35),
    ('Right','右侧',482,41+82.6*1.41,1.41),
    ('Back','背面',466.5,51+82.6*1.359,1.359),
    ('Top','俯视',887,405,2.46)]
size = 440
bar = 40
font = ImageFont.truetype('msyh.ttc',19)


def photo(name, prefix, dims):
    path = previous/'After-{}.png'.format(name) if prefix == 'Before' else out/f'{prefix}-{name}.png'
    image = Image.open(path).convert('RGBA')
    paper = Image.new('RGB',image.size,'#faf8f8')
    paper.paste(image,mask=image.getchannel('A'))
    return paper.resize(dims,Image.Resampling.LANCZOS)


def row(images, labels):
    w,h = images[0].size
    strip = Image.new('RGB', (len(images)*w,h+bar),'#222831')
    draw = ImageDraw.Draw(strip)
    for i,(image,text) in enumerate(zip(images,labels)):
        x = w*i
        if i == 2:
            draw.rectangle((x,0,x+w,bar),fill='#1c4748')
        draw.text((x+16,6),text,font=font,fill='#faf1dd')
        strip.paste(image,(x,bar))
    return strip


sheet = Image.new('RGB',(size*4,(size+bar)*5))
for i, (name, label, x, y, scale) in enumerate(anchors):
    image = Image.open(next(art.glob(f'0{i+1}-*.png'))).convert('RGB')
    half = scale*106
    ref = image.transform((size,size), Image.Transform.EXTENT, (x-half,y-half,x+half,y+half),
                          Image.Resampling.BICUBIC,fillcolor='#faf8f8')
    before = photo(name,'Before',ref.size)
    after = photo(name,version,ref.size)
    strip = row([ref,before,after,Image.blend(ref,after,.5)],
                ['V5 原画   /   '+label,'头甲 V3   /   修改前','头甲 V4   /   修改后','原画叠图   /   50%'])
    if name in ('Back','Top'):
        box = (160,50,740,810) if name == 'Back' else (160,115,740,795)
        ref_crop = image.transform((900,900), Image.Transform.EXTENT, (x-half,y-half,x+half,y+half),
                                   Image.Resampling.BICUBIC,fillcolor='#faf8f8').crop(box)
        crops = [photo(name, key, (900,900)).crop(box) for key in ('Before',version)]
        row([ref_crop,*crops], ['V5 原画','V3 修改前','V4 修改后']).save(out/f'{version}-{name}-Detail.png')
        if name == 'Top':
            closeups = [p.crop((118,515,462,660)).resize((516,218),Image.Resampling.LANCZOS)
                        for p in [ref_crop,*crops]]
            row(closeups, ['V5 眉心','V3 修改前','V4 修改后']).save(out/f'{version}-Brow.png')
    sheet.paste(strip, (0,i*(size+bar)))
    strip.save(out/f'{version}-Compare-{name}.png')
sheet.save(out/f'{version}-Five.png')
review = sheet.crop((0,3*(size+bar),3*size,5*(size+bar)))
review.save(out/f'{version}-Review.png')
with Image.open(out/f'{version}-Brow.png') as brow:
    height = round(brow.height * review.width / brow.width)
    layout = Image.new('RGB', (review.width, review.height + height))
    layout.paste(review)
    layout.paste(brow.resize((review.width,height),Image.Resampling.LANCZOS), (0,review.height))
    layout.save(out/f'{version}-Layout.png')
fit = [photo('Fit',key,(800,640)) for key in ('Before',version)]
row(fit,['头甲 V3   /   修改前','头甲 V4   /   修改后']).save(out/f'{version}-Assembly.png')
