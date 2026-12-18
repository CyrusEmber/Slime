"""Production manifests and immutable revision records."""
import hashlib
import json
import os
import re
import tempfile
from dataclasses import asdict, dataclass, field
from pathlib import Path

PRODUCTION = Path('production/models')
LOCAL = Path('production/.local')
REFERENCES = Path('ref/models')


def unit(model, part):
    return PRODUCTION / identifier(model) / ('assembly' if part == 'assembly' else 'parts/'+identifier(part))


def history(folder):
    return folder/'history'


def section_path(root, revision, relative):
    key = Path(revision.model)/'spatial'/revision.baseline/relative
    path = local(root, PRODUCTION/key)
    return path if path.is_file() else local(root, LOCAL/key)


def identifier(value):
    if not re.fullmatch(r'[a-z][a-z0-9_-]*', value):
        raise ValueError(f'Invalid ID: {value}')
    return value


def rank(version):
    if not re.fullmatch(r'v[1-9][0-9]*', version):
        raise ValueError(f'Expected a pinned revision: {version}')
    return int(version[1:])


def local(base, relative):
    path = Path(relative)
    if path.anchor or '..' in path.parts or not path.parts:
        raise ValueError(f'Invalid path: {relative}')
    current = base
    for part in path.parts:
        current /= part
        if current.is_symlink() or (hasattr(current, 'is_junction') and current.is_junction()):
            raise ValueError(f'Linked path: {current}')
    return current


def digest(path):
    with path.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def original_defect(path):
    """Consult the model catalog before opening a registered original."""
    path = path.resolve()
    for home in path.parents:
        if home.parent.name != 'models' or home.parent.parent.name != 'ref':
            continue
        catalog = home / 'reference.json'
        if catalog.is_file():
            relative = path.relative_to(home.parent.parent.parent)
            for item in json.loads(catalog.read_text(encoding='utf-8')).get('files', []):
                if item.get('known_defect') and Path(item['path']) == relative:
                    return item['known_defect']
    return None


def manifest_data(path):
    """Resolve part-local profiles while retaining inline manifests for older models."""
    data = json.loads(path.read_text(encoding='utf-8'))
    for part, config in data.get('parts', {}).items():
        file = local(path.parent, unit(data['id'], part).relative_to(PRODUCTION/data['id']) / 'part.json')
        if file.is_file():
            details = json.loads(file.read_text(encoding='utf-8'))
            if config.keys() & details.keys():
                raise ValueError(f'Duplicate part settings: {file}')
            config.update(details)
    return data


@dataclass(frozen=True)
class Model:
    id: str
    title: str
    sources: dict
    parts: dict = field(default_factory=dict)

    @classmethod
    def load(cls, root, model):
        path = local(root, PRODUCTION / identifier(model) / 'model.json')
        record = cls(**manifest_data(path))
        if model != record.id:
            raise ValueError(f'Model mismatch: {path}')
        return record

    def source(self, root, key):
        source = self.sources.get(key)
        if source is None:
            matches = [entry['asset'] for part in self.parts.values() for entry in part.get('models', [])
                       if entry.get('source') == key and 'asset' in entry]
            if len(matches) != 1:
                raise KeyError(key)
            source = matches[0]
        path = local(root, source['path'])
        if reason := original_defect(path):
            raise ValueError(f'Excluded original: {reason}')
        if digest(path) != source['sha256']:
            raise ValueError(f'Stale source: {path}')
        return path


@dataclass(frozen=True)
class Camera:
    id: str
    view: str
    pose: str
    transform: list
    scale_mm: float
    crop: list
    lighting: str
    settings: dict


@dataclass(frozen=True)
class Media:
    id: str
    role: str
    camera: str
    path: str
    sha256: str


