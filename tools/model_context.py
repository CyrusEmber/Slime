"""Read pinned local evidence and cache requested design views."""
import hashlib
import json
import struct
from dataclasses import asdict
from pathlib import Path

if __package__:
    from .model_spatial import glb_summary
    from .model_records import PRODUCTION, section_path, REFERENCES, history, unit, Model, Revision, completed_revisions, digest, local, identifier, rank
    from .model_body import anchor, key
else:
    from model_spatial import glb_summary
    from model_records import PRODUCTION, section_path, REFERENCES, history, unit, Model, Revision, completed_revisions, digest, local, identifier, rank
    from model_body import anchor, key


def read(path):
    return json.loads(path.read_text(encoding='utf-8'))


def source_evidence(root, revision):
    """Report missing originals while leaving independently pinned views usable."""
    model = Model.load(root, revision.model)
    try:
        model.source(root, revision.source)
    except FileNotFoundError:
        return model.sources[revision.source]['path']


def section_profile(root, revision, entry):
    path = section_path(root, revision, entry['path'])
    if not path.is_file():
        return path, None
    manifest = local(root, PRODUCTION / revision.model / 'spatial' / revision.baseline / 'sections.sha256.json')
    expected = read(manifest).get(path.name) if manifest.is_file() else None
    raw = path.read_bytes()
    if expected is not None and hashlib.sha256(raw).hexdigest() != expected:
        raise ValueError(f'Stale sections: {path}')
    data = json.loads(raw)
    if (data['inputs']['geometry'] != revision.baseline or not path.stem.endswith(key(data['inputs']))
            or len(data['rows']) != entry['count']):
        raise ValueError('Incompatible sections')
    return path, data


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
    folder = local(root, unit(model, part))
    if not folder.is_dir():
        raise ValueError(f'Unknown subject: {model}/{part}')
    if selector == 'current':
        selector=read(folder/'part.json').get('current')
        if not selector:
            raise ValueError('尚未设为当前')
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
    path = local(history(folder), selector)
    if not (path / 'version.json').is_file():
        raise ValueError(f'Unknown revision: {model}/{part}/{selector}')
    return Revision.read(root, path)


def art_design(revision):
    # V4 used Hero1 contours. Preserve the build identity separately.
    if (revision.model, revision.part, revision.design) == ('ashen_dawn', 'greave_l', 'tripo_v5'):
        return 'silver_hd'
    return revision.design


def part_registration(profile, design):
    # A part can receive review art after its immutable renders were published.
    if not design:
        return None
    if profile.get('design') == design:
        return profile.get('inputs', {}).get('registration')
    # Keep unpinned, earlier renders on their own design when the brief changes.
    return profile.get('prior_registrations', {}).get(design)


def design_master(root, model, row):
    master = local(root,row['master'])
    if not master.is_file():
        index_path = local(root,REFERENCES/model/'reference.json')
        if index_path.is_file():
            asset = next((f for f in read(index_path)['files'] if f['role']=='artwork'
                          and f['sha256']==row['master_sha256']),None)
            if asset:
                master = local(root,asset['path'])
    if not master.is_file():
        # Older registrations can share artwork across models.
        for candidate in (root/REFERENCES).glob('*/artwork/**/'+master.name):
            candidate = local(root,candidate.relative_to(root))
            if candidate.is_file() and digest(candidate)==row['master_sha256']:
                master = candidate
                break
    return master


