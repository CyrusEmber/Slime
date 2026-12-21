"""Directory and history metadata for the local board. Keep media out of these lists."""
import json
import re
from functools import lru_cache

if __package__:
    from .model_catalog import assembly_runs
    from .model_records import PRODUCTION, Model, Revision, identifier, local, rank
    from .model_storage import paths, snapshot_path, state_of
    from .model_context import part_registration, review_states
else:
    from model_catalog import assembly_runs
    from model_records import PRODUCTION, Model, Revision, identifier, local, rank
    from model_storage import paths, snapshot_path, state_of
    from model_context import part_registration, review_states


def stamp(path):
    try:
        info = path.stat()
        return info.st_mtime_ns, info.st_size, info.st_ino
    except FileNotFoundError:
        return None


@lru_cache(maxsize=256)
def metadata(path, signature):
    # Each version is immutable once published. Re-read edited records independently.
    return json.loads(path.read_text(encoding='utf-8'))


class Inputs:
    def __init__(self):
        self.files = {}

    def watch(self, path):
        if path not in self.files:
            self.files[path] = stamp(path)
        return self.files[path]

    def read(self, path):
        return metadata(path, self.watch(path))

    def changed(self):
        return any(stamp(path) != old for path, old in self.files.items())


def directory(root, inputs, names):
    base = local(root, PRODUCTION)
    if inputs.watch(base) and not inputs.watch(local(base, '.gdignore')):
        raise ValueError('Missing production .gdignore')
    models = []
    for path in sorted(base.glob('*/model.json'), key=lambda p: (p.parent.name != 'hero1', p)):
        model = identifier(path.parent.name)
        record = inputs.read(local(base, model+'/model.json'))
        if record['id'] != model:
            raise ValueError('Model mismatch')
        parts = dict(record.get('parts', {}))
        # Old manifests may only list sources. Discover units, never walk their histories.
        folder = local(path.parent, 'parts')
        inputs.watch(folder)
        for item in sorted(folder.glob('*/history')):
            parts.setdefault(identifier(item.parent.name), {})
        if inputs.watch(local(path.parent, 'assembly/history')):
            parts.setdefault('assembly', {})
        if not parts and record.get('sources'):
            parts['whole'] = {}
        if parts:
            models.append(dict(id=model, name=record['title'], parts=[
                dict(id=identifier(k), name=v.get('title', names.get(k, k)), aliases=v.get('aliases', []))
                for k, v in parts.items()]))
    return models


