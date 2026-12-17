"""Run python tools/model_board.py to review local model renders."""
import hashlib
import json
import re
import threading
import webbrowser
from dataclasses import asdict
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlsplit

if __package__:
    from .model_compare import compare, layer, paired_layers
    from .model_progress import progress, review, summarize
    from .model_context import art_design, assembly_records, references
    from .model_records import PRODUCTION, Model, digest, histories, rank as revision_rank
else:
    from model_compare import compare, layer, paired_layers
    from model_progress import progress, review, summarize
    from model_context import art_design, assembly_records, references
    from model_records import PRODUCTION, Model, digest, histories, rank as revision_rank

ROOT = Path(__file__).resolve().parents[1]
ART = Path('ref/art-direction/传奇/Ashen Pilgrim')
REVIEW = Path('openspec/changes/rebuild-hero1-armor/review')
ARCHIVE = Path('_backup/model-board')
MODELS = {'hero1': '灰烬朝圣者', 'ashen_dawn': '烬曦圣铠'}
PARTS = {'whole': '整体模型', 'assembly': '整装对照', 'helmet': '头盔', 'shoulders': '肩甲', 'cuirass': '胸背甲',
         'arms': '臂甲', 'fauld': '裙甲', 'cuisse': '大腿甲', 'knee': '膝甲', 'greave': '胫甲',
         'boot': '靴甲', 'leg': '腿部', 'greave_l': '左胫甲', 'leg_l': '左腿装配', 'cape': '披风', 'cloth': '布料试装'}
VIEWS = 'Front Back Left Right Top Side Oblique ThreeQuarter Angle RearAngle High Detail Fit Overall Bottom'.split()
HERO_CROPS = {
    'knee': {'Front': [478, 952, 240, 240], 'Left': [334, 953, 240, 240]},
    'cuirass': {'Front': [233, 202, 475, 475], 'Left': [237, 202, 475, 475], 'Back': [230, 202, 475, 475]},
    'fauld': {'Front': [243, 531, 455, 364], 'Left': [233, 541, 460, 368], 'Back': [236, 545, 460, 368]},
    'cuisse': {'Front': [429, 696, 284, 426], 'Left': [320, 681, 292, 438], 'Back': [210, 702, 288, 432]},
    'greave': {'Front': [489, 989, 260, 520], 'Left': [359, 981, 265, 530], 'Back': [190, 990, 264, 528]},
    'boot': {'Front': [522, 1373, 296, 236.8], 'Left': [273, 1362, 329, 263.2], 'Back': [154, 1390, 288, 230.4]},
}
TYPES = {'.png': 'image/png', '.webp': 'image/webp', '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg'}


def identify(name):
    match = re.fullmatch(r'ashen_dawn_(\d+)', name)
    if match:
        n = int(match[1])
        return 'ashen_dawn', {1: 'whole', 2: 'greave', 3: 'leg', 4: 'greave'}.get(n, '未分类'), n
    match = re.fullmatch(r'([\w-]+)_([^\W_]+(?:-[^\W_]+)*)_[vV]?(\d+)', name)
    if match:
        return match[1], match[2], int(match[3])
    if name.startswith('hero1_') and name[6:] in PARTS:
        return 'hero1', name[6:], 1
    if name in ('hero1_knee_fit', 'hero1_knee_loft', 'hero1_knee_parts', 'hero1_knee_lower', 'hero1_boot_crest'):
        return 'hero1', name.split('_')[1], name.split('_')[2]


def safe(path, root):
    while path != root:
        if path.is_symlink() or (hasattr(path, 'is_junction') and path.is_junction()):
            return False
        path = path.parent
    return True


def work_base(model, archived=False):
    base = PRODUCTION / model
    return base / 'archive/work' if archived else base / 'work'


