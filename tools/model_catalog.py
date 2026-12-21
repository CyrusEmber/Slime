"""Local catalog, source-aware derived previews and portable review media."""
import json
import os
import shutil
import struct
import subprocess
import tempfile
from functools import lru_cache
from pathlib import Path

if __package__:
    from .model_records import PRODUCTION, LOCAL, REFERENCES, unit, digest, identifier, local, rank, manifest_data
else:
    from model_records import PRODUCTION, LOCAL, REFERENCES, unit, digest, identifier, local, rank, manifest_data


ART = REFERENCES/'hero1/artwork'
HERO_CROPS = {
    'arms': {'Front': [645, 436, 282, 344], 'Back': [23, 440, 282, 344],
             'Left': [376, 428, 282, 344], 'Right': [268, 447, 296, 360], 'Top': [1228, 176, 422, 425]},
    'knee': {'Front': [478, 952, 240, 240], 'Left': [334, 953, 240, 240]},
    'cuirass': {'Front': [233, 202, 475, 475], 'Left': [237, 202, 475, 475], 'Back': [230, 202, 475, 475]},
    'fauld': {'Front': [243, 531, 455, 364], 'Left': [233, 541, 460, 368],
              'Right': [238, 541, 460, 368], 'Back': [236, 545, 460, 368]},
    'cuisse': {'Front': [429, 696, 284, 426], 'Left': [320, 681, 292, 438], 'Back': [210, 702, 288, 432]},
    'greave': {'Front': [489, 989, 260, 520], 'Left': [359, 981, 265, 530], 'Back': [190, 990, 264, 528]},
    'boot': {'Front': [522, 1373, 296, 236.8], 'Left': [273, 1362, 329, 263.2], 'Back': [154, 1390, 288, 230.4]},
}


def read(path):
    return json.loads(path.read_text(encoding='utf-8'))


def write(path, record):
    data = (json.dumps(record, ensure_ascii=False, indent=2)+'\n').encode()
    if path.is_file() and path.read_bytes() == data:
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False, suffix='.tmp') as stream:
        stream.write(data)
    os.replace(stream.name, path)


def assembly_runs(root, model, config, load=read, exists=Path.is_file):
    """Use the latest assembly even when no movie for that mesh has been captured."""
    if not config.get('assembly_runs'):
        return
    latest = unit(model, 'assembly') / 'latest'
    if not exists(local(root, latest/'revision.json')):
        config['models'] = []
        return
    revision = load(local(root, latest/'revision.json'))['version']
    rank(revision)
    preview = load(local(root, latest/'preview.json'))
    if preview['source'] != (LOCAL/model/'assembly'/revision/'model.blend').as_posix():
        raise ValueError('整装预览与版本不一致，请在同步完成后刷新。')
    mesh = preview['files']['center']
    asset = dict(path=(latest/mesh['file']).as_posix(), sha256=mesh['sha256'])
    config['models'] = []
    for view in config['assembly_runs']:
        key = identifier(view['source'])
        item = dict(view, asset=asset, frame=preview['profile']['frame'])
        item['label'] = revision.upper() + ' · ' + view['label']
        movie = LOCAL/model/'run'/mesh['sha256']/(key+'.mp4')
        if exists(local(root, movie)):
            item['video'] = movie.as_posix()
        else:
            item['label'] += ' · 待录制'
        config['models'].append(item)


def manifests(root):
    base = local(root, PRODUCTION)
    for path in sorted(base.glob('*/model.json')):
        model = identifier(path.parent.name)
        record = manifest_data(local(base, model+'/model.json'))
        if record['id'] != model:
            raise ValueError(path)
        for config in record.get('parts', {}).values():
            assembly_runs(root, model, config)
        yield model, record