class Subject:
    """Resolve one unit without merging the other units' part.json files."""
    def __init__(self, root, model, part, inputs):
        self.root, self.model, self.part, self.inputs = root, model, part, inputs
        self.home, self.store = paths(root, model, part)
        manifest = inputs.read(local(root, PRODUCTION / model / 'model.json'))
        if manifest['id'] != model:
            raise ValueError('Model mismatch')
        self.manifest = manifest
        config = dict(manifest.get('parts', {}).get(part, {}))
        path = local(self.home, 'part.json')
        self.profile = {}
        if inputs.watch(path):
            self.profile = inputs.read(path)
            if config.keys() & self.profile.keys():
                raise ValueError('Duplicate part settings')
            config.update(self.profile)
        assembly_runs(root, model, config, inputs.read, inputs.watch)
        self.config = config
        self.folder = local(self.home, 'history')
        inputs.watch(self.folder)
        inputs.watch(local(self.home, 'review.json'))
        inputs.watch(local(self.home, 'latest/revision.json'))
        self.sources_only = (part == 'whole' and not manifest.get('parts') and
                             not any(self.home.parent.glob('*/history')))

    def compositions(self):
        if self.part == 'assembly':
            self.inputs.watch(self.home)
            for path in sorted(self.home.glob('*/result.json')):
                folder = local(self.home, path.parent.name)
                self.inputs.watch(folder/'result.json')
                yield folder.name, self.inputs.read(local(folder, 'composition.json'))

    def history(self):
        rows = []
        if self.sources_only:
            return [dict(token='source-'+name, label=name, rank=0) for name in self.manifest['sources']]
        _, decisions = review_states(self.home)
        folders = [p for p in self.folder.glob('v*') if re.fullmatch(r'v[1-9][0-9]*', p.name)]
        latest = max((rank(p.name) for p in folders if (p/'version.json').is_file()), default=0)
        for folder in folders:
            version = folder.name
            try:
                data = self.inputs.read(local(self.folder, version+'/version.json'))
                if (data['model'], data['part'], data['version']) != (self.model, self.part, version):
                    raise ValueError('Version mismatch')
                settings = data['inputs']
                display = settings.get('display', {})
                state = '未采用' if data['inputs'].get('discarded') else state_of(self.config, version, latest)
                blocked = bool(settings.get('blocked') or settings.get('external') or not settings.get('blend_sha256'))
                if state == '候选' and not blocked:
                    snap = snapshot_path(self.home, self.store, version)
                    blocked = not self.inputs.watch(local(snap, 'model.blend'))
                label = display.get('label', version.upper())
                rows.append(dict(token=version, revision=version, rank=rank(version), state=state,
                                 label=label+' · '+('仅供查看' if blocked and state=='候选' else state),
                                 blocked=blocked, design=data.get('design'),
                                 review=None if data.get('historical') else decisions.get(version, ('pending',))[0],
                                 hasViews=bool(display.get('views') or data.get('cameras')),
                                 hasRefs=bool(display.get('refs') or settings.get('registration') or
                                              part_registration(self.profile, data.get('design')) or
                                              self.config.get('references') or
                                              any(m['role']=='reference' for m in data.get('media', []))),
                                 hasVideo=bool(settings.get('video') or any(m['role']=='video' for m in data.get('media', []))),
                                 hasProjection=bool(display.get('projections') or settings.get('projections')),
                                 hasMesh=bool(settings.get('mesh') or settings.get('preview') or
                                              (state=='当前' and self.config.get('exports')))))
            except (OSError, KeyError, TypeError, ValueError):
                rows.append(dict(token=version, rank=-10000, label=version.upper()+' · 待完成', status='pending'))
        for sheet in self.config.get('sheets', []):
            rows.append(dict(token='sheet'+str(sheet['rank']), label=sheet['label'], rank=sheet['rank'],
                             hasViews=bool(sheet.get('views')), hasRefs=bool(sheet.get('refs') or self.config.get('references')),
                             hasProjection=bool(sheet.get('projections'))))
        for entry in self.config.get('models', []):
            row = next((v for v in rows if v['rank']==entry['rank']), None)
            if row is None:
                row = dict(token='sheet'+str(entry['rank']), label=entry['label'], rank=entry['rank'])
                rows.append(row)
            row.update(hasMesh=True, hasVideo=bool(entry.get('video')))
        for token, composition in self.compositions():
            number = rank(composition['revisions']['greave_l'])
            label = '试装' if composition['mode']=='trial' else '已确认装配'
            rows.append(dict(token=token, rank=number, label=f'{label} V{number}', hasViews=True))
        return sorted(rows, key=lambda row: row['rank'], reverse=True)

    def selection(self, tokens):
        """Read the requested A/B rows and their explicitly pinned dependencies."""
        config = dict(self.config)
        for name in ('sheets', 'models'):
            config[name] = [row for row in config.get(name, []) if 'sheet'+str(row['rank']) in tokens]
        record = dict(self.manifest, parts={self.part: config})
        if self.sources_only:
            record.update(parts={}, sources={k:v for k,v in record['sources'].items() if 'source-'+k in tokens})
        model = Model(**record)
        versions = {v for v in tokens if re.fullmatch(r'v[1-9][0-9]*', v)}
        dependencies = {self.part: versions}
        for token, composition in self.compositions():
            if token in tokens:
                for name in ('greave_l', 'whole'):
                    dependencies.setdefault(name, set()).add(composition['revisions'][name])
        self.inputs.watch(local(self.store, 'draft.blend'))
        entries = []
        for part, wanted in dependencies.items():
            home, store = paths(self.root, self.model, part)
            revisions, pending = [], {}
            for version in sorted(wanted, key=rank, reverse=True):
                folder = local(home, 'history/'+version)
                if not folder.is_dir():
                    raise ValueError('版本不存在，请刷新。')
                snap = snapshot_path(home, store, version)
                for path in (folder, folder/'version.json', folder/'recaptures.json', store/version, snap,
                             snap/'model.blend', snap/'preview.json', home/'model.blend'):
                    self.inputs.watch(path)
                try:
                    data = self.inputs.read(local(folder, 'version.json'))
                    for media in data.get('media', []):
                        self.inputs.watch(local(folder, media['path']))
                    settings = data['inputs']
                    for group in settings.get('display', {}).values():
                        if isinstance(group, dict):
                            for asset in group.values():
                                if isinstance(asset, dict) and 'path' in asset:
                                    self.inputs.watch(local(self.root, asset['path']))
                    if 'mesh' in settings:
                        self.inputs.watch(local(self.root, settings['mesh']['path']))
                    revision = Revision.read(self.root, folder, skip_historical=True)
                    if revision:
                        revisions.append(revision)
                except (OSError, ValueError, KeyError, TypeError) as error:
                    pending[version] = str(error)
            if wanted:
                entries.append((model, part, revisions, pending))
        return {self.model: record}, entries, versions