def folders(root, base):
    # An archived working copy also shadows the retained legacy original.
    archived = base == ARCHIVE
    shadowed = set()
    for model in MODELS:
        for state in (False, True):
            directory = root / work_base(model, state)
            if not safe(directory, root) or not directory.is_dir():
                continue
            for folder in sorted(directory.iterdir()):
                key = identify(folder.name)
                if key and key[0] == model and safe(folder, root) and folder.is_dir():
                    shadowed.add(folder.name)
                    if state == archived:
                        yield folder, key
    parent = root / base
    if safe(parent, root) and parent.is_dir():
        for folder in sorted(parent.iterdir()):
            key = identify(folder.name)
            if key and folder.name not in shadowed and safe(folder, root) and folder.is_dir():
                yield folder, key


def move(root, name, restore):
    source, target = (ARCHIVE, 'output') if restore else ('output', ARCHIVE)
    folder = next((p for p, _ in folders(root, source) if p.name == name), None)
    if not folder:
        raise ValueError('版本已变化，请刷新后重试。')
    model = identify(name)[0]
    if folder.parent != root / source:
        target = work_base(model, not restore)
    if not restore and identify(name)[0] in MODELS:
        if __package__:
            from .model_inventory import script_paths
        else:
            from model_inventory import script_paths
        consumers = set()
        for script in [*root.glob('tools/hero1*.py'), *root.glob('tools/ashen_dawn*.py'),
                       *root.glob('tools/probe_hero1*.gd'), *root.glob('output/**/*.py'),
                       *root.glob('assets/models/production/*/work/**/*.py')]:
            if not safe(script, root) or script.is_relative_to(folder):
                continue
            for _, dependency, role in script_paths(script):
                if role != 'destination' and any(Path(dependency).is_relative_to(base / name)
                                                 for base in (Path('output'), work_base(model))):
                    consumers.add(script.relative_to(root).as_posix())
        if any(p.suffix in ('.tmp', '.part', '.lock') for p in folder.rglob('*')):
            consumers.add('文件正在写入')
        for _, _, versions, _ in histories(root):
            consumers.update(v.id for v in versions if v.inputs.get('legacy') == 'output/'+name)
        if consumers:
            raise ValueError('暂不能归档，仍有依赖或写入。' + '、'.join(sorted(consumers)))
    dest = root / target / folder.name
    if not safe(dest, root) or dest.exists():
        raise ValueError('目标路径不可用或已有同名版本，未覆盖文件。')
    dest.parent.mkdir(parents=True, exist_ok=True)
    if not restore:
        marker = dest.parent / '.gdignore'
        if not marker.exists():
            marker.touch(exist_ok=False)
    folder.rename(dest)


# Hero1 legacy sheets have a 46 px title bar. Keep the character's left
# arm in front/back/top views and the near arm in profile.
ARM_BOXES = {
    'Front': ([504, 46, 240, 396], [956, 0, 456, 752]),
    'Back': ([36, 46, 240, 396], [68, 0, 456, 752]),
    'Top': ([557, 85, 195, 206], [1057, 74, 370, 391]),
    'Left': ([145, 66, 306, 610], [143, 20, 306, 610]),
    'Right': ([89, 66, 306, 610], [91, 20, 306, 610]),
}


def hero_sources(root):
    base = root / PRODUCTION / 'hero1'
    if not (base / 'model.json').is_file():
        return {}
    model = Model.load(root, 'hero1')
    for index in (base / 'spatial').glob('*/review/views.json'):
        data = json.loads(index.read_text(encoding='utf-8'))
        if data['source'] != model.sources.get('original'):
            continue
        try:
            model.source(root, 'original')
        except (OSError, ValueError):
            return {}
        paths = {v.title(): index.parent / (v+'.png') for v in ('front', 'back', 'left', 'right')}
        return {v: path for v, path in paths.items()
                if path.is_file() and digest(path) == data['files'].get(v.lower())}
    return {}


