"""Production manifests and immutable revision records."""
import hashlib
import json
import os
import re
import tempfile
from dataclasses import asdict, dataclass
from pathlib import Path

PRODUCTION = Path('assets/models/production')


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


@dataclass(frozen=True)
class Model:
    id: str
    title: str
    sources: dict

    @classmethod
    def load(cls, root, model):
        path = local(root, PRODUCTION / identifier(model) / 'model.json')
        record = cls(**json.loads(path.read_text(encoding='utf-8')))
        if model != record.id:
            raise ValueError(f'Model mismatch: {path}')
        return record

    def source(self, root, key):
        source = self.sources[key]
        path = local(root, source['path'])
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
        return local(root, PRODUCTION / identifier(self.model) / 'parts' / identifier(self.part) / self.version)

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
    def read(cls, root, folder):
        data = json.loads(local(folder, 'version.json').read_text(encoding='utf-8'))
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
    for folder in sorted(part.glob('v*'), key=lambda p: (len(p.name), p.name), reverse=True):
        if not local(part, folder.name).is_dir():
            continue
        try:
            revision = Revision.read(root, folder)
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
        for part in sorted(local(manifest.parent, 'parts').glob('*')):
            if not local(manifest.parent / 'parts', part.name).is_dir():
                continue
            pending = {}
            complete = list(completed_revisions(root, part, pending))
            yield model, part.name, complete, pending
