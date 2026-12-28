"""Run python tools/model_board.py to review local model renders."""
import hashlib
import json
import re
import threading
import webbrowser
import subprocess
from collections import OrderedDict
from dataclasses import asdict
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlsplit

if __package__:
    from . import model_catalog as catalog
    from .model_board_index import Inputs, Subject, directory
    from .model_sync import sync
    from .review_media import HERO1_REVIEWS, TEMPORARY, TEMP_VERSION, galleries, hero1_reviews, temporary_entries
    from .model_compare import compare, layer, paired_layers
    from .model_progress import progress, review, summarize
    from .model_context import art_design, assembly_records, references
    from .model_records import histories, rank as revision_rank
else:
    import model_catalog as catalog
    from model_board_index import Inputs, Subject, directory
    from model_sync import sync
    from review_media import HERO1_REVIEWS, TEMPORARY, TEMP_VERSION, galleries, hero1_reviews, temporary_entries
    from model_compare import compare, layer, paired_layers
    from model_progress import progress, review, summarize
    from model_context import art_design, assembly_records, references
    from model_records import histories, rank as revision_rank

ROOT = Path(__file__).resolve().parents[1]
BGM = {'/bgm/OKI.ogg': '3152-OKI.ogg', '/bgm/O.ogg': '3152-01/O.ogg',
       '/bgm/K.ogg': '3152-01/K.ogg', '/bgm/I.ogg': '3152-I-122/I.ogg'}
INSTRUMENTS = Path('output/bgm/instruments')
LAYERS = Path('output/bgm/dawdreamer/Wanderer-ABC/layers')
MIXES = Path('production/.local/music/wanderer.json')


def valid_mix(mix):
    def within(value, limit):
        return type(value) in (int, float) and 0 <= value <= limit

    return (isinstance(mix, dict) and set(mix) == {'scene', 'pace', 'volume', 'tracks'}
            and isinstance(mix['scene'], list) and len(mix['scene']) == 4
            and all(type(flag) is bool for flag in mix['scene'])
            and mix['pace'] in ('walk', 'run', 'rest') and within(mix['volume'], 100)
            and isinstance(mix['tracks'], list) and len(mix['tracks']) == 12
            and all(isinstance(row, list) and len(row) == 3 and (row[0] is None or within(row[0], 150))
                    and type(row[1]) is bool and type(row[2]) is bool for row in mix['tracks']))


def mixes(root, update=None):
    path = root / MIXES
    if not safe(path, root):
        raise ValueError('Invalid storage path')
    data = json.loads(path.read_text('utf-8')) if path.exists() else {}
    if update is not None:
        if not isinstance(update, dict) or set(update) != {'name', 'mix'}:
            raise ValueError('Invalid mix')
        key, mix = update['name'], update['mix']
        if not isinstance(key, str) or not 1 <= len(key.strip()) <= 40:
            raise ValueError('Invalid name')
        if mix is None:
            data.pop(key, None)
        elif valid_mix(mix) and (key in data or len(data) < 50):
            data[key] = mix
        else:
            raise ValueError('Invalid mix or collection full')
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp = path.with_suffix('.tmp')
        with tmp.open('x', encoding='utf-8') as stream:
            json.dump(data, stream, ensure_ascii=False)
        tmp.replace(path)
    return json.dumps(data, ensure_ascii=False).encode()