# Pixel bounds in the 1440 x 2400 source projections.
SOURCE_BOXES = {
    'whole': {}, 'cloth': {}, 'cape': {},
    'arms': {'Front': [930, 490, 400, 660], 'Back': [110, 490, 400, 660],
             'Left': [575, 490, 330, 660], 'Right': [535, 490, 330, 660]},
    'helmet': dict.fromkeys(('Front', 'Back', 'Left', 'Right'), [490, 0, 460, 460]),
    'shoulders': {'Front': [182, 150, 456, 520], 'Back': [802, 150, 456, 520],
                  'Right': [416, 150, 560, 520]},
    'cuirass': {'Front': [213, 260, 1014, 650], 'Back': [213, 260, 1014, 650],
                'Left': [390, 260, 660, 650], 'Right': [390, 260, 660, 650]},
    'fauld': {'Front': [385, 780, 670, 478]},
    'cuisse': {'Front': [710, 1010, 430, 646]},
    'greave': {'Left': [524, 1430, 420, 840]},
}


def scan(root):
    images, groups, archive = {}, {}, []

    def shot(path, box=None):
        path = root / path
        if not path.is_file() or not safe(path, root):
            return None
        key = hashlib.sha256(f'{path}:{path.stat().st_mtime_ns}'.encode()).hexdigest()[:24]
        images[key] = path
        return [key, box]

    def add(model, part, label, views, refs, folder='', rank=0):
        group = groups.setdefault(model, {}).setdefault(part, [])
        group.append(dict(label=label, folder=folder, rank=rank, pairs={},
                          views={k: v for k, v in views.items() if v},
                          refs={k: v for k, v in refs.items() if v}))

    for folder, (model, part, n) in folders(root, ARCHIVE):
        archive.append(dict(name=folder.name, model=MODELS.get(model, model), part=PARTS.get(part, part)))

    active = list(folders(root, 'output'))
    locations = {folder.name: folder for folder, _ in active}

    def previous_shot(name, file, box=None):
        return shot(locations[name] / file, box) if name in locations else None

    for folder, (model, part, n) in active:
        files = {p.stem.lower(): p for p in folder.iterdir() if p.suffix.lower() in TYPES}
        views, refs = {}, {}
        label = f'V{n}' if isinstance(n, int) else n
        rank = n if isinstance(n, int) else 0
        prefixes = [label, 'After', 'Study', 'Rebuild', 'Clay', '', 'Draft']
        if model == 'ashen_dawn':
            prefixes.insert(0, 'Assembly-Plate02' if folder.name == 'ashen_dawn_02' else f'{rank:02}')
        for view in VIEWS:
            for prefix in prefixes:
                key = f'{prefix}-{view}'.lstrip('-').lower()
                if key in files:
                    views[view] = shot(files[key])
                    break
            ref = files.get('ref-' + view.lower()) or files.get('reference-' + view.lower())
            if ref:
                refs[view] = shot(ref)
            else:
                for ext in TYPES:
                    path = root / 'ref' / model / part / (view + ext)
                    if path.is_file():
                        refs[view] = shot(path)
                        break
        if 'draft-front' in files and 'after-front' not in files:
            label += ' 草稿'
        if model == 'hero1':
            art = ART / 'Tripo-v5-final-HD'
            if part in ('cloth', 'cape'):
                art = ART / '定稿四视图-V3'
            for i, view in enumerate(('Front', 'Left', 'Right', 'Back', 'Top'), 1):
                path = art / f'0{i}-{view.lower()}.png'
                if view in refs:
                    continue
                if view in HERO_CROPS.get(part, {}):
                    refs[view] = shot(path, HERO_CROPS[part][view])
                elif part == 'helmet':
                    x, y, scale = [(468.5, 163, 1.344), (472, 165.5, 1.35), (482, 157.5, 1.41),
                                   (466.5, 163.25, 1.359), (887, 405, 2.46)][i-1]
                    r = 106 * scale
                    refs[view] = shot(path, [x-r, y-r, 2*r, 2*r])
                elif part == 'arms':
                    art_box, render_box = ARM_BOXES[view]
                    refs[view] = shot(folder / f'Compare-{view}.png', art_box)
                    if views.get(view):
                        views[view][1] = render_box
                elif part == 'shoulders' and rank >= 11 and view in ('Front', 'Right', 'Back', 'Top'):
                    row = ('Front', 'Right', 'Back', 'Top').index(view)
                    refs[view] = shot(folder / 'Comparison.png', [0, 46+row*480, 480, 480])
                elif part == 'shoulders' and 4 <= rank <= 10 and view != 'Left':
                    if rank <= 6:
                        x, y, cx, cy, scale = {'Front': (302,319,319,332,706/560), 'Right': (497,335,439,332,460/365),
                                               'Top': (585,495,319,428,1374/560), 'Back': (467,330,260-165*520/282,332,706/560)}[view]
                        k = 282 * scale / 520
                        refs[view] = shot(path, [x-cx*k, y-cy*k, 520*k, 480*k])
                    else:
                        box = [560 if view in ('Right', 'Top') else 0, 40 if view in ('Right', 'Front') else 620, 560, 540]
                        refs[view] = (previous_shot('hero1_shoulders_v7', 'Design.png', box) or
                                      previous_shot('hero1_shoulders_v10', f'Compare-{view}.png', [0, 50, 560, 540]))
                elif part in ('whole', 'cape'):
                    refs[view] = shot(path)
                elif part == 'cloth' and view in ('Front', 'Back') and rank in (1, 2, 3):
                    front = view == 'Front'
                    s, foot = (1.15, 1368) if front else (1.2, 1416)
                    refs[view] = shot(path, [512-396*s, foot-1238*s, 792*s, 1320*s])
                    views[view] = shot(folder / ('take_416.png' if front else 'take_004.png'),
                                       [{1: 480, 2: 960, 3: 0}[rank], 0, 480, 800])
            if part == 'cloth' and any(views.values()):
                add(model, 'whole', '试装 ' + label, views, refs, rank=rank-1000)
            if part == 'shoulders' and rank in (4, 5, 8):
                for view in VIEWS:
                    other = previous_shot(f'hero1_shoulders_v{rank+1}', f'V{rank}-{view}.png')
                    if other and view not in views:
                        views[view] = other
        if model == 'ashen_dawn' and part == 'whole':
            for view, file in zip(('Front', 'Right', 'Back'), ('01-front', '02-right', '03-back')):
                refs.setdefault(view, shot(ART / f'Ashen Dawn/Silver-HD/{file}.png'))
            source = {v: shot(folder / f'Source-{v}.png') for v in views}
            if any(source.values()):
                add(model, part, '原模型', source, refs)
        if model == 'ashen_dawn' and part in ('greave', 'leg'):
            part += '_l'
        if folder.name in ('ashen_dawn_02', 'ashen_dawn_03', 'ashen_dawn_04'):
            w, h, bar, sheet, old = ((260, 500, 30, 'Review', '02') if rank == 3 else
                                    (240, 480, 24, 'Greave-review', 'Assembly-Plate01' if rank == 2 else '03'))
            for i, view in enumerate(('Front', 'Left', 'Back')):
                box = [0, i*(bar+h)+bar, w, h]
                if rank != 4:
                    refs.setdefault(view, shot(folder / f'{sheet}.png', box))
            if rank == 4:
                refs = {v: previous_shot('ashen_dawn_02', 'Greave-review.png', [0, i*504+24, 240, 480])
                        for i, v in enumerate(('Front', 'Left', 'Back'))}
            prior = {v: shot(folder / f'{old}-{v}.png') for v in VIEWS}
            if any(prior.values()):
                if rank == 4:
                    # 03 is the V2 greave inherited by the V3 leg, rendered in the V4 studio.
                    add(model, part, 'V2 同机位留图', prior, {}, rank=2)
                    groups[model][part][-1].update(design='silver_hd', recaptured_for='v4')
                else:
                    add(model, part, f'V{rank-1} 留图', prior, refs, rank=rank-1)
        add(model, part, label, views, refs, folder.name, rank)
        groups[model][part][-1]['location'] = folder.relative_to(root).as_posix()
        if folder.name in ('ashen_dawn_02', 'ashen_dawn_03', 'ashen_dawn_04'):
            groups[model][part][-1]['design'] = 'tripo_v5' if rank == 4 else 'silver_hd'
            if rank == 4:
                groups[model][part][-1].update(art_design='silver_hd', mirrored=['Left'])
        if model == 'hero1' and part == 'cloth':
            clip = shot(folder / 'motion.mp4')
            if clip:
                groups[model][part][-1]['video'] = clip[0]
        if rank > 1:
            pairs = groups[model][part][-1]['pairs']
            for view in views:
                previous = files.get(f'v{rank-1}-{view.lower()}')
                if previous:
                    pairs[view] = shot(previous)

    for part, file, view, w, h, bar, offset in [
        ('cuisse', 'Thigh', 'Front', 358, 538, 44, 361), ('greave', 'Greave', 'Left', 299, 599, 46, 301),
        ('boot', 'Boot', 'Detail', 740, 444, 45, 740), ('knee', 'Knee', 'Detail', 530, 531, 52, 533)]:
        path = REVIEW / (file + '.png')
        if not (root / path).is_file():
            continue
        first = shot(path, [0, bar, w, h])
        if part == 'knee':
            refs = {view: shot(ART / 'Tripo-Left-Knee-HD/01-front.png', [414, 800, 426, 426])}
        else:
            refs = {view: first}
        if part in ('cuisse', 'greave'):
            add('hero1', part, '原模型', {view: shot(path, [offset, bar, w, h])}, refs, rank=-2)
            offset *= 2
        elif part == 'knee':
            add('hero1', part, '上一版', {view: first}, refs, rank=-2)
        add('hero1', part, '评审版', {view: shot(path, [offset, bar, w, h])}, refs, rank=-1)
    chest, design = {}, {}
    for view, w, h in [('Front', 688, 441), ('Left', 528, 521), ('Right', 528, 521),
                       ('Back', 688, 441), ('Top', 688, 442)]:
        path = REVIEW / f'Compare-{view}.png'
        chest[view] = shot(path, [w+3, 44, w, h])
        design[view] = shot(path, [0, 44, w, h])
    if any(chest.values()):
        add('hero1', 'cuirass', '肩胸装配', chest, design, rank=-1)
    whole = REVIEW / 'Compare-Whole.png'
    if (root / whole).is_file():
        add('hero1', 'fauld', '装配图', {'Front': shot(whole, [130, 490, 430, 307])},
            {'Front': shot(ART / 'Tripo-v5-final-HD/01-front.png', [263, 519, 415, 296])}, rank=-1)

    titles = MODELS.copy()
    for model, part, revisions, pending in histories(root):
        titles[model.id] = model.title
        for index, revision in enumerate(revisions):
            cameras = {c.id: c.view for c in revision.cameras}
            views, refs = {}, {}
            for media in revision.media:
                if Path(media.path).suffix.lower() not in TYPES or media.role not in ('render', 'reference'):
                    continue
                target = refs if media.role == 'reference' else views
                target[cameras[media.camera]] = shot(revision.directory(root) / media.path)
            annotations = references(root, revision)
            for view, row in annotations.items():
                if row['visibility'] in ('visible', 'partial', 'occluded'):
                    refs[view.title()] = shot(Path(row['directory']) / 'registered.png')
            number = revision_rank(revision.version)
            group = groups.setdefault(model.id, {}).setdefault(part, [])
            for item in group.copy():
                if item['rank'] != number or not item['folder']:
                    continue
                rollback = revision.inputs.get('rollback', {})
                changed = any(rollback.get('output/'+item['folder']+'/'+images[shot_id].name)
                              != digest(images[shot_id]) for shot_id, _ in item['views'].values())
                if rollback and changed:
                    item['label'] = f'V{number} 工作副本'
                    item['rank'] = number - .5
                else:
                    group.remove(item)
            add(model.id, part, f'V{number}', views, refs, rank=number)
            projections = {}
            for view in revision.inputs.get('projections', {}):
                try:
                    projection = layer(root, revision, view, 'glb')
                except (OSError, KeyError, ValueError):
                    continue
                projections[view.title()] = shot(projection['path'])
            matched = {}
            for newer in revisions[:index]:
                for view in {c.view for c in newer.cameras}:
                    try:
                        previous, _ = paired_layers(root, revision, newer, view.lower())
                    except (ValueError, OSError, KeyError):
                        continue
                    if view not in views or previous['path'] != images[views[view][0]]:
                        matched.setdefault(newer.version, {})[view] = shot(previous['path'])
            if matched:
                group[:] = [v for v in group if v.get('recaptured_for') not in matched]
            group[-1].update(id=revision.id, status='complete', changes=revision.changes, design=revision.design,
                             art_design=art_design(revision), projections=projections, matched=matched,
                             mirrored=[k.title() for k, row in annotations.items() if row.get('mirrored')],
                             occluded=[k.title() for k, row in annotations.items() if row.get('visibility') == 'occluded'],
                             issues=revision.issues, checks=revision.checks, version=revision.version, updated_at=revision.updated_at)
            if part == 'greave_l':
                for assembly in assembly_records(root, revision):
                    if assembly['issues']:
                        group[-1]['checks']['fit'] = 'failed'
                        group[-1]['issues'].extend(f"{hit['degrees']}° {hit['interface']} 相交 {hit['triangles']} 对三角形"
                                                   for hit in assembly['issues'])
                    views = {view: shot(Path(assembly['path']) / (view+'.png')) for view in assembly['views']}
                    label = '试装' if assembly['mode'] == 'trial' else '已确认装配'
                    add(model.id, 'assembly', f'{label} V{number}', views, {}, rank=number)
                    groups[model.id]['assembly'][-1].update(assembly=assembly, changes=str(assembly['revisions']))
            for media in revision.media:
                if media.role == 'video' and Path(media.path).suffix.lower() == '.mp4':
                    group[-1]['video'] = shot(revision.directory(root) / media.path)[0]
        for version, reason in pending.items():
            add(model.id, part, f'{version.upper()} · 待完成', {}, {}, rank=-10000)
            groups[model.id][part][-1].update(status='pending', issue=reason)

    sources = hero_sources(root)
    for part, boxes in SOURCE_BOXES.items():
        for version in groups.get('hero1', {}).get(part, []):
            if sources and not version.get('id'):
                version['projections'] = {v: shot(path, boxes.get(v)) for v, path in sources.items()
                                          if v in version['views'] and (not boxes or v in boxes)}

    models = []
    for key in sorted(groups, key=lambda m: (m != 'hero1', m)):
        parts = []
        records = []
        for part in dict.fromkeys([*PARTS, *groups[key]]):
            if part in groups[key]:
                versions = sorted(groups[key][part], key=lambda v: v['rank'], reverse=True)
                if part == 'assembly':
                    for version in versions:
                        if 'assembly' in version:
                            pinned = version['assembly']['revisions']['whole']
                            whole = next((v for v in groups[key].get('whole', []) if v.get('version') == pinned), None)
                            if whole:
                                version['refs'] = whole['refs']
                                version['design'] = whole['design']
                item = dict(id=part, name=PARTS.get(part, part), versions=versions)
                if any(v.get('status') for v in versions):
                    record = progress(root, key, part, item['name'], versions)
                    item['progress'] = asdict(record)
                    records.append(record)
                parts.append(item)
        models.append(dict(id=key, name=titles.get(key, key), parts=parts, counts=summarize(records)))
    return dict(models=models, archive=archive), images


