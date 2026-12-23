"""Registered design views with original-pixel crops and context."""
import json
from math import ceil, floor
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageOps

if __package__:
    from .model_catalog import ART, HERO_CROPS
    from .model_records import PRODUCTION, digest, local
    from .model_body import key
    from .model_spatial import write_record
else:
    from model_catalog import ART, HERO_CROPS
    from model_records import PRODUCTION, digest, local
    from model_body import key
    from model_spatial import write_record


VIEWS = ('front', 'left', 'right', 'back', 'top')
DESIGNS = {'ashen_dawn': ('silver_hd', 'cuirass_b', 'hero2_fit_05'),
           'hero1': ('tripo_v5', 'pauldron_v5_05', 'knee_hd', 'cloth_v3', 'vespers_v3',
                     'vespers_ash_profile', 'last_ember_b')}
V5 = ART / 'Tripo-v5-final-HD'
SILVER = {'front': ('01-front', 471, 13, 1616), 'left': ('02-right', 464, 19, 1652),
          'back': ('03-back', 473, 15, 1650)}
SHOULDER = {'front': (20, 0, 650, 560), 'right': (638, 0, 1254, 560),
            'back': (0, 613, 628, 1173), 'top': (627, 624, 1254, 1184)}

# Native Silver-HD pixels, ordered front, back and character right. The rear
# drawing reverses the page sides. Only bilateral parts can use the opposite
# side as a mirrored guide. The low left pauldron has no matching side view.
SILVER_PARTS = {
    'helmet': ((347, 0, 593, 335), (346, 0, 598, 343), (383, 0, 639, 350)),
    'gorget': ((354, 171, 586, 403), (357, 164, 587, 394), (431, 206, 623, 398)),
    'cuirass': ((291, 241, 651, 694), (294, 242, 650, 690), (326, 253, 707, 733)),
    'shoulder_l': ((516, 212, 756, 452), (185, 235, 425, 475), None),
    'shoulder_r': ((117, 48, 477, 470), (490, 80, 852, 504), (245, 36, 647, 507)),
    'rerebrace_l': ((567, 337, 733, 619), (207, 357, 375, 643), (299, 351, 494, 683)),
    'rerebrace_r': ((209, 337, 375, 619), (568, 357, 736, 643), (299, 351, 494, 683)),
    'fauld': ((277, 555, 665, 943), (273, 568, 673, 968), (243, 568, 653, 978)),
    'cuisse_l': ((437, 706, 677, 1061), (265, 748, 509, 1109), (339, 751, 585, 1115)),
    'cuisse_r': ((265, 706, 505, 1061), (435, 748, 679, 1109), (339, 751, 585, 1115)),
    'knee_l': ((471, 941, 675, 1213), (263, 960, 467, 1232), (372, 983, 584, 1266)),
    'knee_r': ((266, 941, 470, 1213), (476, 960, 680, 1232), (372, 983, 584, 1266)),
    'greave_r': ((207, 1001, 487, 1530), (459, 1040, 739, 1569), (300, 1032, 594, 1587)),
    'boot_l': ((492, 1418, 746, 1672), (197, 1419, 450, 1672), (352, 1373, 651, 1672)),
    'boot_r': ((196, 1418, 450, 1672), (493, 1419, 746, 1672), (352, 1373, 651, 1672)),
    'tassets_l': ((467, 610, 756, 1020), (175, 625, 479, 1056), (282, 626, 608, 1088)),
    'tassets_r': ((186, 610, 475, 1020), (465, 625, 769, 1056), (282, 626, 608, 1088)),
    'vambrace_l': ((630, 511, 831, 802), (113, 531, 322, 833), (310, 546, 525, 857)),
    'vambrace_r': ((111, 511, 312, 802), (622, 531, 831, 833), (310, 546, 525, 857)),
    'gauntlet_l': ((697, 734, 840, 929), (105, 760, 249, 956), (375, 776, 535, 994)),
    'gauntlet_r': ((102, 734, 245, 929), (695, 760, 839, 956), (375, 776, 535, 994)),
}