SFX = {
    '落地': [('原版', 'assets/audio/squish.wav'),
             ('V1 · 湿润挤压', 'output/sonniss-primitive-v1/squish.wav'),
             ('V3 · 短促回弹', 'output/primitive-landing-v3/squish.wav')],
    '起跳': [('原版', 'assets/audio/jump.wav'),
             ('V1 · 黏连起跳', 'output/sonniss-primitive-v1/jump.wav'),
             ('V2 · 清脆气泡', 'output/primitive-pop-v2/jump.wav')],
    '蠕动摩擦': [('原版', 'assets/audio/crawl.ogg'),
                 ('V1 · 黏液摩擦', 'output/sonniss-primitive-v1/crawl.wav')],
    '凝胶贴地': [('原版', 'assets/audio/gel_press.wav'),
                 ('V1 · 挤压', 'output/sonniss-primitive-v1/gel_press.wav')],
    '凝胶剥离': [('原版', 'assets/audio/gel_peel.wav'),
                 ('V1 · 黏连', 'output/sonniss-primitive-v1/gel_peel.wav')],
    '实机混音': [('原版', 'output/sonniss-primitive-v1/old.wav'),
                 ('V1 · 湿润版', 'output/sonniss-primitive-v1/new.wav'),
                 ('V2 · 清脆起跳', 'output/primitive-pop-v2/new.wav'),
                 ('V2 · 同场重录', 'output/primitive-landing-v3/old.wav'),
                 ('V3 · 新落地', 'output/primitive-landing-v3/new.wav')],
    '林间风声': [('原版 · 阵风', 'assets/audio/wind.ogg'),
                 ('V1 · 林缘与枝叶', 'output/island-wind-v1/canopy.wav')],
    '海岛风声实录': [('原版 · 阵风', 'output/island-wind-v1/old.wav'),
                     ('V1 · 林缘与枝叶', 'output/island-wind-v1/new.wav')],
    '树林到海边': [('原版 · 岛屿半径', 'output/island-walk-v1/old.wav'),
                   ('V1 · 距离衰减', 'output/island-walk-v1/new.wav')],
    '水面划动': [('原版 · 合成划水', 'assets/audio/swim.ogg'),
                 ('V1 · 拨水与轻浪', 'output/swim-v1/stroke.wav')],
    '游泳实录': [('原版 · 合成划水', 'output/swim-v1/old.wav'),
                 ('V1 · 拨水与轻浪', 'output/swim-v1/new.wav'),
                 ('V1 · 同场重录', 'output/swim-v2/old.wav'),
                 ('V2 · 跟随蹬水', 'output/swim-v2/new.wav'),
                 ('V3 · 轻声滑行', 'output/swim-v3/new.wav')],
    '界面操作': [('打开菜单', 'assets/audio/ui_open.wav'),
                 ('切换选项 · 调整滑块', 'assets/audio/ui_select.wav'),
                 ('确认操作', 'assets/audio/ui_accept.wav'),
                 ('操作失败', 'assets/audio/ui_deny.wav'),
                 ('返回上级', 'assets/audio/ui_close.wav'),
                 ('弹弹 V1 · 打开菜单', 'output/ui-bounce-v1/ui_open.wav'),
                 ('弹弹 V1 · 切换选项 · 调整滑块', 'output/ui-bounce-v1/ui_select.wav'),
                 ('弹弹 V1 · 确认操作', 'output/ui-bounce-v1/ui_accept.wav'),
                 ('弹弹 V1 · 操作失败', 'output/ui-bounce-v1/ui_deny.wav'),
                 ('弹弹 V1 · 返回上级', 'output/ui-bounce-v1/ui_close.wav')],
}
SFX['小铃铛 V2'] = SFX['界面操作'][:5] + [
    ('小铃铛 V2 · ' + label, path.replace('assets/audio/', 'output/ui-cute-v2/'))
    for label, path in SFX['界面操作'][:5]
]
SFX['软弹 V3'] = SFX['界面操作'][5:] + [
    ('软弹 V3 · ' + label, path.replace('assets/audio/', 'output/ui-gel-v3/'))
    for label, path in SFX['界面操作'][:5]
]
SFX_FILES = {f'/sfx/{group}/{index}': path
             for group, entries in enumerate(SFX.values())
             for index, (_, path) in enumerate(entries)}
