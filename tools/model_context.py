"""Read pinned local evidence without rendering or writing."""
import json
from dataclasses import asdict
from pathlib import Path

if __package__:
    from .model_records import PRODUCTION, Model, Revision, completed_revisions, digest, local, identifier, rank
    from .model_body import anchor, key
else:
    from model_records import PRODUCTION, Model, Revision, completed_revisions, digest, local, identifier, rank
    from model_body import anchor, key


def read(path):
    return json.loads(path.read_text(encoding='utf-8'))


def review_states(folder):
    path = local(folder, 'review.json')
    record = read(path) if path.exists() else {}
    accepted = record.get('accepted_version')
    states = {}
    for item in record.get('decisions', []):
        version = item['version']
        if item['decision'] == 'changes':
            states[version] = ('changes', item['reason'])
        else:
            states.pop(version, None)
    if accepted:
        states[accepted] = ('accepted', '')
    return accepted, states


def resolve(root, model, part, selector):
    folder = local(root, PRODUCTION / identifier(model) / 'parts' / identifier(part))
    if not folder.is_dir():
        raise ValueError(f'Unknown subject: {model}/{part}')
    if selector == 'accepted':
        decisions = local(folder, 'review.json')
        selector = read(decisions).get('accepted_version') if decisions.exists() else None
        if not selector:
            raise ValueError(f'No accepted revision: {model}/{part}')
    if selector == 'latest':
        latest = next(completed_revisions(root, folder), None)
        if latest is None:
            raise ValueError(f'No completed revision: {model}/{part}')
        return latest
    rank(selector)
    path = local(folder, selector)
    if not (path / 'version.json').is_file():
        raise ValueError(f'Unknown revision: {model}/{part}/{selector}')
    return Revision.read(root, path)


def art_design(revision):
    # V4 used Hero1 contours. Preserve the build identity separately.
    if (revision.model, revision.part, revision.design) == ('ashen_dawn', 'greave_l', 'tripo_v5'):
        return 'silver_hd'
    return revision.design


def references(root, revision):
    design = art_design(revision)
    index_id = revision.inputs.get('registration')
    if design != revision.design and index_id == '2bfce06cbbc0a85b92a5':
        # Immutable pilot registration -> the matching Silver-HD registration.
        index_id = 'c3904369b6b0b60abb65'
    if not index_id:
        return {}
    path = local(root, PRODUCTION / revision.model / 'reference' / design / 'registered' / (index_id+'.json'))
    if not path.exists():
        return {}
    index = read(path)
    if index.pop('id') != index_id or key(index) != index_id or index['design'] != design or index['model'] != revision.model:
        raise ValueError(f'Conflicting registration: {path}')
    result = {}
    for row in index['views']:
        if row['part'] != revision.part:
            continue
        view = row['view']
        if view in result:
            result[view] = {'visibility': 'ambiguous', 'reason': 'Multiple registrations'}
            continue
        if row['visibility'] != 'missing':
            master = local(root, row['master'])
            if not master.is_file() or digest(master) != row['master_sha256']:
                row.update(visibility='stale', reason='Register changed master '+row['master'])
            for file, sha in row['files'].items():
                image = local(root, Path(row['directory']) / file)
                if not image.is_file() or digest(image) != sha:
                    row.update(visibility='stale', reason='Rebuild '+image.relative_to(root).as_posix())
                    break
        result[view] = row
    return result


def verified_checks(folder, config):
    hashes = read(local(folder, 'result.json'))
    expected = {'checks.json', *(view+'.png' for view in config['views'])}
    if set(hashes) != expected or any(digest(local(folder, name)) != sha for name, sha in hashes.items()):
        raise ValueError(f'Stale assembly: {folder.name}')
    check = read(local(folder, 'checks.json'))
    poses = [check['static'], *check['motion']]
    if [row['angle'] for row in poses] != config['poses']:
        raise ValueError('Missing poses')
    return check


def assembly_records(root, revision):
    directory = local(root, PRODUCTION / revision.model / 'assembly')
    for path in sorted(directory.glob('*/result.json')):
        folder = local(directory, path.parent.name)
        config = read(local(folder, 'composition.json'))
        if (key(config) != folder.name or config['baseline'] != revision.baseline
                or config['revisions'].get(revision.part) != revision.version):
            continue
        check = verified_checks(folder, config)
        poses = [check['static'], *check['motion']]
        hits = [dict(degrees=row['angle'], interface=name, triangles=measurement['intersections'])
                for row in poses for name, measurement in row['checks'].items() if measurement['intersections']]
        yield dict(id=folder.name, mode=config['mode'], revisions=config['revisions'], greave_design=config['design'],
                   path=folder.relative_to(root).as_posix(), views=config['views'], issues=hits,
                   untested=check['untested'], poses=[row['angle'] for row in poses], joints=check['joints'],
                   gaps_mm={k: v['sampled_gap_mm'] for k, v in check['static']['checks'].items()})