def enrich(root, catalog, groups, shot, *, versions=None):
    for model, manifest in catalog.items():
        parts = groups.setdefault(model, {})
        if not parts and not manifest.get('parts'):
            for name, source in manifest['sources'].items():
                file = local(root,source['path'])
                state = '源文件已登记 · 待配置预览' if current(file,source['sha256']) else '源文件缺失或已变更'
                parts.setdefault('whole',[]).append(dict(label=name,rank=0,folder='',views={},refs={},pairs={},
                                                          changes=source['path'],issue=state))
        for part, config in manifest.get('parts', {}).items():
            identifier(part)
            timeline(root,model,part,config,parts.setdefault(part,[]),shot,versions=versions)
            for model_entry in config.get('models', []):
                source = model_entry.get('asset') or manifest['sources'][model_entry['source']]
                file = local(root,source['path'])
                group = parts.setdefault(part,[])
                item = next((v for v in group if v['rank']==model_entry['rank']),None)
                if item is None:
                    item = dict(label=model_entry['label'],rank=model_entry['rank'],folder='',views={},refs={},pairs={})
                    group.append(item)
                if file.suffix.lower()=='.glb' and current(file,source['sha256']):
                    identity=model_entry.get('frame',model+'/'+part+'/'+model_entry['source'])
                    item['meshes']={'center':dict(key=shot(file)[0],frame=identity)}
                else:
                    item.setdefault('issues',[]).append('模型源文件缺失或过期')
                if model_entry.get('video'):
                    clip=shot(local(root,model_entry['video']))
                    if clip:
                        item['video']=clip[0]
            for row in parts.get(part, []):
                for view, ref in config.get('references',{}).items():
                    path=local(root,ref['path'])
                    if current(path,ref['sha256']):
                        row['refs'].setdefault(view,shot(path,ref.get('crop')))
                    else:
                        row.setdefault('issues',[]).append(view+' 原画缺失或过期')


def profile_for(root, model, part):
    return manifest_data(local(root, PRODUCTION / identifier(model) / 'model.json'))['parts'][identifier(part)]


@lru_cache(maxsize=2048)
def cached_hash(path, mtime, size):
    return digest(path)


def current(path, expected):
    if not path.is_file():
        return False
    stat = path.stat()
    return cached_hash(path, stat.st_mtime_ns, stat.st_size) == expected


def validate_glb(path):
    data = path.read_bytes()
    if len(data)<20:
        raise ValueError(f'Truncated GLB {path}')
    magic, version, size, length, kind = struct.unpack_from('<4sIIII', data)
    if (magic, version, size, kind) != (b'glTF', 2, len(data), 0x4E4F534A):
        raise ValueError(f'Invalid GLB {path}')
    doc = json.loads(data[20:20+length])
    if not doc.get('meshes') or doc.get('extensionsUsed') and any(
            ext not in ('KHR_materials_specular', 'KHR_materials_ior', 'KHR_materials_clearcoat',
                        'KHR_materials_transmission', 'KHR_materials_sheen', 'KHR_materials_unlit',
                        'KHR_materials_emissive_strength', 'KHR_materials_volume') for ext in doc['extensionsUsed']):
        raise ValueError(f'Unexpected GLB geometry or extensions: {doc.get("extensionsUsed")}')
    if any('uri' in item for key in ('buffers', 'images') for item in doc.get(key, [])):
        raise ValueError('External GLB resource')
    return doc


def previews(root, specs, blender):
    jobs = []
    with tempfile.TemporaryDirectory(dir=root/'temp') as temp:
        scratch = Path(temp)
        for model, part, version, source in specs:
            rank(version)
            record = local(root,unit(model,part)/'history'/version/'version.json')
            pinned = read(record)['inputs'].get('preview') if record.exists() else None
            profile = pinned or profile_for(root, model, part)['preview']
            path = local(root, source)
            out = local(root,LOCAL/model/part/version)
            stamp = dict(source=source, sha256=digest(path), profile=profile)
            index = out / 'preview.json'
            if index.exists():
                old = read(index)
                if not all(old[key] == value for key, value in stamp.items()):
                    raise ValueError(f'Changed input, use a new version: {index}')
                if set(old['files'])==set(profile['objects']) and all(current(local(out,row['file']), row['sha256']) for row in old['files'].values()):
                    continue
            jobs.append((out, dict(stamp, out=str(scratch / str(len(jobs))))))
        if not jobs:
            return 0
        batch = scratch / 'jobs.json'
        write(batch, [job for _, job in jobs])
        worker = Path(__file__).with_name('model_preview_blender.py')
        subprocess.run([blender, '-b', '--factory-startup', '--disable-autoexec', '--python-exit-code', '1',
                        '-P', str(worker), '--', str(batch)], cwd=root, check=True)
        for out, job in jobs:
            files = {}
            stage = Path(job.pop('out'))
            if not current(local(root, job['source']), job['sha256']):
                raise ValueError('Source changed during export')
            for side in job['profile']['objects']:
                path = stage / (identifier(side)+'.glb')
                doc = validate_glb(path)
                info = read(path.with_suffix('.json'))
                if sum('mesh' in node for node in doc['nodes']) != info['meshes']:
                    raise ValueError(f'Unexpected mesh count: {path}')
                files[side] = dict(info, file=path.name, sha256=digest(path), bytes=path.stat().st_size)
            out.mkdir(parents=True, exist_ok=True)
            for file in files.values():
                shutil.copyfile(stage/file['file'], out/file['file'])
            write(out/'preview.json', dict(job, files=files))
        return len(jobs)


