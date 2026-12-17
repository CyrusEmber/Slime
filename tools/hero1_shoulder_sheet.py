from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import numpy as np
root = Path(__file__).resolve().parents[1]
out = root / 'assets/models/production/hero1/work/hero1_shoulders_v11'
ref = Image.open(root / 'assets/models/production/hero1/reference/shoulder_v11/original/shoulder.jpg').convert('RGB')
font=ImageFont.truetype('C:/Windows/Fonts/msyh.ttc',24)
page=Image.new('RGB',(1440,1966),'white')
pen=ImageDraw.Draw(page)
for i,title in enumerate(['新参考','调整前   V10','调整后   V11']):
    pen.rectangle((480*i,0,480*i+479,45),'#333132')
    pen.text((480*i+240,22),title,font=font,anchor='mm',fill='#fff4e4')
for row,(view,box) in enumerate(zip(['Front','Right','Back','Top'],[(20,0,650,560),(638,0,1254,560),(0,613,628,1173),(627,624,1254,1184)])):
    pic=ref.crop(box)
    pic.thumbnail((480,480),Image.Resampling.LANCZOS)
    page.paste(pic,((480-pic.width)//2,46+480*row+(480-pic.height)//2))
    for col,v in enumerate((10,11),1):
        img=Image.open(out/f'V{v}-{view}.png').convert('RGBA')
        alpha=np.array(img)[:,:,3]>128
        pts=np.argwhere(alpha)
        y,x=pts.min(0);h,w=pts.max(0)-pts.min(0)+1
        print(view,v,'size mm',round(w*247/640,1),round(h*247/640,1),'ratio',round(w/h,3))
        img=img.resize((480,480),Image.Resampling.LANCZOS)
        page.paste(img,(480*col,46+480*row),img)
    pen.line((0,45+480*row,1440,45+480*row),fill='#e2dfda')
page.save(out/'Comparison.png')
page.thumbnail((990,1390),Image.Resampling.LANCZOS)
page.save(out/'Preview.png')
fit=Image.new('RGB',(1280,640),'#f8f7f5')
for i,v in enumerate((10,11)):
    pic=Image.open(out/f'V{v}-Fit.png').convert('RGBA')
    fit.paste(pic,(i*640,0),pic)
fit.save(out/'Fit.png')