def references(root, revision, views=None):
    design = art_design(revision)
    index_id = revision.inputs.get('registration')
    if design != revision.design and index_id == '2bfce06cbbc0a85b92a5':
        # Immutable pilot registration -> the matching Silver-HD registration.
        index_id = 'c3904369b6b0b60abb65'
    if not index_id and design:
        path = local(root, unit(revision.model, revision.part) / 'part.json')
        if path.is_file():
            index_id = part_registration(read(path), design)
    if not index_id:
        return {}
    path = local(root, REFERENCES / revision.model / 'registration' / design / 'registered' / (index_id+'.json'))
    if not path.exists():
        return {}
    index = read(path)
    if index.pop('id') != index_id or key(index) != index_id or index['design'] != design or index['model'] != revision.model:
        raise ValueError(f'Conflicting registration: {path}')
    # An additional review angle can reuse a registered drawing. Keep its
    # source view and pixel transform intact, and only use the revision's map.
    shared = revision.inputs.get('reference_views', {})
    requested = None if views is None else set(views)
    wanted = None if requested is None else requested | {shared[v] for v in requested if v in shared}
    result = {}
    for row in index['views']:
        if row['part'] != revision.part or (wanted is not None and row['view'] not in wanted):
            continue
        if 'directory' in row:
            row['directory'] = (REFERENCES/revision.model/'registration'/design/'parts'/revision.part/row['view']/row['id']).as_posix()
        view = row['view']
        if view in result:
            result[view] = {'visibility': 'ambiguous', 'reason': 'Multiple registrations'}
            continue
        if row['visibility'] != 'missing':
            master = design_master(root,revision.model,row)
            if not master.is_file() or digest(master) != row['master_sha256']:
                row.update(visibility='stale', reason='Register changed master '+row['master'])
            else:
                if __package__:
                    from .model_art import cached_view
                else:
                    from model_art import cached_view
                row['directory'] = cached_view(root,row,master)
        result[view] = row
    result.update({view: dict(result[source], view=view) for view, source in shared.items()
                   if source in result and view not in result})
    return result if requested is None else {v: row for v, row in result.items() if v in requested}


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


def assembly_record(root, folder, config):
    check = verified_checks(folder, config)
    poses = [check['static'], *check['motion']]
    hits = [dict(degrees=row['angle'], interface=name, triangles=measurement['intersections'])
            for row in poses for name, measurement in row['checks'].items() if measurement['intersections']]
    return dict(id=folder.name, mode=config['mode'], revisions=config['revisions'], greave_design=config['design'],
                path=folder.relative_to(root).as_posix(), views=config['views'], issues=hits,
                untested=check['untested'], poses=[row['angle'] for row in poses], joints=check['joints'],
                gaps_mm={k: v['sampled_gap_mm'] for k, v in check['static']['checks'].items()})


def assembly_records(root, revision, *others, watch=None):
    """Scan once for the selected versions of one part, in selection order."""
    groups = {(r.baseline, r.version): [] for r in (revision, *others)}
    directory = local(root, PRODUCTION / revision.model / 'assembly')
    if watch:
        watch(directory)
    for path in sorted(directory.glob('*/result.json')):
        folder = local(directory, path.parent.name)
        composition = local(folder, 'composition.json')
        if watch:
            watch(composition)
        config = read(composition)
        if key(config) != folder.name:
            continue
        group = groups.get((config['baseline'], config['revisions'].get(revision.part)))
        if group is not None:
            if watch:
                watch(local(folder, 'result.json'))
                watch(local(folder, 'checks.json'))
            group.append(assembly_record(root, folder, config))
    for group in groups.values():
        yield from group


def indexed_images(root, home, result, views):
    """Supplement migrated records without rewriting immutable history."""
    folder = local(home, 'evidence/' + result['revision'])
    path = local(folder, 'index.json')
    if not path.is_file():
        return
    index = read(path)
    source = result['inputs']
    blend = local(root, source['blend'])
    camera = local(folder, 'camera.json')
    valid = (source['blend_sha256'] == index['blend_sha256'] and
             (not blend.exists() or digest(blend) == index['blend_sha256']) and
             camera.is_file() and digest(camera) == index['camera_sha256'])
    if not blend.exists():
        result['gaps'].append(dict(state='missing', input='snapshot'))
    result.update(design=index['design'], art_from=index['art_from'])
    for view in views:
        for role, item in index['views'].get(view, {}).items():
            if any(i['role'] == role and i['view'] == view for i in result['images']):
                continue
            image = local(root, item['path'])
            if role == 'art' and image.name == 'registered.png' and not image.exists():
                record = image.parent/'registration.json'
                if record.is_file():
                    row = read(record)
                    master = design_master(root, row['model'], row)
                    if master.is_file() and digest(master) == row['master_sha256']:
                        if __package__:
                            from .model_art import cached_view
                        else:
                            from model_art import cached_view
                        image = local(root,cached_view(root,row,master)) / image.name
                        item = dict(item,path=image.relative_to(root).as_posix())
            if (role == 'render' and not valid) or not image.is_file() or digest(image) != item['sha256']:
                result['gaps'].append(dict(view=view, state='stale', input=role))
                continue
            result['images'].append(dict(item, role=role, view=view))


