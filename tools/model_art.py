"""Registered design views with original-pixel crops and context."""
import json
from math import ceil, floor
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageOps

if __package__:
    from .model_board import ART, HERO_CROPS
    from .model_records import PRODUCTION, digest, local
    from .model_body import key
    from .model_spatial import write_record
else:
    from model_board import ART, HERO_CROPS
    from model_records import PRODUCTION, digest, local
    from model_body import key
    from model_spatial import write_record


VIEWS = ('front', 'left', 'right', 'back', 'top')
DESIGNS = {'ashen_dawn': ('silver_hd', 'tripo_v5'), 'hero1': ('tripo_v5', 'pauldron_v5_05', 'knee_hd', 'cloth_v3')}
V5 = ART / 'Tripo-v5-final-HD'
GREAVE = {'front': (625, 52, 1581, -3), 'left': (505, 54, 1590, 13),
          'right': (437, 41, 1645, -6), 'back': (318, 51, 1598, 11)}
SILVER = {'front': ('01-front', 471, 13, 1616), 'left': ('02-right', 464, 19, 1652),
          'back': ('03-back', 473, 15, 1650)}
SHOULDER = {'front': (20, 0, 650, 560), 'right': (638, 0, 1254, 560),
            'back': (0, 613, 628, 1173), 'top': (627, 624, 1254, 1184)}


def annotations(model, design):
    if design not in DESIGNS[model]:
        raise ValueError(f'Unknown design for {model}: {design}')
    entries = {}
    if model == 'ashen_dawn':
        if design == 'silver_hd':
            for view, (file, axis, top, sole) in SILVER.items():
                master = ART / 'Ashen Dawn/Silver-HD' / (file+'.png')
                scale = (sole-top)/1545
                for part, x, depth, h, w, r in [('greave_l', 120, -18, 1220, 240, 480),
                                                ('leg_l', 105, 5, 940, 260, 500)]:
                    cx = axis+scale*{'front': x, 'left': depth, 'back': -x}[view]
                    cy = top+h*scale
                    box = (cx-w*scale/2, cy-r*scale/2, cx+w*scale/2, cy+r*scale/2)
                    entries[part, view] = dict(master=master, box=box, size=(w*2, r*2), mirrored=view == 'left',
                                               anchors=[axis, top, sole], quality='estimated')
                entries['whole', file[3:]] = dict(master=master)
        else:
            if __package__:
                from .ashen_dawn_shin import visible_region
            else:
                from ashen_dawn_shin import visible_region
            for view, (cx, top, sole, shift) in GREAVE.items():
                scale = (sole-top)/1545
                box = (cx-120*scale, top+980*scale, cx+120*scale, top+1460*scale)
                entries['greave_l', view] = dict(master=V5 / f'0{VIEWS.index(view)+1}-{view}.png', box=box,
                                                  size=(480, 960), shift=shift, anchors=[cx, top, sole],
                                                  quality='estimated', occluded=view == 'right',
                                                  region=visible_region(view.title()))
    elif design == 'pauldron_v5_05':
        for view, box in SHOULDER.items():
            entries['shoulder_r', view] = dict(master=ART / 'Right-Pauldron-V5-Design-05.png', box=box,
                                              dedicated=True)
    elif design == 'knee_hd':
        entries['knee_l', 'front'] = dict(master=ART / 'Tripo-Left-Knee-HD/01-front.png',
                                          box=(414, 800, 840, 1226), dedicated=True)
    elif design == 'cloth_v3':
        for i, view in enumerate(VIEWS[:4], 1):
            entries['cape', view] = dict(master=ART / '定稿四视图-V3' / f'0{i}-{view}.png', occluded=view == 'front')
    else:
        for i, view in enumerate(VIEWS, 1):
            master = V5 / f'0{i}-{view}.png'
            entries['whole', view] = dict(master=master)
            cx, cy, scale = [(468.5, 163, 1.344), (472, 165.5, 1.35), (482, 157.5, 1.41),
                             (466.5, 163.25, 1.359), (887, 405, 2.46)][i-1]
            d = 106*scale
            entries['helmet', view] = dict(master=master, box=(cx-d, cy-d, cx+d, cy+d), size=(440, 440))
            for part, crops in HERO_CROPS.items():
                if view.title() in crops:
                    x, y, w, h = crops[view.title()]
                    if part in ('cuisse', 'knee', 'boot', 'greave'):
                        part += '_l'
                    entries[part, view] = dict(master=master, box=(x, y, x+w, y+h))
    return entries


