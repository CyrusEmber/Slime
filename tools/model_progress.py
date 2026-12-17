"""Separate production, automated verification and human acceptance."""
import json
import os
from datetime import datetime, timezone
from pathlib import Path
from tempfile import NamedTemporaryFile

if __package__:
    from .model_records import Progress, PRODUCTION, local
    from .model_context import resolve, read, review_states
else:
    from model_records import Progress, PRODUCTION, local
    from model_context import resolve, read, review_states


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


def review(root, model, part, version, decision, reason=''):
    if decision not in ('accepted', 'changes') or (decision == 'changes' and not reason.strip()):
        raise ValueError('请填写修改原因。')
    revision = resolve(root, model, part, version)
    if revision.version != version:
        raise ValueError('请指定确切版本。')
    path = local(revision.directory(root).parent, 'review.json')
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
    accepted, states = review_states(local(root, PRODUCTION / model / 'parts' / part))
    for version in candidates:
        version['review'], reason = states.get(version['version'], ('pending', ''))
        if reason:
            version['issues'] = [*version['issues'], reason]
    latest = candidates[0] if candidates else {}
    return Progress(f'{model}/{part}', model, title, latest.get('design', ''), latest.get('review', 'pending'),
                    [v['version'] for v in candidates], list(latest.get('views', {}).values()), latest.get('changes', ''),
                    latest.get('checks', {}), latest.get('issues', []), accepted, latest.get('updated_at', ''))