def part_originals(root, model, part):
    directory = REFERENCES / identifier(model) / 'originals' / identifier(part)
    folder = local(root, directory)
    catalog = local(root, REFERENCES / model / 'reference.json')
    registered = {Path(item['path']): item for item in
                  (read(catalog).get('files', []) if catalog.is_file() else [])
                  if directory in Path(item['path']).parents}
    files = {p.relative_to(root) for p in folder.rglob('*') if p.is_file()}
    formats = {'.glb', '.gltf', '.fbx', '.obj', '.blend'}
    has_model = any(p.suffix.lower() in formats for p in files)
    rows = []
    for path in sorted(files | registered.keys()):
        if path.suffix.lower() not in formats and (path.suffix.lower() != '.zip' or has_model):
            continue
        if reason := registered.get(path, {}).get('known_defect'):
            rows.append(dict(path=path.as_posix(), status='excluded', reason=reason))
            continue
        file = local(root, path)
        row = dict(path=path.as_posix(), status='missing')
        rows.append(row)
        if not file.is_file():
            continue
        sha = digest(file)
        row['status'] = ('new' if path not in registered else
                         'registered' if sha == registered[path]['sha256'] else 'changed')
        if path.suffix.lower() == '.glb':
            try:
                row['geometry'] = glb_summary(file)
            except (ValueError, KeyError, IndexError, TypeError, struct.error, OverflowError):
                row['geometry'] = 'unavailable'
    return rows


def working_context(root, model, part, selector, views, focus, *options, skip_originals=False):
    home = local(root, unit(model, part))
    config = local(home, 'part.json')
    current = read(config).get('current') if config.is_file() else None
    originals = None if skip_originals else part_originals(root, model, part)
    draft = local(root, Path('production/.local') / model / part / 'draft.blend')
    if selector == 'current' and not current and (originals or draft.is_file()):
        result = brief_context(root, dict(id=f'{model}/{part}/unselected', revision=None,
                               focus=focus, images=[], gaps=[dict(state='missing', input='current')]), views)
    else:
        result = context(root, model, part, selector, views, focus, *options, brief=True,
                         skip_originals=skip_originals)
    result.update(current=current, originals=originals)
    result.setdefault('revision_source', None)
    if result.get('draft'):
        meta = local(root, Path(result['draft']).with_name('draft.json'))
        result['draft_parent'] = read(meta).get('parent') if meta.is_file() else None
    return result


def brief_context(root, result, views):
    if __package__:
        from .model_storage import snapshot_path
    else:
        from model_storage import snapshot_path
    fields = ('id', 'revision', 'design', 'art_from', 'review', 'issues', 'gaps', 'checks', 'revision_source')
    brief = {k: result[k] for k in fields if k in result}
    model, part, version = result['id'].split('/')
    base = Path('production/.local') / model / part
    for name, path in [('draft', base / 'draft.blend'), ('snapshot', base / version / 'model.blend')]:
        if name == 'snapshot' and not result['revision']:
            continue
        if name == 'snapshot':
            snap = snapshot_path(local(root,unit(model,part)),local(root,base),version)
            path = snap.relative_to(root)/'model.blend'
        if local(root, path).is_file():
            brief[name] = path.as_posix()
    roles = {'art', 'render'}
    if 'fit' in result['focus'] or 'profile' in result:
        roles.update(('glb', 'context'))
        for key in ('dependencies', 'anchors', 'sections', 'frame', 'units', 'axes'):
            if key in result:
                brief[key] = result[key]
    brief['images'] = [{k: item[k] for k in ('view', 'role', 'path', 'id', 'mirrored', 'visibility', 'quality')
                        if k in item} for item in result['images'] if item['role'] in roles]
    for view in views:
        for role in ('render', 'art'):
            if not any(i.get('view') == view and i.get('role', i.get('input')) == role
                       for i in brief['images'] + brief['gaps']):
                brief['gaps'].append(dict(view=view, state='missing', input=role))
    return brief