MODELS = {'hero1': '灰烬朝圣者', 'ashen_dawn': '烬曦圣铠'}
PARTS = {'whole': '整体模型', 'assembly': '整装对照', 'helmet': '头盔', 'shoulders': '肩甲', 'cuirass': '胸背甲',
         'shoulder_r': '右肩甲', 'arms': '臂甲', 'hands': '手甲', 'fauld': '裙甲', 'cuisse': '大腿甲',
         'knee': '膝甲', 'greave': '胫甲',
         'boot': '靴甲', 'leg': '腿部', 'greave_l': '左胫甲', 'leg_l': '左腿装配', 'cape': '披风', 'cloth': '布料试装'}
TYPES = {'.png': 'image/png', '.webp': 'image/webp', '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg'}


def safe(path, root):
    if not path.is_relative_to(root) or '..' in path.parts:
        return False
    while path != root:
        if path.is_symlink() or (hasattr(path, 'is_junction') and path.is_junction()):
            return False
        path = path.parent
    return True


def delete_temporary(root, item):
    if not isinstance(item, dict) or item.get('model') != 'review-'+TEMPORARY or not item.get('part'):
        raise ValueError('只可删除临时看板中的项目')
    entry = next((path for _, path in temporary_entries(root, safe, item['part'])), None)
    if entry is None:
        raise ValueError('未找到临时项目')
    # Validate the entire selection before unlinking any file. Never recursively
    # remove unrelated files, links or nested directories.
    versions = list(entry.iterdir())
    media = []
    for folder in versions:
        if not TEMP_VERSION.fullmatch(folder.name) or not safe(folder, root) or not folder.is_dir():
            raise ValueError('项目含有其他文件或目录，已取消删除')
        for path in folder.iterdir():
            if (not safe(path, root) or not path.is_file() or
                    (path.name != 'motion.mp4' and path.suffix.lower() not in ('.png', '.jpg', '.webp'))):
                raise ValueError('项目含有其他文件或目录，已取消删除')
            media.append(path)
    for path in media:
        path.unlink()
    for folder in versions:
        folder.rmdir()
    entry.rmdir()
    return entry


def add_galleries(root, models, shot, *, menu=False, watch=None):
    for model in models:
        if model['id'] == 'hero1':
            model['parts'].extend(hero1_reviews(root, shot, safe, menu=menu, watch=watch))
    models.extend(galleries(root, shot, safe, menu=menu, watch=watch))


def scan(root, *, subject=None, tokens=()):
    images, groups = {}, {}
    if subject:
        registry, entries, selected = subject.selection(tokens)
    else:
        registry, entries, selected = dict(catalog.manifests(root)), histories(root), None
    def shot(path, box=None):
        path = root / path
        if subject:
            subject.inputs.watch(path)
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

    titles = MODELS.copy()
    for model, part, revisions, pending in entries:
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
                             partial=[k.title() for k, row in annotations.items() if row.get('visibility') == 'partial'],
                             occluded=[k.title() for k, row in annotations.items() if row.get('visibility') == 'occluded'],
                             issues=revision.issues, checks=revision.checks, version=revision.version, updated_at=revision.updated_at)
            if part == 'greave_l':
                watch = subject.inputs.watch if subject else None
                for assembly in assembly_records(root, revision, watch=watch):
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
            groups[model.id][part][-1].update(status='pending', issue=reason, token=version)

    catalog.enrich(root,registry,groups,shot,versions=selected)
    titles.update({key: value['title'] for key,value in registry.items()})
    models = []
    for key in sorted(groups, key=lambda m: (m != 'hero1', m)):
        parts = []
        records = []
        definitions = registry.get(key,{}).get('parts',{})
        for part in dict.fromkeys([*definitions, *PARTS, *groups[key]]):
            if groups[key].get(part):
                versions = sorted(groups[key][part], key=lambda v: v['rank'], reverse=True)
                if part == 'assembly':
                    for version in versions:
                        if 'assembly' in version:
                            pinned = version['assembly']['revisions']['whole']
                            whole = next((v for v in groups[key].get('whole', []) if v.get('version') == pinned), None)
                            if whole:
                                version['refs'] = whole['refs']
                                version['design'] = whole['design']
                config = definitions.get(part,{})
                item = dict(id=part, name=config.get('title',PARTS.get(part,part)), versions=versions,
                            aliases=config.get('aliases',[]))
                if any(v.get('status') for v in versions):
                    record = progress(root, key, part, item['name'], versions)
                    item['progress'] = asdict(record)
                    records.append(record)
                parts.append(item)
        if parts:
            models.append(dict(id=key, name=titles.get(key, key), parts=parts, counts=summarize(records)))
    if not subject:
        add_galleries(root, models, shot)
    return dict(models=models), images


