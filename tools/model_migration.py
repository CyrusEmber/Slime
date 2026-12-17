"""Rehearse migration and restore in isolation, including legacy aliases and Blender links."""
import json
import shutil
import tempfile
from pathlib import Path

if __package__:
    from .model_inventory import inventory, blend_paths
    from .model_records import PRODUCTION, digest, local
else:
    from model_inventory import inventory, blend_paths
    from model_records import PRODUCTION, digest, local


def mappings(scan):
    seen = set()
    for row in scan['files']:
        if not row['owner']:
            continue
        source = Path(row['source'])
        target = row['target']
        if target is None and source.parts[0] == 'output':
            target = PRODUCTION / row['owner'] / row['kind'] / 'legacy' / source
        if not target:
            continue
        path = Path(target)
        if path in seen or not row['sha256']:
            raise ValueError(f'Conflicting or incomplete mapping: {source}')
        seen.add(path)
        yield source, path, row['sha256']


def copy_verified(origin, destination, rows):
    copies = []
    for source, target, sha in rows:
        src, dst = local(origin, source), local(destination, target)
        if digest(src) != sha or (dst.exists() and digest(dst) != sha):
            raise ValueError(f'Conflicting migration file: {source} -> {target}')
        copies.append((src, dst, sha))
    for src, dst, sha in copies:
        if not dst.exists():
            dst.parent.mkdir(parents=True, exist_ok=True)
            with src.open('rb') as reader, dst.open('xb') as writer:
                shutil.copyfileobj(reader, writer)
        if digest(dst) != sha or digest(src) != sha:
            raise ValueError(f'Changed during copy: {src}')
    return len(copies)


def work_rows(scan):
    owners = {row['source']: row['owner'] for row in scan['files']}
    for source, target, sha in mappings(scan):
        model = owners[source.as_posix()]
        workspace = PRODUCTION / model
        if source.parts[0] == 'output':
            relative = source.relative_to('output')
        else:
            workspace /= 'archive'
            relative = source.relative_to('_backup/model-board')
        yield source, workspace / 'work' / relative, sha


def stage_work(root, blender):
    """Copy mutable builder work separately from completed, immutable part revisions."""
    scan = inventory(root, blender)
    summary = scan['summary']
    if summary['unchecked_blends'] or summary['unreadable'] or summary['active_writes']:
        raise ValueError('Incomplete inventory or active writes')
    if not local(root, PRODUCTION / '.gdignore').is_file():
        raise ValueError('Missing production import boundary')
    rows = list(work_rows(scan))
    if not rows:
        raise ValueError('No owned model outputs')
    manifest = local(root, PRODUCTION / 'work-migration.json')
    records = [dict(source=a.as_posix(), work=b.as_posix(), sha256=sha,
                    revision=target.as_posix()) for (a, b, sha), (_, target, _) in zip(rows, mappings(scan), strict=True)]
    if manifest.exists() and json.loads(manifest.read_text(encoding='utf8')) != records:
        raise ValueError('Legacy inventory changed since migration')
    count = copy_verified(root, root, rows)
    blends = {root / b for _, b, _ in rows if b.suffix.lower() == '.blend'}
    checked = {path for path, external, _ in blend_paths(blender, sorted(blends)) if not external}
    if blends != checked:
        raise ValueError(f'Unverified working blends: {blends-checked}')
    if not manifest.exists():
        with manifest.open('x', encoding='utf8') as stream:
            json.dump(records, stream, indent=2, ensure_ascii=False)
    return dict(copied=count, reopened=len(checked), mapping=manifest.relative_to(root).as_posix(),
                skipped=summary['unresolved'])


def rehearse(root, blender):
    scan = inventory(root, blender)
    summary = scan['summary']
    if summary['unchecked_blends'] or summary['unreadable']:
        raise ValueError('Inventory incomplete')
    manifest = local(root, PRODUCTION / 'work-migration.json')
    rows = list(work_rows(scan) if manifest.exists() else mappings(scan))
    if not rows:
        raise ValueError('No owned model outputs')
    with tempfile.TemporaryDirectory(dir=local(root, PRODUCTION)) as temp:
        stage, restore = Path(temp) / 'stage', Path(temp) / 'restore'
        if manifest.exists():
            records = json.loads(manifest.read_text(encoding='utf8'))
            if rows != [(Path(r['source']), Path(r['work']), r['sha256']) for r in records]:
                raise ValueError('Working copy and rollback inventory disagree')
            stage = root
        else:
            copy_verified(root, stage, rows)
        count = copy_verified(stage, restore, ((b, a, sha) for a, b, sha in rows))
        blends = {restore / a for a, _, _ in rows if a.suffix.lower() == '.blend'}
        reopened, unresolved = set(), []
        for path, external, _ in blend_paths(blender, sorted(blends)):
            reopened.add(path)
            for link in external:
                dependency = Path(link).resolve()
                if not dependency.is_relative_to(restore) or not dependency.is_file():
                    unresolved.append(dict(consumer=path.relative_to(restore).as_posix(), dependency=link))
        if reopened != blends:
            raise ValueError('Incomplete Blender restore check')
        return dict(restored=count, reopened=len(reopened), unresolved_links=unresolved,
                    missing_inputs=summary['missing_inputs'], skipped=summary['unresolved'],
                    active_writes=summary['active_writes'], archive_present=summary['archive_present'])
