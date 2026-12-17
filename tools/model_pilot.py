"""Controlled copy of Ashen Dawn's four existing production snapshots."""
import json
import shutil
from datetime import datetime, timezone
from pathlib import Path

from PIL import Image

if __package__:
    from .model_records import PRODUCTION, Model, Revision, Camera, Media, local, digest
    from .model_art import register
    from .model_body import body, greave_sections, key
    from .model_spatial import analyze, write_baseline, write_record
    from .model_projection import camera, projection
    from .model_inventory import inventory, blend_paths
else:
    from model_records import PRODUCTION, Model, Revision, Camera, Media, local, digest
    from model_art import register
    from model_body import body, greave_sections, key
    from model_spatial import analyze, write_baseline, write_record
    from model_projection import camera, projection
    from model_inventory import inventory, blend_paths


PILOT = [('whole', 'Rebuild', 'Ashen Dawn.blend', {}, 'Whole armor reconstruction'),
         ('greave_l', 'Assembly-Plate02', 'Ashen Dawn - Greave Assembly.blend', {'whole': 'v1'}, 'Left greave assembly'),
         ('leg_l', '03', 'Ashen Dawn - Left Leg.blend', {'greave_l': 'v2'}, 'Thigh and knee interfaces'),
         ('greave_l', '04', 'Ashen Dawn - Greave Plates.L.blend', {'leg_l': 'v3'}, 'Separated shin and calf plates')]


def restore_pilot(root, target):
    copies = []
    for i, (part, *_) in enumerate(PILOT, 1):
        folder = local(root, PRODUCTION / 'ashen_dawn' / 'parts' / part / f'v{i}')
        revision = Revision.read(root, folder)
        for name, sha in revision.inputs['rollback'].items():
            if Path(name).parent != Path(f'output/ashen_dawn_{i:02}'):
                raise ValueError(f'Invalid rollback destination: {name}')
            source = local(folder, Path('legacy') / Path(name).parent.name / Path(name).name)
            dest = local(target, name)
            if digest(source) != sha or (dest.exists() and digest(dest) != sha):
                raise ValueError(f'Conflicting rollback file: {name}')
            copies.append((source, dest, sha))
    for source, dest, sha in copies:
        if not dest.exists():
            dest.parent.mkdir(parents=True, exist_ok=True)
            with source.open('rb') as src, dest.open('xb') as dst:
                shutil.copyfileobj(src, dst)
        if digest(dest) != sha:
            raise ValueError(f'Invalid restored file: {dest}')
    return len(copies)


def register_recaptures(root):
    """Shin.build renders the inherited V2 plates alone in the V3 leg scene before V4."""
    parts = local(root, PRODUCTION / 'ashen_dawn/parts')
    old = Revision.read(root, parts / 'greave_l/v2')
    leg = Revision.read(root, parts / 'leg_l/v3')
    new = Revision.read(root, parts / 'greave_l/v4')
    if (new.dependencies.get('leg_l') != leg.version or leg.dependencies.get('greave_l') != old.version
            or new.parent != old.version or not old.baseline == leg.baseline == new.baseline):
        raise ValueError('Unexpected greave lineage')
    hashes = {}
    for revision in (old, leg, new):
        blend = local(revision.directory(root), revision.inputs['blend'])
        hashes[revision.id] = digest(blend)
        if hashes[revision.id] != revision.inputs['rollback'][revision.inputs['legacy']+'/'+blend.name]:
            raise ValueError(f'Stale snapshot: {blend}')
    folder = new.directory(root)
    views = {}
    for camera in new.cameras:
        name = '03-'+camera.view+'.png'
        path = local(folder, Path(new.inputs['blend']).parent / name)
        sha = new.inputs['rollback'][new.inputs['legacy']+'/'+name]
        if digest(path) != sha:
            raise ValueError(f'Stale recapture: {path}')
        with Image.open(path) as image:
            if list(image.size) != camera.settings['size']:
                raise ValueError(f'Unexpected dimensions: {path}')
            image.verify()
        views[camera.view.lower()] = dict(path=path.relative_to(folder).as_posix(), sha256=sha,
                                          camera=key(vars(camera)))
    write_record(folder / 'recaptures.json', dict(subject=old.id, host=new.id, hashes=hashes, views=views))