def board_data(root, route, query, inputs):
    images = {}
    def shot(path, box=None):
        if not safe(path, root) or not path.is_file():
            return None
        if route != '/api/history':
            return [None, box]
        key = hashlib.sha256(f'{path}:{inputs.watch(path)}'.encode()).hexdigest()[:24]
        images[key] = path
        return [key, box]

    if route == '/api/index':
        models = directory(root, inputs, PARTS)
        for name in ('', 'islet', 'review'):
            inputs.watch(root/'screenshots'/name)
        add_galleries(root, models, shot, menu=True, watch=inputs.watch)
        return dict(models=models), {}

    model, part = query['model'][0], query.get('part', [None])[0]
    if model == 'hero1' and part in HERO1_REVIEWS and route == '/api/history':
        parts = hero1_reviews(root, shot, safe, subject_id=part, watch=inputs.watch)
        return (parts[0] if parts else dict(versions=[])), images
    if model.startswith('review-'):
        groups = galleries(root, shot, safe, group_id=model, subject_id=part, watch=inputs.watch)
        if not groups:
            return dict(parts=[]), {}
        if route == '/api/gallery' and not part:
            return dict(parts=[dict(id=p['id'], name=p['name']) for p in groups[0]['parts']]), {}
        if route == '/api/history' and part:
            return groups[0]['parts'][0], images
        raise ValueError('Unknown gallery')
    if not part:
        raise ValueError('Missing part')
    subject = Subject(root, model, part, inputs)
    if route == '/api/history':
        return dict(versions=subject.history(),
                    can_generate=bool(subject.config.get('capture') and subject.config.get('preview'))), {}
    tokens = query['key']
    if route != '/api/detail' or not 1 <= len(tokens) <= 2:
        raise ValueError('Select one or two versions')
    data, images = scan(root, subject=subject, tokens=tokens)
    rows = {}
    for group in data['models']:
        for item in group['parts']:
            if item['id'] != part:
                continue
            for row in item['versions']:
                key = row.get('token') or row.get('revision') or row.get('assembly', {}).get('id')
                if not key:
                    key = 'source-'+row['label'] if subject.sources_only else 'sheet'+str(row['rank'])
                if key in tokens:
                    rows[key] = row
    if set(rows) != set(tokens):
        raise ValueError('版本已变化，请刷新。')
    if (model, part) == ('hero1', 'vespers'):
        for version, selected in rows.items():
            if not re.fullmatch(r'v[0-9]+', version):
                continue
            folder = subject.store/'review'/('activation-'+version)
            marker = folder/'source.json'
            if not safe(marker, root) or not inputs.watch(marker):
                continue
            source = inputs.read(marker)
            record = inputs.read(subject.folder/version/'version.json')
            if (source.get('version') != version or source.get('activation') != [0, 1]
                    or source.get('blend_sha256') != record['inputs'].get('blend_sha256')):
                continue
            pairs = {}
            for name in ('Front', 'Guard', 'Break', 'Blade', 'Tip', 'Art'):
                paths = [folder/(state+'-'+name+'.png') for state in ('Rest','Lit')]
                if name == 'Art':
                    if not selected.get('refs', {}).get('Front'):
                        continue
                    paths[0] = images[selected['refs']['Front'][0]]
                if all(safe(path, root) and inputs.watch(path) and path.is_file() for path in paths):
                    pairs[name] = []
                    for path in paths:
                        token = hashlib.sha256(f'{path}:{inputs.watch(path)}'.encode()).hexdigest()[:24]
                        images[token] = path
                        pairs[name].append([token, None])
            if pairs:
                selected['activation'] = pairs
        for version, row in rows.items():
            high = row.get('meshes', {}).get('center')
            if not high or not re.fullmatch(r'v[0-9]+', version):
                continue
            # A local reduction may be reviewed before it becomes the game export.
            trial = subject.store/'reduction'/(version+'.json')
            candidate = (version != subject.config.get('current')
                         and safe(trial, root) and inputs.watch(trial))
            if candidate:
                digest = inputs.read(trial).get('sha256', '')
                if not re.fullmatch('[0-9a-f]{64}', digest):
                    continue
                base = subject.store/'reduction'/digest[:24]
                manifest, low = base/'pair.json', base/'vespers.glb'
            elif version == subject.config.get('current'):
                base = root/'production/runtime/hero1'
                manifest, low = base/'vespers.json', base/'vespers.glb'
            else:
                continue
            if not all(safe(p, root) and inputs.watch(p) for p in (manifest, low)):
                continue
            info = inputs.read(manifest)
            if candidate and digest != info.get('sha256'):
                continue
            before = info.get('source', {}).get('triangles', 0)
            after = info.get('runtime', {}).get('triangles', 0)
            if (0 < after < before and catalog.current(images[high['key']], info.get('source_sha256'))
                    and catalog.current(low, info.get('sha256'))):
                key = info['sha256'][:24]
                images[key] = low
                folder = subject.store/'reduction'/key
                index = folder/'pair.json'
                pairs = {}
                if safe(index, root) and inputs.watch(index) and inputs.read(index) == info:
                    for name in ('Front','LitFront','Guard','LitGuard','Root','Grip','Wrap','Through',
                                 'Break','LitBreak','Blade','LitBlade','Tip','LitTip','Detail','Back','Side','Clay'):
                        files = [folder/side/(name+'.png') for side in ('high','low')]
                        if not all(safe(p, root) and inputs.watch(p) and p.is_file() for p in files):
                            continue
                        pairs[name] = []
                        for path in files:
                            token = hashlib.sha256(f'{path}:{inputs.watch(path)}'.encode()).hexdigest()[:24]
                            images[token] = path
                            pairs[name].append([token, None])
                row['reduction'] = dict(key=key, frame=high['frame'], before=before, after=after,
                                        candidate=bool(candidate), pairs=pairs)
    return dict(rows=rows), images