def annotations(model, design):
    if design not in DESIGNS[model]:
        raise ValueError(f'Unknown design for {model}: {design}')
    entries = {}
    if design == 'hero2_fit_05':
        master = Path('ref/models/ashen_dawn/artwork/hero2-fit-05.png')
        for part in ('whole', 'assembly'):
            entries[part, 'front'] = dict(master=master, box=(12, 0, 588, 1008))
            entries[part, 'right'] = dict(master=master, box=(520, 0, 960, 1008))
        entries['cuirass', 'front'] = dict(master=master, box=(949, 0, 1505, 998), dedicated=True)
        entries['cuirass', 'right'] = dict(master=master, box=(635, 132, 877, 462), partial=True)
        entries['fauld', 'front'] = dict(master=master, box=(177, 322, 433, 578), partial=True)
        entries['fauld', 'right'] = dict(master=master, box=(591, 322, 847, 578), partial=True)
        for part, x in [('tassets_r', 128), ('tassets_l', 326)]:
            entries[part, 'front'] = dict(master=master, box=(x, 362, x+156, 583), partial=True)
        entries['tassets_r', 'right'] = dict(master=master, box=(610, 362, 766, 583), partial=True)
    elif design == 'cuirass_b':
        master = Path('ref/models/ashen_dawn/artwork/cuirass-01/B-wings.png')
        for view, x in [('front', 69), ('right', 668), ('back', 1254)]:
            entries['cuirass', view] = dict(master=master, box=(x, 0, x+636, 801), dedicated=True)
    elif model == 'ashen_dawn':
        for view, (file, axis, top, sole) in SILVER.items():
            master = Path('ref/models/ashen_dawn/artwork/Silver-HD') / (file+'.png')
            scale = (sole-top)/1545
            for part, x, depth, h, w, r in [('greave_l', 120, -18, 1220, 240, 480),
                                            ('leg_l', 105, 5, 940, 260, 500)]:
                cx = axis+scale*{'front': x, 'left': depth, 'back': -x}[view]
                cy = top+h*scale
                box = (cx-w*scale/2, cy-r*scale/2, cx+w*scale/2, cy+r*scale/2)
                entries[part, view] = dict(master=master, box=box, size=(w*2, r*2), mirrored=view == 'left',
                                           anchors=[axis, top, sole], quality='estimated')
            entries['whole', file[3:]] = dict(master=master)
            entries['assembly', file[3:]] = dict(master=master)
        # The Silver-HD drawing shows the elbow between the sleeve and cuff.
        # Both are partial views, with no separate couter design sheet.
        elbows = {
            'elbow_l': ((606, 470, 758, 622), (181, 478, 333, 630), (327, 485, 479, 637)),
            'elbow_r': ((186, 470, 338, 622), (608, 478, 760, 630), (327, 485, 479, 637)),
        }
        for part, boxes in (SILVER_PARTS | elbows).items():
            for source, box in zip(('front', 'back', 'right'), boxes, strict=True):
                if box is None:
                    continue
                mirrored = source == 'right' and part.endswith('_l')
                view = 'left' if mirrored else source
                master = entries['whole', source]['master']
                partial = (part.startswith(('rerebrace_', 'elbow_', 'cuisse_', 'knee_'))
                           or source == 'right' and part in ('helmet', 'cuirass', 'fauld', 'tassets_r')
                           or part == 'fauld' and source == 'front')
                entries[part, view] = dict(master=master, box=box, mirrored=mirrored, partial=partial,
                                           occluded=part == 'gorget' and source == 'right')
    elif design == 'last_ember_b':
        # The approved pendant is B. Only the worn side views come from the character sheet.
        entries['necklace', 'front'] = dict(
            master=ART.parents[1] / 'shared/artwork/last-ember/crest-standard-and-fractured.png',
            box=(906, 10, 1766, 710), dedicated=True)
        worn = annotations(model, 'cloth_v3')
        for view in ('left', 'right'):
            entries['necklace', view] = worn['necklace', view]
    elif design == 'vespers_ash_profile':
        entries['vespers', 'front'] = dict(master=ART / 'vespers-ash-profile.png', dedicated=True)
    elif design == 'vespers_v3':
        # Both swords face the viewer. Only the left one shows the resting weapon.
        entries['vespers', 'front'] = dict(master=ART / 'vespers-v3.png', box=(29, 0, 379, 1094),
                                            dedicated=True)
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
            entries['rig', view] = dict(master=entries['cape', view]['master'])
            entries['solar_wheel', view] = entries['rig', view].copy()
        # The mantle covers the back of the chain in all three drawings.
        for view, box in [('front', (410, 245, 638, 473)), ('left', (321, 248, 577, 504)),
                          ('right', (445, 248, 701, 504))]:
            entries['necklace', view] = dict(master=entries['cape', view]['master'], box=box,
                                             partial=True, occluded=view != 'front')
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
                   visibility='occluded' if annotation.get('occluded') else
                              'partial' if mirror or annotation.get('partial') else 'visible',
                   dedicated=annotation.get('dedicated', False), quality=annotation.get('quality', 'image_only'),
                   mask_method='foreground estimate, adjacent armor may be included', registration=1)
        if annotation.get('region'):
            row['region'] = [list(point) for point in annotation['region']]
            row['mask_method'] = 'review visibility polygon intersected with foreground estimate'
        if shift:
            row['shift'] = shift
        row['id'] = key(row)
        dest = local(root, Path('ref/models') / model / 'registration' / design / 'parts' / part / view / row['id'])
        path = dest / 'registration.json'
        if path.exists():
            cached = json.loads(path.read_text(encoding='utf-8'))
            if cached['id'] != row['id']:
                raise ValueError(f'Stale art: {path}')
            cached_view(root, cached, master)
            return cached
        row['directory'] = dest.relative_to(root).as_posix()
        row['files'] = render_view(root, row, image, (x0, y0, x1, y1), shift)
        dest.mkdir(parents=True, exist_ok=True)
        write_record(path, row)
        return row


