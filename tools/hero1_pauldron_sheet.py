from pathlib import Path
import sys

from PIL import Image, ImageDraw
from model_context import context

root = Path(__file__).resolve().parents[1]
back_only = '--back' in sys.argv
views = ['back'] if back_only else ['right','back','top','front']
versions = [arg for arg in sys.argv[1:] if arg != '--back']
records = [context(root,'hero1','shoulder_r',version,views,['silhouette','fit']) for version in versions]
roles = ['art','context','glb','render'] if len(records)==1 else ['art']+['render']*len(records)
size = 300 if len(records)==1 else 360
if back_only:
    size = 530
sheet = Image.new('RGB',(size*len(roles),len(views)*(size+20)),'#f8f7f6')
draw = ImageDraw.Draw(sheet)
for row,view in enumerate(views):
    for col,role in enumerate(roles):
        record = records[max(0,col-1)] if len(records)>1 else records[0]
        entry = next(item for item in record['images'] if item['role']==role and item['view']==view)
        image = Image.open(root/entry['path']).convert('RGBA')
        image.thumbnail((size,size))
        top = row*(size+20)
        sheet.paste(image,(col*size+(size-image.width)//2,top+20+(size-image.height)//2),image)
        draw.text((col*size+12,top+4),view.upper()+'   /   '+(record['revision'] if role=='render' else role),fill='#303543')
prefix = 'hero1-back-' if back_only else 'hero1-'
sheet.save(root/'screenshots'/(prefix+'-'.join(versions)+'.png'))