@dataclass(frozen=True)
class Revision:
    model: str
    part: str
    version: str
    side: str
    parent: str | None
    source: str
    source_sha256: str
    baseline: str
    design: str
    dependencies: dict
    cameras: list[Camera]
    media: list[Media]
    evidence: list[str]
    inputs: dict
    changes: str
    checks: dict
    issues: list[str]
    updated_at: str

    @property
    def id(self):
        return f'{self.model}/{self.part}/{self.version}'

    def directory(self, root):
        rank(self.version)
        return local(history(local(root, unit(self.model,self.part))), self.version)

    def validate(self, root):
        folder = self.directory(root)
        model = Model.load(root, self.model)
        if self.source_sha256 != model.sources[self.source]['sha256']:
            raise ValueError('Revision source hash differs from model manifest')
        if self.parent and rank(self.parent) >= rank(self.version):
            raise ValueError('Parent must precede revision')
        if self.side not in ('left', 'right', 'both', 'center'):
            raise ValueError(f'Invalid side: {self.side}')
        for value in (self.baseline, self.design, *self.dependencies):
            identifier(value)
        for version in self.dependencies.values():
            rank(version)
        cameras = {identifier(camera.id) for camera in self.cameras}
        if len(cameras) != len(self.cameras) or len({identifier(m.id) for m in self.media}) != len(self.media):
            raise ValueError('Duplicate camera or media ID')
        if not self.media or not self.evidence or not self.inputs:
            raise ValueError('Missing media, evidence or generation inputs')
        for item in self.media:
            path = local(folder, item.path)
            if item.camera not in cameras or not path.stat().st_size or digest(path) != item.sha256:
                raise ValueError(f'Invalid media: {item.id}')

    def publish(self, root):
        folder = self.directory(root)
        self.validate(root)
        Model.load(root, self.model).source(root, self.source)
        with tempfile.NamedTemporaryFile(dir=folder, suffix='.tmp', delete=False) as temp:
            tmp = Path(temp.name)
        try:
            tmp.write_text(json.dumps(asdict(self), ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
            os.link(tmp, folder / 'version.json')
        finally:
            tmp.unlink()

    @classmethod
    def read(cls, root, folder, *, skip_historical=False):
        data = json.loads(local(folder, 'version.json').read_text(encoding='utf-8'))
        if not isinstance(data,dict):
            raise ValueError(f'Invalid version record: {folder}')
        if data.get('historical'):
            if skip_historical:
                return None
            raise ValueError('该版本只有历史记录，缺少正式标定数据')
        data['cameras'] = [Camera(**row) for row in data['cameras']]
        data['media'] = [Media(**row) for row in data['media']]
        revision = cls(**data)
        if folder != revision.directory(root):
            raise ValueError(f'Revision mismatch: {folder}')
        revision.validate(root)
        return revision


@dataclass(frozen=True)
class Progress:
    id: str
    parent: str
    title: str
    target: str
    status: str
    versions: list[str]
    media: list
    changes: str
    checks: dict
    issues: list[str]
    accepted_version: str | None
    updated_at: str


def completed_revisions(root, part, pending=None):
    part = history(part)
    for folder in sorted(part.glob('v*'), key=lambda p: (len(p.name), p.name), reverse=True):
        if not local(part, folder.name).is_dir():
            continue
        try:
            revision = Revision.read(root, folder, skip_historical=True)
            if revision is None:
                continue
        except (OSError, ValueError, KeyError, TypeError) as error:
            if pending is not None:
                pending[folder.name] = str(error) if (folder / 'version.json').exists() else 'pending write'
            continue
        yield revision


def histories(root):
    production = local(root, PRODUCTION)
    if not production.exists():
        return
    if not local(production, '.gdignore').is_file():
        raise ValueError('Missing production .gdignore')
    for manifest in sorted(production.glob('*/model.json')):
        model = Model.load(root, manifest.parent.name)
        units = sorted(local(manifest.parent, 'parts').glob('*'))
        if (manifest.parent/'assembly/history').is_dir():
            units.append(manifest.parent/'assembly')
        for part in units:
            if not local(manifest.parent,part.relative_to(manifest.parent)).is_dir():
                continue
            pending = {}
            complete = list(completed_revisions(root, part, pending))
            yield model, part.name, complete, pending