def attach_preview(root, base, item, shot):
    path = local(base,'preview.json')
    if not path.is_file():
        return
    row = read(path)
    source = local(base,'model.blend')
    if not source.is_file():
        item.setdefault('issues', []).append('工程缺失 · 仅有已登记预览')
    if source.exists() and not current(source, row['sha256']):
        item.setdefault('issues', []).append('工程已改变，3D 预览过期')
        return
    for side, file in row['files'].items():
        asset = local(base, file['file'])
        if asset.suffix.lower()=='.glb' and current(asset, file['sha256']):
            key = shot(asset)
            if key:
                item.setdefault('meshes', {})[side] = dict(key=key[0], frame=row['profile']['frame'],
                                                      mirrored=side in row['profile'].get('mirrored', []))
        else:
            item.setdefault('issues', []).append('3D 预览缺失或损坏')


def audit(root):
    if __package__:
        from .model_records import histories
        from .model_storage import snapshot_path
    else:
        from model_records import histories
        from model_storage import snapshot_path
    errors, warnings = [], []
    counts = dict(versions=0, meshes=0, art=0)
    for model,part,versions,pending in histories(root):
        counts['versions'] += len(versions)
        errors.extend(f'{model.id}/{part}/{key}: {value}' for key,value in pending.items())
    for model,manifest in manifests(root):
        for row in manifest['sources'].values():
            if not current(local(root,row['path']),row['sha256']):
                warnings.append(row['path'])
        for part,config in manifest.get('parts',{}).items():
            if config.get('current'):
                home=local(root,unit(model,part))
                try:
                    version=config['current']
                    rank(version)
                    sha = config.get('blend_sha256') or read(local(home,'history/'+version+'/version.json'))['inputs']['blend_sha256']
                    if not current(local(home,'model.blend'),sha):
                        errors.append(str(home/'model.blend'))
                    for asset in config.get('exports',{}).values():
                        if local(home,asset['file']).exists() and not current(local(home,asset['file']),asset['sha256']):
                            errors.append(str(home/asset['file']))
                except (OSError,KeyError,ValueError,TypeError) as exc:
                    errors.append(f'{model}/{part}: {exc}')
            for entry in config.get('models',[]):
                file=entry.get('asset') or manifest['sources'][entry['source']]
                path=local(root,file['path'])
                if entry.get('asset') and not current(path,file['sha256']):
                    warnings.append(file['path'])
                if entry.get('video') and not local(root,entry['video']).is_file():
                    warnings.append(entry['video'])
        for path in (root/LOCAL/model).glob('*/v*/preview.json'):
            row = read(path)
            if not current(local(root,row['source']),row['sha256']):
                warnings.append(row['source'])
            for file in row['files'].values():
                asset=local(path.parent,file['file'])
                if not current(asset,file['sha256']):
                    errors.append(str(asset))
                else:
                    validate_glb(asset)
                    counts['meshes']+=1
    index = root/REFERENCES/'shared/art.json'
    if index.exists():
        for file in read(index).values():
            counts['art']+=1
            if not current(local(root,file['path']),file['sha256']):
                errors.append(file['path'])
    counts.update(numbered=0,snapshots=0,recoverable=0)
    for path in (root/PRODUCTION).glob('*/**/history/v*/version.json'):
        try:
            data=read(path)
            inputs=data['inputs']
            rank(data['version'])
            expected=local(root,unit(data['model'],data['part'])/'history'/data['version']/'version.json')
            if path!=expected or not isinstance(inputs,dict):
                raise ValueError('记录与版本目录不匹配')
        except (OSError,KeyError,TypeError,ValueError) as exc:
            errors.append(f'{path}: {exc}')
            continue
        counts['numbered']+=1
        if inputs.get('blend_sha256'):
            store=local(root,LOCAL/data['model']/data['part'])
            snap=local(snapshot_path(path.parents[2],store,data['version']),'model.blend')
            if current(snap,inputs['blend_sha256']):
                counts['snapshots']+=1
                if not inputs.get('blocked') and not inputs.get('external'):
                    counts['recoverable']+=1
            else:
                (errors if snap.exists() else warnings).append(str(snap))
        for group in ('views','pairs','refs','projections'):
            for file in inputs.get('display',{}).get(group,{}).values():
                if not current(local(root,file['path']),file['sha256']):
                    errors.append(file['path'])
    return dict(counts=counts,errors=errors,warnings=warnings)

