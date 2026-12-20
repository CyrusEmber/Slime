"""Pin and verify a trial or reviewed Ashen Dawn composition."""
import subprocess
from pathlib import Path

if __package__:
    from .model_records import PRODUCTION, local, digest
    from .model_body import key, anchor
    from .model_context import resolve, read, verified_checks
    from .model_spatial import write_record
    from .model_storage import paths, snapshot_path
else:
    from model_records import PRODUCTION, local, digest
    from model_body import key, anchor
    from model_context import resolve, read, verified_checks
    from model_spatial import write_record
    from model_storage import paths, snapshot_path


def composition(root, selector, confirmed):
    """Pin a plan even on a review-only checkout. Never accept a changed input."""
    if confirmed:
        selector = 'accepted'
    greave = resolve(root, 'ashen_dawn', 'greave_l', selector)
    # V2 is built into the leg project. Later studies pin their plate collection
    # in the individual revision, independently of the current board selection.
    preview = greave.inputs.get('preview', {})
    left = preview.get('objects', {}).get('left', {})
    if greave.version != 'v2' and not (
            greave.side == 'left' and preview.get('frame') == 'ashen_dawn/greave_l/rest-m'
            and left.get('collection') == '11 | Ashen Dawn - Greave plates.L'
            and not left.get('scene') and not left.get('prefix') and not left.get('exclude')
            and 'left' not in preview.get('mirrored', [])):
        raise ValueError(f'No verified collection mapping for {greave.id}')
    leg = resolve(root, 'ashen_dawn', 'leg_l', 'accepted' if confirmed else greave.dependencies.get('leg_l', 'v3'))
    if leg.version != 'v3' or leg.baseline != greave.baseline or leg.dependencies.get('greave_l') != 'v2':
        raise ValueError('Incompatible leg snapshot')
    whole = resolve(root, 'ashen_dawn', 'whole', 'accepted' if confirmed else 'v1')
    if whole.version != 'v1' or whole.baseline != leg.baseline:
        raise ValueError('Incompatible whole snapshot')
    folder = local(root, PRODUCTION / 'ashen_dawn/spatial' / greave.baseline)
    body = read(local(folder, greave.inputs['body']+'.json'))
    if body.pop('id') != greave.inputs['body'] or 'body_'+key(body) != greave.inputs['body']:
        raise ValueError('Stale body')
    config = dict(model=greave.model, version=greave.version, baseline=greave.baseline, body=greave.inputs['body'],
                  anchors={name: anchor(body, name) for name in greave.inputs['adjacent']},
                  design=greave.design, mode='confirmed' if confirmed else 'trial', revisions={}, hashes={},
                  poses=list(range(0, 91, 15)), views=['Front', 'Right', 'Back'],
                  renderer=digest(Path(__file__).with_name('model_blend_assembly.py')))
    for name, revision in [('whole', whole), ('leg', leg), ('greave', greave)]:
        path = local(root, revision.inputs['blend'])
        if not path.exists():
            home, store = paths(root, revision.model, revision.part)
            path = local(snapshot_path(home, store, revision.version), 'model.blend')
            # A newer candidate can move latest/ while the pinned reference
            # remains the adopted model. Verify its digest just like a snapshot.
            if not path.exists() and read(local(home, 'part.json')).get('current') == revision.version:
                path = local(home, 'model.blend')
        sha = revision.inputs['blend_sha256']
        if path.exists() and digest(path) != sha:
            raise ValueError(f'Stale blend: {path}')
        config[name] = path.relative_to(root).as_posix()
        config['revisions'][revision.part] = revision.version
        config['hashes'][name] = sha
    return config


def assemble(root, blender, selector='latest', confirmed=False):
    config = composition(root, selector, confirmed)
    missing = [config[name] for name in config['hashes'] if not local(root, config[name]).is_file()]
    if missing:
        return dict(status='skipped', revisions=config['revisions'], warnings=['Missing project: ' + p for p in missing])
    folder = local(root, PRODUCTION / 'ashen_dawn/assembly' / key(config))
    write_record(local(folder, 'composition.json'), config)
    manifest = local(folder, 'result.json')
    if not manifest.exists():
        command = [blender, '--background', '--factory-startup', '--disable-autoexec', '--python-exit-code', '1',
                   '--python', str(Path(__file__).with_name('model_blend_assembly.py')), '--', str(folder)]
        proc = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        if proc.returncode:
            raise RuntimeError(proc.stdout[-3000:].decode(errors='replace'))
        files = ['checks.json', *(view+'.png' for view in config['views'])]
        write_record(manifest, {name: digest(folder / name) for name in files})
    checks = verified_checks(folder, config)
    poses = [checks['static'], *checks['motion']]
    hits = [(row['angle'], name, item['intersections']) for row in poses
            for name, item in row['checks'].items() if item['intersections']]
    return dict(id=folder.name, mode=config['mode'], revisions=config['revisions'],
                path=folder.relative_to(root).as_posix(), issues=hits, untested=checks['untested'],
                joints=checks['joints'], static=checks['static'], motion=checks['motion'], clearance=checks['clearance'])