def stage(root, blender):
    root = root.resolve()
    model = Model.load(root, 'ashen_dawn')
    folder = local(root, PRODUCTION / model.id)
    scan = inventory(root, blender)
    files = {item['source']: item for item in scan['files'] if item['kind'] == 'output' and item['owner'] == model.id}
    blocked = [path for path in scan['summary']['active_writes'] if path.startswith('output/ashen_dawn_')]
    blocked += [path for path in scan['summary']['unchecked_blends'] if path in files]
    blocked += [d['path'] for d in scan['dependencies'] if d['kind'] == 'blend' and d['consumer'] in files]
    if blocked or any(not f['sha256'] for f in files.values()):
        raise ValueError(f'Unverified pilot inputs: {blocked}')
    report, surfaces = analyze(root, model.id)
    spatial = write_baseline(root, report).parent
    joints = body(report, surfaces)
    write_record(spatial / (joints['id']+'.json'), joints)
    leg = next(n['node'] for n in report['nodes'] if n['name'] == 'tripo_part_1')
    sections = greave_sections(spatial, joints, next(s for s in surfaces if s.node == leg))
    registration = register(root, model.id, 'silver_hd')
    projections = {view: projection(spatial, report, joints, surfaces, view) for view in ('front', 'left', 'back', 'right')}
    results = []
    for number, (part, prefix, blend, deps, changes) in enumerate(PILOT, 1):
        version = f'v{number}'
        source = Path(f'output/ashen_dawn_{number:02}')
        dest = local(folder, Path('parts') / part / version)
        design = 'tripo_v5' if number == 4 else 'silver_hd'
        mapping = {name: item['sha256'] for name, item in files.items() if Path(name).parent == source}
        if (source / blend).as_posix() not in mapping:
            raise ValueError(f'Missing source: {blend}')
        legacy = dest / 'legacy' / source.name
        if (dest / 'version.json').exists():
            revision = Revision.read(root, dest)
            if mapping != revision.inputs['rollback']:
                raise ValueError(f'Legacy snapshot changed: {source}')
            for name, sha in mapping.items():
                if digest(local(legacy, Path(name).name)) != sha:
                    raise ValueError(f'Conflicting copy: {name}')
            results.append(revision.id)
            continue
        if dest.exists():
            raise ValueError(f'Pending directory: {dest}')
        legacy.mkdir(parents=True)
        cameras, media, blends = [], [], []
        for name, sha in mapping.items():
            original = local(root, name)
            target = legacy / original.name
            with original.open('rb') as src, target.open('xb') as dst:
                shutil.copyfileobj(src, dst)
            if digest(target) != sha or digest(original) != sha:
                raise ValueError(f'Copy mismatch: {name}')
            if target.suffix == '.blend':
                blends.append(target)
            if target.suffix.lower() == '.png':
                with Image.open(target) as image:
                    size = list(image.size)
                    image.verify()
                if not target.stem.startswith(prefix+'-'):
                    continue
                view = target.stem[len(prefix)+1:]
                center = [[0, 0, 745], [120, 18, 325], [105, -5, 605], [120, 18, 325]][number-1]
                scale = [1600, 480, 500, 480][number-1]
                if view in ('Oblique', 'ThreeQuarter'):
                    x = 1 if view == 'Oblique' else -.7
                    norm = (1+x*x)**.5
                    axes = [[1/norm, x/norm, 0], [0, 0, -1], [-x/norm, 1/norm, 0]]
                else:
                    axes = camera(model.id, view.lower())['axes']
                settings = dict(size=size, center_mm=center, samples=[5, 6, 8, 8][number-1],
                                composition=mapping[(source / blend).as_posix()], snapshot=number)
                cid = 'c_' + key([view, axes, scale, settings])
                cameras.append(Camera(cid, view, 'rest', axes, scale, [0, 0, *size], 'dawn_studio', settings))
                media.append(Media('render_'+view.lower(), 'render', cid, target.relative_to(dest).as_posix(), sha))
        checked = {path for path, external, _ in blend_paths(blender, blends) if not external}
        if checked != set(blends):
            raise ValueError(f'Unverified Blender copies: {set(blends)-checked}')
        inputs = dict(rollback=mapping, blend=(legacy / blend).relative_to(dest).as_posix(),
                      registration=registration['id'], body=joints['id'], legacy=source.as_posix())
        if part == 'greave_l':
            inputs.update(projections=projections, sections=sections, adjacent=['knee_l', 'ankle_l'])
        evidence = [row['id'] for row in registration['views'] if row['part'] == part and 'id' in row]
        evidence.extend([report['id'], joints['id']])
        timestamp = datetime.fromtimestamp((root / source / blend).stat().st_mtime, timezone.utc).isoformat()
        revision = Revision(model.id, part, version, 'both' if number == 1 else 'left', 'v2' if number == 4 else None,
                            'original', model.sources['original']['sha256'], report['id'], design, deps, cameras, media,
                            evidence, inputs, changes, {'migration': 'passed', 'fit': 'pending'},
                            ['Joint frames estimated. Clearance and motion require review.'], timestamp)
        revision.publish(root)
        results.append(revision.id)
    register_recaptures(root)
    return dict(revisions=results, verified_files=sum(len(Revision.read(root, folder / 'parts' / p / f'v{i}').inputs['rollback'])
                                                      for i, (p, *_) in enumerate(PILOT, 1)))