def timeline(root,model,part,config,rows,shot,*,versions=None):
    if __package__:
        from .model_storage import paths, unavailable, state_of, snapshot_path
    else:
        from model_storage import paths, unavailable, state_of, snapshot_path
    home,store=paths(root,model,part)
    for sheet in config.get('sheets',[]):
        row=dict(label=sheet['label'],rank=sheet['rank'],folder='',pairs={})
        for kind in ('views','refs','projections'):
            row[kind]={name:shot(local(root,f['path']),f['crop']) for name,f in sheet[kind].items()
                       if current(local(root,f['path']),f['sha256'])}
        rows.append(row)
    records=list(local(home,'history').glob('v*/version.json'))
    latest=max((int(p.parent.name[1:]) for p in records if p.parent.name[1:].isdigit()),default=0)
    for path in records:
        version=path.parent.name
        if versions is not None and version not in versions:
            continue
        try:
            n=rank(version)
            record=read(local(home,path.relative_to(home)))
            if (record['model'],record['part'],record['version'])!=(model,part,version):
                raise ValueError('版本目录与记录不匹配')
            inputs=record['inputs']
        except (OSError,ValueError,TypeError,KeyError) as error:
            if not any(row.get('status')=='pending' and row['label'].startswith(version.upper()+' ') for row in rows):
                rows.append(dict(label=version.upper()+' · 待完成',rank=-10000,folder='',pairs={},views={},refs={},issue=str(error)))
            continue
        if record.get('historical'):
            display=inputs['display']
            row=dict(label=display['label'],rank=n,folder='',changes=display['changes'],issues=display['issues'])
            for group in ('views','refs','pairs','projections'):
                row[group]={}
                for name,entry in display[group].items():
                    asset=local(root,entry['path'])
                    if current(asset,entry['sha256']):
                        row[group][name]=shot(asset,entry['crop'])
                    else:
                        row['issues'].append(name+' 留图缺失或损坏')
            rows.append(row)
        else:
            row=next((v for v in rows if v.get('version')==version),None)
            if row is None:
                continue
        snap=snapshot_path(home,store,version)
        reason=unavailable(snap,inputs)
        state='未采用' if inputs.get('discarded') else state_of(config,version,latest)
        if (state=='当前' and not (store/version/'model.blend').exists()
                and not inputs.get('blocked') and not inputs.get('external')
                and current(local(home,'model.blend'),inputs.get('blend_sha256'))):
            reason=''
        row.update(revision=version,state=state,blocked=reason,draft=(store/'draft.blend').exists(),
                   can_video=bool(config.get('capture') and config.get('preview') and not reason))
        row['label']+=' · '+('仅供查看' if reason and state=='候选' else state)
        if reason and not row['views']:
            row.setdefault('issues',[]).append(reason)
        if inputs.get('video') or (store/version/'turntable.mp4').exists():
            clip=shot(local(root,inputs['video']) if inputs.get('video') else local(store,version+'/turntable.mp4'))
            if clip: row['video']=clip[0]
        try:
            attach_preview(root,snap,row,shot)
        except (OSError, ValueError, KeyError, TypeError) as error:
            row.setdefault('issues',[]).append('3D 预览不可用 · '+str(error))
        if inputs.get('mesh'):
            mesh=inputs['mesh']
            asset=local(root,mesh['path'])
            if current(asset,mesh['sha256']):
                row['meshes']={'center':dict(key=shot(asset)[0],frame=mesh['frame'])}
        if state=='当前':
            for side,asset in config.get('exports',{}).items():
                file=local(home,asset['file'])
                if current(file,asset['sha256']):
                    row.setdefault('meshes',{}).setdefault(side,dict(key=shot(file)[0],frame=asset['frame'],mirrored=asset['mirrored']))
        profile=inputs.get('preview') or config.get('preview')
        row['can_preview']=bool(profile and not reason and set(profile['objects'])!=set(row.get('meshes',{})))