def context(root, model, part, selector, views, focus, interval=None, frame='world', design=None, feature=None):
    revision = resolve(root, model, part, selector)
    folder = revision.directory(root)
    base = local(root, PRODUCTION / model / 'spatial' / revision.baseline)
    inputs = revision.inputs
    gaps, images, cameras, anchors = [], [], {}, {}
    accepted, states = review_states(folder.parent)
    status, reason = states.get(revision.version, ('pending', ''))
    result = dict(id=revision.id, revision=revision.version, baseline=revision.baseline, design=art_design(revision),
                  build_design=revision.design,
                  source=revision.source_sha256, focus=focus, units='mm', axes=['left', 'back', 'up'],
                  dependencies=revision.dependencies, anchors=anchors, cameras=cameras, images=images,
                  review=status, accepted_version=accepted, issues=list(revision.issues),
                  gaps=gaps, checks=dict(revision.checks), sections=[])
    if reason:
        result['issues'].append(reason)
    if 'fit' in focus:
        result['assemblies'] = list(assembly_records(root, revision))
        for assembly in result['assemblies']:
            if assembly['issues']:
                result['checks']['fit'] = 'failed'
                result['issues'].extend(f"{hit['interface']} at {hit['degrees']} deg: {hit['triangles']} triangle pairs"
                                        for hit in assembly['issues'])
    source_ok = True
    try:
        Model.load(root, model).source(root, revision.source)
    except (OSError, ValueError) as error:
        gaps.append(dict(state='stale', input=str(error)))
        source_ok = False
    if design and design != art_design(revision):
        gaps.append(dict(state='conflict', input=design, pinned=art_design(revision), reason='Incompatible design'))
    refs = references(root, revision)
    body = local(base, inputs['body']+'.json') if 'body' in inputs else None
    if body and body.exists() and source_ok:
        record = read(body)
        if record.pop('id') != inputs['body'] or 'body_'+key(record) != inputs['body'] or record['geometry'] != revision.baseline:
            raise ValueError('Incompatible joint baseline')
        result['body'] = inputs['body']
        for name in inputs.get('adjacent', []):
            anchors[name] = anchor(record, name)
    else:
        gaps.append(dict(state='missing', input='joint baseline'))

    def picture(path, role, evidence, quality, visibility='visible', side=revision.side, **extra):
        images.append(dict(role=role, view=view, side=side, id=evidence, path=path.relative_to(root).as_posix(),
                           caption=f'{revision.id} {view} {role}', quality=quality, visibility=visibility, **extra))

    for view in views:
        row = refs.get(view, {'visibility': 'missing', 'reason': 'No registered view'})
        state = row['visibility']
        if state in ('missing', 'ambiguous', 'stale'):
            gaps.append(dict(view=view, state=state, input='art', reason=row['reason']))
        else:
            for file, role in [('registered.png', 'art'), ('context.png', 'context')]:
                picture(local(root, Path(row['directory']) / file), role, row['id'], row['quality'], state,
                        source_side=row['source_side'], source_view=row['source_view'], master=row['master_sha256'],
                        mirrored=row['mirrored'] and role == 'art', transform=row['transform'] if role == 'art' else None)
            if state in ('occluded', 'partial'):
                gaps.append(dict(view=view, state=state, input='art', reason='Hidden surfaces unknown'))
        projection = inputs.get('projections', {}).get(view)
        if projection and source_ok and local(base, projection['path']).exists():
            path = local(base, projection['path'])
            data = read(path)
            image = local(path.parent, 'source.png')
            if (key(data['inputs']) != projection['id'] or data['inputs']['geometry'] != revision.baseline
                    or data['inputs']['camera']['view'] != view or not image.is_file()
                    or digest(image) != data['files']['source.png']):
                gaps.append(dict(view=view, state='stale', input='projection'))
            else:
                picture(image, 'glb', projection['id'], 'measured', camera=data['inputs']['camera'],
                        membership=data['membership'])
        else:
            gaps.append(dict(view=view, state='missing', input='projection'))
        matches = [(c, m) for c in revision.cameras if c.view.lower() == view for m in revision.media
                   if m.camera == c.id and m.role == 'render']
        if len(matches) == 1:
            camera, media = matches[0]
            cameras[view] = asdict(camera)
            picture(local(folder, media.path), 'render', revision.id+'/'+media.id, 'pinned', sha256=media.sha256)
        else:
            gaps.append(dict(view=view, state='ambiguous' if matches else 'missing', input='render'))
    entry = inputs.get('sections', {}).get(frame)
    if entry and source_ok and local(base, entry['path']).is_file():
        path = local(base, entry['path'])
        sections = read(path)
        if sections['inputs']['geometry'] != revision.baseline or not path.stem.endswith(key(sections['inputs'])):
            raise ValueError('Incompatible sections')
        rows = sections['rows']
        if interval is not None:
            low, high = interval
            if low > high:
                raise ValueError('Expected increasing interval')
            rows = [r for r in rows if low <= r['offset_mm'] <= high]
        else:
            rows = [rows[i] for i in (0, len(rows)//4, len(rows)//2, 3*len(rows)//4, -1)]
        result.update(profile=path.relative_to(root).as_posix(), frame=frame, section_axes=sections['axes'],
                      node=sections['node'], primitive=sections['primitive'], unavailable=entry['unavailable'])
        for row in rows:
            i = row['selected']
            sample = dict(offset_mm=row['offset_mm'], origin_mm=row['origin_mm'], component=i,
                          id=f"{path.stem}/{row['offset_mm']}")
            if i is None:
                sample.update(reason=row['reason'])
            else:
                loop = row['components'][i]
                sample.update(loop['metrics'])
                if interval or feature:
                    points = loop['raw_mm'][:-1]
                    k = min(range(len(points)), key=lambda j: points[j][1]) if feature == 'front' else 0
                    sample.update(point_mm=points[k], face=loop['face_ids'][k])
            result['sections'].append(sample)
        if not rows:
            gaps.append(dict(state='missing', input='interval'))
    else:
        gaps.append(dict(state='missing', input=frame+' sections'))
    result['evidence'] = list(dict.fromkeys([revision.baseline, *[p['id'] for p in images],
                                             *[r['id'] for r in result['sections']]]))
    return result
