"""Separate production, automated verification and human acceptance."""
import json
import os
from datetime import datetime, timezone
from pathlib import Path
from tempfile import NamedTemporaryFile

if __package__:
    from .model_records import Progress, digest, local, unit
    from .model_context import resolve, read, review_states
    from .model_storage import paths, snapshot_path
else:
    from model_records import Progress, digest, local, unit
    from model_context import resolve, read, review_states
    from model_storage import paths, snapshot_path


def summarize(records):
    counts = dict(total=0, produced=0, verified=0, accepted=0)
    for record in records:
        if record.status == 'archived':
            continue
        counts['total'] += 1
        if not record.versions:
            continue
        counts['produced'] += 1
        counts['verified'] += bool(record.checks) and all(v == 'passed' for v in record.checks.values())
        counts['accepted'] += record.accepted_version == record.versions[0]
    return counts


def verify_delivery(root, revision):
    """Recheck pinned files from disk, independently of the board's display cache."""
    inputs = revision.inputs
    if not inputs.get('blend_sha256') and not inputs.get('preview_sha256'):
        return
    home, store = paths(root, revision.model, revision.part)
    base = snapshot_path(home, store, revision.version)
    if not base.exists():
        config = local(home, 'part.json')
        if config.is_file() and read(config).get('current') == revision.version:
            base = home
        elif inputs.get('migrated') and not inputs.get('preview_sha256'):
            # Portable archives can have only the calibrated stills validated by resolve().
            return
    if digest(local(base, 'model.blend')) != inputs.get('blend_sha256'):
        raise ValueError('Blender 工程与登记版本不符，未记录验收。')
    index = local(base, 'preview.json')
    if inputs.get('preview_sha256') or index.is_file():
        if inputs.get('preview_sha256') and digest(index) != inputs['preview_sha256']:
            raise ValueError('3D 预览索引与登记版本不符，未记录验收。')
        preview = read(index)
        if preview['sha256'] != inputs['blend_sha256'] or not preview['files']:
            raise ValueError('3D 预览与工程不匹配，未记录验收。')
        for asset in preview['files'].values():
            if digest(local(base, asset['file'])) != asset['sha256']:
                raise ValueError('3D 预览文件已改变，未记录验收。')


def review(root, model, part, version, decision, reason=''):
    if decision not in ('accepted', 'changes') or (decision == 'changes' and not reason.strip()):
        raise ValueError('请填写修改原因。')
    revision = resolve(root, model, part, version)
    if revision.version != version:
        raise ValueError('请指定确切版本。')
    if decision == 'accepted':
        verify_delivery(root, revision)
    path = local(root, unit(model,part)/'review.json')
    record = read(path) if path.exists() else dict(accepted_version=None, decisions=[])
    record['decisions'].append(dict(version=version, decision=decision, reason=reason.strip(),
                                    updated_at=datetime.now(timezone.utc).isoformat()))
    if decision == 'accepted':
        record['accepted_version'] = version
    elif record['accepted_version'] == version:
        record['accepted_version'] = None
    with NamedTemporaryFile(dir=path.parent, suffix='.tmp', delete=False) as stream:
        stream.write(json.dumps(record, indent=2, ensure_ascii=False).encode())
    os.replace(stream.name, path)
    return record


def progress(root, model, part, title, versions):
    candidates = [v for v in versions if v.get('status') == 'complete']
    accepted, states = review_states(local(root, unit(model,part)))
    for version in candidates:
        version['review'], reason = states.get(version['version'], ('pending', ''))
        if reason:
            version['issues'] = [*version['issues'], reason]
    latest = candidates[0] if candidates else {}
    return Progress(f'{model}/{part}', model, title, latest.get('design', ''), latest.get('review', 'pending'),
                    [v['version'] for v in candidates], list(latest.get('views', {}).values()), latest.get('changes', ''),
                    latest.get('checks', {}), latest.get('issues', []), accepted, latest.get('updated_at', ''))