def cache_path(row):
    return Path('temp/model-art') / row['id']


def render_view(root, row, image, box, shift):
    dest = local(root, cache_path(row))
    dest.mkdir(parents=True, exist_ok=True)
    crop, context, size, mirror = (row[k] for k in ('crop','context','size','mirrored'))
    image.crop(crop).save(dest / 'crop.png')
    image.crop(context).save(dest / 'context.png')
    registered = image.convert('RGB').resize(size, Image.Resampling.LANCZOS, box=box)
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
    names = ['crop.png', 'context.png', 'registered.png', 'mask.png']
    if 'region' in row:
        names.append('visibility.png')
    hashes = {name: digest(dest/name) for name in names}
    (dest/'cache.json').write_text(json.dumps(hashes), encoding='utf8')
    return hashes


def cached_view(root, row, master):
    # Index records retain the original relative path and hashes. Only the
    # resolved view points at the disposable cache.
    dest = local(root, cache_path(row))
    manifest = local(dest, 'cache.json')
    hashes = json.loads(manifest.read_text(encoding='utf8')) if manifest.is_file() else {}
    if hashes.keys() != row['files'].keys() or not all(
            local(dest,name).is_file() and digest(dest/name)==sha for name,sha in hashes.items()):
        x, y, _ = row['transform']
        w, h = row['size']
        # The pilot transforms included an integer translation after resizing.
        legacy = {'front': -3, 'left': 13, 'right': -6, 'back': 11}
        pilot = (row['model'], row['design'], row['part']) == ('ashen_dawn', 'tripo_v5', 'greave_l')
        shift = row.get('shift', legacy.get(row['view'], 0) if pilot else 0)
        x0, x1 = sorted(((shift-x[2])/x[0], (w+shift-x[2])/x[0]))
        y0 = -y[2]/y[1]
        box = (x0, y0, x1, y0+h/y[1])
        with Image.open(master) as image:
            actual = render_view(root,row,image,box,shift)
        # PNG encoding varies between Pillow versions. Pin the cache to
        # local encodings after checking the master and registration upstream.
        if actual.keys() != row['files'].keys():
            raise ValueError('Incomplete registration '+row['id'])
    return cache_path(row).as_posix()


def register(root, model, design, *, parts=None):
    rows = annotations(model, design)
    available = {part for part, _ in rows}
    parts = sorted(available if parts is None else set(parts))
    if not parts or not set(parts) <= available:
        raise ValueError(f'Unknown or empty part selection: {parts}')
    views = [register_view(root, model, design, part, view, rows.get((part, view)))
             for part in parts for view in VIEWS]
    index = dict(model=model, design=design, views=views)
    index['id'] = key(index)
    path = local(root, Path('ref/models') / model / 'registration' / design / 'registered' / (index['id']+'.json'))
    write_record(path, index)
    return index