class Board(BaseHTTPRequestHandler):
    def send(self, data, mime='application/json', status=200, etag=None):
        self.send_response(status)
        if etag:
            self.send_header('ETag', etag)
        self.send_header('Content-Type', mime)
        self.send_header('Content-Length', str(len(data)))
        self.send_header('Cache-Control', 'private, max-age=3600' if mime in TYPES.values() else 'no-store')
        self.send_header('X-Frame-Options', 'DENY')
        self.send_header('Cross-Origin-Resource-Policy', 'same-origin')
        self.end_headers()
        try:
            self.wfile.write(data)
        except (ConnectionResetError, ConnectionAbortedError, BrokenPipeError):
            # The browser can cancel images while changing subjects.
            pass

    def local(self):
        return self.headers.get('Host') == f'127.0.0.1:{self.server.server_port}'

    def load_board(self):
        url = urlsplit(self.path)
        query = parse_qs(url.query, max_num_fields=4)
        cache = self.server.cache
        entry = cache.get(self.path)
        if not entry or entry[0].changed():
            inputs = Inputs()
            data, images = board_data(self.server.root, url.path, query, inputs)
            payload = json.dumps(data, ensure_ascii=False, separators=(',', ':')).encode()
            etag = '"'+hashlib.sha256(payload).hexdigest()+'"'
            entry = inputs, payload, etag
            self.server.images.update(images)
            cache[self.path] = entry
            if len(cache) > 64:
                cache.popitem(last=False)
        cache.move_to_end(self.path)
        _, payload, etag = entry
        if self.headers.get('If-None-Match') == etag:
            self.send_response(304)
            self.send_header('ETag', etag)
            self.end_headers()
        else:
            self.send(payload, etag=etag)

    def stream_media(self, path, content_type):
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
        self.send_header('Content-Type', content_type)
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
        elif self.path == '/api/performance':
            if __package__:
                from .performance import history
            else:
                from performance import history
            try:
                self.send(json.dumps(history(self.server.root), ensure_ascii=False).encode())
            except (ValueError, OSError) as error:
                self.send(json.dumps(str(error)).encode(), status=500)
        elif self.path in ('/model_viewer.js','/performance.js','/vendor/three/viewer.js'):
            self.send((Path(__file__).parent/self.path[1:]).read_bytes(),'text/javascript; charset=utf-8')
        elif self.path == '/api':
            with self.server.lock:
                data, images = scan(self.server.root)
                self.server.images.update(images)
            self.send(json.dumps(data, ensure_ascii=False).encode())
        elif self.path.split('?',1)[0] in ('/api/index','/api/history','/api/detail','/api/gallery'):
            try:
                with self.server.lock:
                    self.load_board()
            except (ValueError, OSError, KeyError, TypeError) as error:
                return self.send(json.dumps(str(error)).encode(), status=400)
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
        elif self.path == '/music-lab':
            page = Path(__file__).with_name('music_lab.html').read_text('utf-8')
            score = ROOT / LAYERS.parent.parent / 'wanderer.json'
            song = json.dumps(json.loads(score.read_text('utf-8'))).replace('<', r'\u003c')
            self.send(page.replace('/*WANDERER_SCORE*/null', song).encode(), 'text/html; charset=utf-8')
        elif self.path == '/api/mixes':
            try:
                self.send(mixes(self.server.root))
            except (OSError, ValueError):
                self.send_error(409)
        elif re.fullmatch(r'/layers/[a-z]+\.flac', self.path):
            path = self.server.root / LAYERS / self.path.rsplit('/', 1)[1]
            if not safe(path, self.server.root) or not path.is_file():
                return self.send_error(404)
            self.stream_media(path, 'audio/flac')
        elif self.path == '/sfx':
            self.send(Path(__file__).with_name('sound_review.html').read_bytes(), 'text/html; charset=utf-8')
        elif self.path == '/api/sfx':
            root = self.server.root
            catalog = {name: [{'label': label, 'url': f'/sfx/{group}/{index}'}
                              for index, (label, path) in enumerate(entries)
                              if safe(root / path, root) and (root / path).is_file()]
                       for group, (name, entries) in enumerate(SFX.items())}
            self.send(json.dumps(catalog).encode())
        elif self.path in SFX_FILES:
            path = self.server.root / SFX_FILES[self.path]
            if not safe(path, self.server.root) or not path.is_file():
                return self.send_error(404)
            self.stream_media(path, 'audio/ogg' if path.suffix == '.ogg' else 'audio/wav')
        elif self.path == '/api/bgm':
            folder = self.server.root / 'output/bgm/dawdreamer'
            available = [url for url, name in BGM.items()
                         if safe(folder / name, self.server.root) and (folder / name).is_file()]
            self.send(json.dumps(available).encode())
        elif self.path == '/api/instruments':
            path = self.server.root / INSTRUMENTS / 'catalog.json'
            if not safe(path, self.server.root) or not path.is_file():
                return self.send(b'[]')
            items = []
            for item in json.loads(path.read_text(encoding='utf8')):
                name = str(item['id']) + '.wav'
                if (re.fullmatch(r'[0-9]{1,6}\.wav', name) and safe(path.parent / name, self.server.root)
                        and (path.parent / name).is_file()):
                    items.append(item)
            self.send(json.dumps(items).encode())
        elif re.fullmatch(r'/instruments/[0-9]{1,6}\.wav', self.path):
            path = self.server.root / INSTRUMENTS / self.path.rsplit('/', 1)[1]
            if not safe(path, self.server.root) or not path.is_file():
                return self.send_error(404)
            self.stream_media(path, 'audio/wav')
        elif self.path in BGM:
            path = self.server.root / 'output/bgm/dawdreamer' / BGM[self.path]
            if not safe(path, self.server.root) or not path.is_file():
                return self.send_error(404)
            self.stream_media(path, 'audio/ogg')
        elif self.path.startswith(('/image/', '/video/', '/model/')):
            path = self.server.images.get(self.path[7:])
            if not path or not path.is_file() or not safe(path, self.server.root):
                return self.send_error(404)
            if self.path.startswith('/video/') and path.suffix.lower() == '.mp4':
                return self.stream_media(path, 'video/mp4')
            if self.path.startswith('/model/') and path.suffix.lower() == '.glb':
                return self.send(path.read_bytes(),'model/gltf-binary')
            if not self.path.startswith('/image/') or path.suffix.lower() not in TYPES:
                return self.send_error(404)
            self.send(path.read_bytes(), TYPES[path.suffix.lower()])
        else:
            self.send_error(404)

    def do_POST(self):
        if (not self.local() or self.headers.get('Origin') != 'http://' + self.headers['Host']
                or self.headers.get('Content-Type') != 'application/json'
                or self.path not in ('/review', '/version', '/generate', '/api/mixes', '/api/temporary/delete')):
            return self.send_error(403)
        try:
            length = int(self.headers.get('Content-Length', 0))
            if not 0 < length <= 1024:
                return self.send_error(400)
            name = json.loads(self.rfile.read(length))
            with self.server.lock:
                if self.path == '/api/mixes':
                    return self.send(mixes(self.server.root, name))
                if self.path == '/api/temporary/delete':
                    entry = delete_temporary(self.server.root, name)
                    self.server.cache.clear()
                    self.server.images = {k: p for k, p in self.server.images.items() if not p.is_relative_to(entry)}
                    return self.send(b'true')
                if self.path == '/generate':
                    if not isinstance(name,dict) or not all(isinstance(name.get(k),str) for k in ('model','part')):
                        return self.send_error(400)
                    result = sync(self.server.root, name['model'], name['part'])
                    self.server.cache.clear()
                    return self.send(json.dumps(result).encode())
                if self.path == '/version':
                    if __package__:
                        from .model_storage import change
                    else:
                        from model_storage import change
                    keys=('model','part','version','action')
                    if not isinstance(name,dict) or not all(isinstance(name.get(k),str) for k in keys):
                        return self.send_error(400)
                    result=change(self.server.root,*(name[k] for k in keys))
                    return self.send(json.dumps(result).encode())
                if self.path == '/review':
                    if not isinstance(name, dict) or not all(isinstance(name.get(k), str) for k in
                                                           ('model', 'part', 'version', 'decision', 'reason')):
                        return self.send_error(400)
                    review(self.server.root, name['model'], name['part'], name['version'], name['decision'], name['reason'])
        except (ValueError, OSError, KeyError, TypeError, RuntimeError, subprocess.SubprocessError) as err:
            return self.send(json.dumps(str(err)).encode(), status=409)
        self.send(b'true')

    def log_message(self, *args):
        pass


def server(root=ROOT, port=0):
    http = ThreadingHTTPServer(('127.0.0.1', port), Board)
    http.root, http.images, http.lock = root, {}, threading.Lock()
    http.cache = OrderedDict()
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
