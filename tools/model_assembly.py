"""Pin and verify a trial or reviewed Ashen Dawn composition."""
import json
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
    if confirmed:
        selector = 'accepted'
    greave = resolve(root, 'ashen_dawn', 'greave_l', selector)
    if greave.version not in ('v2', 'v4', 'v5', 'v6'):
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
        path = local(root,revision.inputs['blend'])
        if not path.exists():
            home, store = paths(root, revision.model, revision.part)
            path = local(snapshot_path(home, store, revision.version), 'model.blend')
        sha = digest(path)
        if sha != revision.inputs['blend_sha256']:
            raise ValueError(f'Stale blend: {path}')
        config[name] = path.relative_to(root).as_posix()
        config['revisions'][revision.part] = revision.version
        config['hashes'][name] = sha
    return config


def assemble(root, blender, selector='latest', confirmed=False):
    config = composition(root, selector, confirmed)
    folder = local(root, PRODUCTION / 'ashen_dawn/assembly' / key(config))
    write_record(folder / 'composition.json', config)
    manifest = folder / 'result.json'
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
