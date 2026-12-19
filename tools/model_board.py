"""Run python tools/model_board.py to review local model renders."""
import hashlib
import json
import re
import threading
import webbrowser
import subprocess
from dataclasses import asdict
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlsplit

if __package__:
    from . import model_catalog as catalog
    from .model_sync import DraftWatcher
    from .review_media import galleries
    from .model_compare import compare, layer, paired_layers
    from .model_progress import progress, review, summarize
    from .model_context import art_design, assembly_records, references
    from .model_records import histories, rank as revision_rank
else:
    import model_catalog as catalog
    from model_sync import DraftWatcher
    from review_media import galleries
    from model_compare import compare, layer, paired_layers
    from model_progress import progress, review, summarize
    from model_context import art_design, assembly_records, references
    from model_records import histories, rank as revision_rank

ROOT = Path(__file__).resolve().parents[1]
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


def scan(root):
    images, groups = {}, {}
    registry = dict(catalog.manifests(root))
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

    catalog.enrich(root,registry,groups,shot)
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
    models.extend(galleries(root, shot, safe))
    return dict(models=models), images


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
        elif self.path in ('/model_viewer.js','/vendor/three/viewer.js'):
            self.send((Path(__file__).parent/self.path[1:]).read_bytes(),'text/javascript; charset=utf-8')
        elif self.path == '/api':
            with self.server.lock:
                data, self.server.images = scan(self.server.root)
                data['sync'] = {'/'.join(key): status for key, status in self.server.drafts.status.copy().items()}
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
        elif self.path.startswith(('/image/', '/video/', '/model/')):
            path = self.server.images.get(self.path[7:])
            if not path or not path.is_file() or not safe(path, self.server.root):
                return self.send_error(404)
            if self.path.startswith('/video/') and path.suffix.lower() == '.mp4':
                return self.video(path)
            if self.path.startswith('/model/') and path.suffix.lower() == '.glb':
                return self.send(path.read_bytes(),'model/gltf-binary')
            if not self.path.startswith('/image/') or path.suffix.lower() not in TYPES:
                return self.send_error(404)
            self.send(path.read_bytes(), TYPES[path.suffix.lower()])
        else:
            self.send_error(404)

    def do_POST(self):
        if (not self.local() or self.headers.get('Origin') != 'http://' + self.headers['Host']
                or self.headers.get('Content-Type') != 'application/json' or self.path not in ('/review', '/version')):
            return self.send_error(403)
        try:
            length = int(self.headers.get('Content-Length', 0))
            if not 0 < length <= 1024:
                return self.send_error(400)
            name = json.loads(self.rfile.read(length))
            with self.server.lock:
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
        except (ValueError, OSError, KeyError, RuntimeError, subprocess.SubprocessError) as err:
            return self.send(json.dumps(str(err)).encode(), status=409)
        self.send(b'true')

    def log_message(self, *args):
        pass


def server(root=ROOT, port=0):
    http = ThreadingHTTPServer(('127.0.0.1', port), Board)
    http.root, http.images, http.lock = root, {}, threading.Lock()
    http.drafts = DraftWatcher(root)
    return http


if __name__ == '__main__':
    with server() as http, http.drafts:
        url = f'http://127.0.0.1:{http.server_port}/'
        print(url, '  Ctrl+C to stop', flush=True)
        webbrowser.open(url)
        try:
            http.serve_forever()
        except KeyboardInterrupt:
            pass