def register_view(root, model, design, part, view, annotation):
    side = {'l': 'left', 'r': 'right'}.get(part.split('_')[-1], 'center')
    row = dict(model=model, design=design, part=part, view=view, side=side, visibility='missing')
    if not annotation:
        return row | {'reason': 'No annotated view'}
    master = local(root, annotation['master'])
    row['master'] = annotation['master'].as_posix()
    if not master.is_file():
        return row | {'reason': 'Missing master'}
    with Image.open(master) as image:
        image.load()
        x0, y0, x1, y1 = annotation.get('box', (0, 0, *image.size))
        crop = [max(0, floor(x0)), max(0, floor(y0)), min(image.width, ceil(x1)), min(image.height, ceil(y1))]
        margin = ceil(max(x1-x0, y1-y0)*.2)
        context = [max(0, crop[0]-margin), max(0, crop[1]-margin), min(image.width, crop[2]+margin),
                   min(image.height, crop[3]+margin)]
        size = list(annotation.get('size', (crop[2]-crop[0], crop[3]-crop[1])))
        mirror = annotation.get('mirrored', False)
        shift = annotation.get('shift', 0)
        sx, sy = size[0]/(x1-x0), size[1]/(y1-y0)
        transform = [[-sx if mirror else sx, 0, (x1*sx if mirror else -x0*sx)+shift],
                     [0, sy, -y0*sy], [0, 0, 1]]
        row.update(master_sha256=digest(master), crop=crop, context=context, size=size, margin_px=margin,
                   transform=transform, anchors=annotation.get('anchors', []), mirrored=mirror,
                   source_view='right' if mirror else view, source_side='right' if mirror else side,
                   visibility='occluded' if annotation.get('occluded') else 'partial' if mirror else 'visible',
                   dedicated=annotation.get('dedicated', False), quality=annotation.get('quality', 'image_only'),
                   mask_method='foreground estimate, adjacent armor may be included', registration=1)
        if annotation.get('region'):
            row['region'] = [list(point) for point in annotation['region']]
            row['mask_method'] = 'review visibility polygon intersected with foreground estimate'
        row['id'] = key(row)
        dest = local(root, PRODUCTION / model / 'reference' / design / 'parts' / part / view / row['id'])
        path = dest / 'registration.json'
        if path.exists():
            cached = json.loads(path.read_text(encoding='utf-8'))
            if cached['id'] != row['id'] or any(digest(dest / file) != sha for file, sha in cached['files'].items()):
                raise ValueError(f'Stale art: {path}')
            return cached
        dest.mkdir(parents=True, exist_ok=True)
        image.crop(crop).save(dest / 'crop.png')
        image.crop(context).save(dest / 'context.png')
        registered = image.convert('RGB').resize(size, Image.Resampling.LANCZOS, box=(x0, y0, x1, y1))
        if mirror:
            registered = ImageOps.mirror(registered)
        if shift:
            aligned = Image.new('RGB', size, '#f5f3f5')
            aligned.paste(registered, (shift, 0))
            registered = aligned
        registered.save(dest / 'registered.png')
        mask = np.array(registered).mean(2) < 205
        if 'region' in row:
            region = Image.new('L', size)
            ImageDraw.Draw(region).polygon([tuple(point) for point in row['region']], fill=255)
            region.save(dest / 'visibility.png')
            mask &= np.asarray(region) > 0
        elif row['visibility'] == 'occluded':
            mask[:] = False
        Image.fromarray(mask).save(dest / 'mask.png')
        row['directory'] = dest.relative_to(root).as_posix()
        row['files'] = {file.name: digest(file) for file in dest.glob('*.png')}
        write_record(path, row)
        return row


def register(root, model, design):
    rows = annotations(model, design)
    parts = sorted({part for part, _ in rows})
    views = [register_view(root, model, design, part, view, rows.get((part, view)))
             for part in parts for view in VIEWS]
    index = dict(model=model, design=design, views=views)
    index['id'] = key(index)
    path = local(root, PRODUCTION / model / 'reference' / design / 'registered' / (index['id']+'.json'))
    write_record(path, index)
    return index