class Board(BaseHTTPRequestHandler):
    def send(self, data, mime='application/json', status=200):
        self.send_response(status)
        self.send_header('Content-Type', mime)
        self.send_header('Content-Length', str(len(data)))
        self.send_header('Cache-Control', 'private, max-age=3600' if mime in TYPES.values() else 'no-store')
        self.send_header('X-Frame-Options', 'DENY')
        self.send_header('Cross-Origin-Resource-Policy', 'same-origin')
        self.end_headers()
        self.wfile.write(data)

    def local(self):
        return self.headers.get('Host') == f'127.0.0.1:{self.server.server_port}'

    def video(self, path):
        size = path.stat().st_size
        header = self.headers.get('Range')
        start, end = 0, size-1
        if header:
            match = re.fullmatch(r'bytes=(\d{0,18})-(\d{0,18})', header)
            if not match or not any(match.groups()):
                start = size
            elif not match[1]:
                start = max(0, size-int(match[2]))
            else:
                start = int(match[1])
                if match[2]:
                    end = min(end, int(match[2]))
            if start > end:
                self.send_response(416)
                self.send_header('Content-Range', f'bytes */{size}')
                self.end_headers()
                return
        self.send_response(206 if header else 200)
        self.send_header('Content-Type', 'video/mp4')
        self.send_header('Accept-Ranges', 'bytes')
        self.send_header('Cross-Origin-Resource-Policy', 'same-origin')
        if header:
            self.send_header('Content-Range', f'bytes {start}-{end}/{size}')
        remaining = end-start+1
        self.send_header('Content-Length', str(remaining))
        self.end_headers()
        with path.open('rb') as stream:
            stream.seek(start)
            while remaining:
                chunk = stream.read(min(remaining, 65536))
                if not chunk:
                    break
                try:
                    self.wfile.write(chunk)
                except (ConnectionResetError, BrokenPipeError, ConnectionAbortedError):
                    break
                remaining -= len(chunk)

    def do_GET(self):
        if not self.local():
            return self.send_error(403)
        if self.path == '/':
            self.send(Path(__file__).with_suffix('.html').read_bytes(), 'text/html; charset=utf-8')
        elif self.path == '/api':
            with self.server.lock:
                data, self.server.images = scan(self.server.root)
            self.send(json.dumps(data, ensure_ascii=False).encode())
        elif self.path.startswith('/export?'):
            query = parse_qs(urlsplit(self.path).query)
            try:
                params = [query[k][0] for k in ('model', 'part', 'a', 'b', 'view', 'mode')]
                report, image = compare(self.server.root, *params, float(query['opacity'][0]))
            except (ValueError, KeyError, OSError) as error:
                return self.send(json.dumps(str(error)).encode(), status=400)
            if 'report' in query:
                return self.send(json.dumps(report).encode())
            self.send(image, 'image/png')
        elif self.path.startswith(('/image/', '/video/')):
            path = self.server.images.get(self.path[7:])
            if not path or not path.is_file() or not safe(path, self.server.root):
                return self.send_error(404)
            if self.path.startswith('/video/') and path.suffix.lower() == '.mp4':
                return self.video(path)
            if not self.path.startswith('/image/') or path.suffix.lower() not in TYPES:
                return self.send_error(404)
            self.send(path.read_bytes(), TYPES[path.suffix.lower()])
        else:
            self.send_error(404)

    def do_POST(self):
        if (not self.local() or self.headers.get('Origin') != 'http://' + self.headers['Host']
                or self.headers.get('Content-Type') != 'application/json' or self.path not in ('/archive', '/restore', '/review')):
            return self.send_error(403)
        try:
            length = int(self.headers.get('Content-Length', 0))
            if not 0 < length <= 1024:
                return self.send_error(400)
            name = json.loads(self.rfile.read(length))
            with self.server.lock:
                if self.path == '/review':
                    if not isinstance(name, dict) or not all(isinstance(name.get(k), str) for k in
                                                           ('model', 'part', 'version', 'decision', 'reason')):
                        return self.send_error(400)
                    review(self.server.root, name['model'], name['part'], name['version'], name['decision'], name['reason'])
                else:
                    move(self.server.root, name, self.path == '/restore')
        except (ValueError, OSError) as err:
            return self.send(json.dumps(str(err)).encode(), status=409)
        self.send(b'true')

    def log_message(self, *args):
        pass


def server(root=ROOT, port=0):
    http = ThreadingHTTPServer(('127.0.0.1', port), Board)
    http.root, http.images, http.lock = root, {}, threading.Lock()
    return http


if __name__ == '__main__':
    with server() as http:
        url = f'http://127.0.0.1:{http.server_port}/'
        print(url, '  Ctrl+C to stop', flush=True)
        webbrowser.open(url)
        try:
            http.serve_forever()
        except KeyboardInterrupt:
            pass