def context(root, model, part, selector, views, focus, interval=None, frame='world', design=None, feature=None,
            *, brief=False, skip_originals=False):
    home=local(root,unit(model,part))
    if selector=='current':
        selector=read(home/'part.json').get('current')
        if not selector:
            raise ValueError('尚未设为当前')
    if selector=='latest' and (home/'history').exists():
        selector=max((p.parent.name for p in (home/'history').glob('v*/version.json')),key=rank,default='latest')
    if selector not in ('latest','accepted'):
        rank(selector)
        file=local(home,'history/'+selector+'/version.json')
        if file.exists() and (data:=read(file)).get('historical'):
            display=data['inputs']['display']
            images=[]
            for kind,role in [('views','render'),('refs','art'),('projections','glb')]:
                for name,item in display[kind].items():
                    if name.lower() in views and digest(local(root,item['path']))==item['sha256']:
                        images.append(dict(item,view=name.lower(),role=role))
            result = dict(id=f'{model}/{part}/{selector}',revision=selector,images=images,focus=focus,
                        dependencies=data.get('dependencies',{}),issues=display['issues'],inputs=data['inputs'],
                        gaps=[dict(state='missing',input='未登记标定数据，仅供目视参考')])
            indexed_images(root, home, result, views)
            return brief_context(root, result, views) if brief else result
    revision = resolve(root, model, part, selector)
    folder = revision.directory(root)
    base = local(root, PRODUCTION / model / 'spatial' / revision.baseline)
    inputs = revision.inputs
    gaps, images, cameras, anchors = [], [], {}, {}
    accepted, states = review_states(local(root,unit(model,part)))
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
    source_ok = not skip_originals
    if brief:
        result['revision_source'] = Model.load(root, model).sources[revision.source]['path']
    try:
        if not skip_originals and (missing := source_evidence(root, revision)):
            gaps.append(dict(state='missing', input=missing))
    except (OSError, ValueError) as error:
        gaps.append(dict(state='stale', input=str(error)))
        source_ok = False
    if design and design != art_design(revision):
        gaps.append(dict(state='conflict', input=design, pinned=art_design(revision), reason='Incompatible design'))
    refs = references(root, revision, views if brief else None)
    visual_only = brief and 'fit' not in focus and interval is None and not feature
    body = local(base, inputs['body']+'.json') if 'body' in inputs else None
    if not visual_only and body and body.exists() and source_ok:
        record = read(body)
        if record.pop('id') != inputs['body'] or 'body_'+key(record) != inputs['body'] or record['geometry'] != revision.baseline:
            raise ValueError('Incompatible joint baseline')
        result['body'] = inputs['body']
        for name in inputs.get('adjacent', []):
            anchors[name] = anchor(record, name)
    elif not visual_only:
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
        if not visual_only and projection and source_ok and local(base, projection['path']).exists():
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
        elif not visual_only:
            gaps.append(dict(view=view, state='missing', input='projection'))
        matches = [(c, m) for c in revision.cameras if c.view.lower() == view for m in revision.media
                   if m.camera == c.id and m.role == 'render']
        if len(matches) == 1:
            camera, media = matches[0]
            cameras[view] = asdict(camera)
            picture(local(folder, media.path), 'render', revision.id+'/'+media.id, 'pinned', sha256=media.sha256)
        else:
            gaps.append(dict(view=view, state='ambiguous' if matches else 'missing', input='render'))
    if visual_only:
        return brief_context(root, result, views)
    entry = inputs.get('sections', {}).get(frame)
    path, sections = section_profile(root, revision, entry) if entry and source_ok else (None, None)
    if sections:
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
    return brief_context(root, result, views) if brief else result
