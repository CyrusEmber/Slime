"""Immutable publication of a saved Blender working copy."""
from datetime import datetime, timezone
from pathlib import Path
import shutil
import subprocess
from dataclasses import asdict
from types import SimpleNamespace

from PIL import Image

if __package__:
    from .model_context import references
    from .model_views import STANDARD, camera_settings, review_views, validate_poses
    from .model_storage import blender_executable, paths, transaction, install, next_version, snapshot_path
    from .model_catalog import current, read, write, validate_glb
    from .model_records import Camera, Media, Model, Revision, digest, identifier, local, rank
else:
    from model_context import references
    from model_views import STANDARD, camera_settings, review_views, validate_poses
    from model_storage import blender_executable, paths, transaction, install, next_version, snapshot_path
    from model_catalog import current, read, write, validate_glb
    from model_records import Camera, Media, Model, Revision, digest, identifier, local, rank


def capture_plan(root, home, model, part, config, parent):
    inherited = []
    for version in dict.fromkeys((config.get('current'), parent)):
        if not version:
            continue
        rank(version)
        path = local(home, 'history/'+version+'/version.json')
        if not path.exists():
            continue
        record = read(path)
        inherited.extend(c['view'] for c in record.get('cameras', []) if c['pose'] == 'rest')
    target = SimpleNamespace(model=model, part=part, design=config.get('design'),
                             inputs=config.get('inputs', {}))
    capture = config['capture'].copy()
    views = review_views(capture, inherited, references(root, target))
    extra = [name for name in views if name not in STANDARD]
    if extra:
        capture['extra_views'] = extra
    return capture, views


def recorded_draft(home, model, part, sha):
    records = local(home, 'history').glob('v*/version.json')
    for path in sorted(records, key=lambda p: rank(p.parent.name), reverse=True):
        version = path.parent.name
        data = read(local(home, path.relative_to(home)))
        if (data['model'], data['part'], data['version']) != (model, part, version):
            raise ValueError(f'版本与目录不匹配: {path}')
        if data['inputs'].get('blend_sha256') == sha:
            return data


def publish(root, model, part, version, blend, changes, evidence, blender, *, automatic=False):
    record = Model.load(root, model)
    config = record.parts[identifier(part)]
    home, store = paths(root,model,part)
    path = local(root,blend)
    if path != local(store,'draft.blend'):
        raise ValueError('请从 production/.local/<模型>/<部件>/draft.blend 送审')
    source = config.get('source','original')
    with transaction(root,home) as scratch:
        # A clean checkout can render the published project without creating a draft.
        portable = automatic and not path.exists()
        if portable:
            path = local(home, 'latest/model.blend')
            if not path.exists():
                path = local(home, 'model.blend')
                if not current(path, config.get('blend_sha256')):
                    raise ValueError('没有本地草稿或可验证的正式工程')
                portable = False
        sha = digest(path)
        parent=read(store/'draft.json')['parent'] if (store/'draft.json').exists() else config.get('current')
        existing = None
        if automatic:
            existing = recorded_draft(home, model, part, sha)
            marker = local(home, 'latest/revision.json')
            latest_id = read(marker)['version'] if marker.is_file() else None
            if portable and (not existing or existing['version'] != latest_id):
                raise ValueError('最新工程与版本记录不符')
            if existing:
                # Never revive a historical or discarded copy when rendering again.
                parent = existing['version']
                unchanged = dict(id=f'{model}/{part}/{parent}', unchanged=True)
                if (existing['inputs'].get('discarded') or parent != latest_id or parent in config.get('discarded', [])
                        or not existing['inputs'].get('capture') or not config.get('capture')):
                    return unchanged
            changes = ('重渲染' if existing else '手动生成评审') + (f'（基于 {parent.upper()}）' if parent else '')
            evidence = ([f'{model}/{part}/{parent}'] if parent else []) + ['sha256:'+sha]
        if not config.get('preview') or not config.get('capture'):
            raise ValueError('缺少部件预览或拍摄配置，请检查 part.json')
        profile = config['preview']
        side = config['capture']['side']
        if side not in profile['objects'] or not changes.strip() or not all(e.strip() for e in evidence) or not evidence:
            raise ValueError('Check side, change description and evidence')
        latest = next_version(home,store)
        capture, views = capture_plan(root, home, model, part, config, parent)
        settings=dict(blend_sha256=sha,capture=capture,preview=profile)
        if (existing and all(existing['inputs'].get(k)==v for k,v in settings.items())
                and all(current(local(home,'history/'+parent+'/'+m['path']),m['sha256'])
                        for m in existing.get('media',[]))):
            return unchanged
        previous='v'+str(rank(latest)-1) if rank(latest)>1 else None
        retry=previous if version=='auto' else version
        if not automatic and retry and retry!=latest and retry not in config.get('discarded',[]):
            rank(retry)
            existing=local(home,'history/'+retry)
            if (existing/'version.json').is_file():
                old=Revision.read(root,existing,skip_historical=True)
                if (old and old.changes==changes and old.evidence==evidence
                        and all(old.inputs.get(k)==v for k,v in settings.items())
                        and current(snapshot_path(home,store,retry)/'model.blend',sha)):
                    return dict(id=old.id,unchanged=True)
                if version!='auto':
                    raise FileExistsError(existing)
        if version not in ('auto',latest):
            raise ValueError('下一可用编号为 '+latest)
        version=latest
        dest=local(home,'history/'+version)
        fingerprint=dict(settings,blend=(store/version/'model.blend').relative_to(root).as_posix())
        out = scratch/'publish'
        out.mkdir()
        job = dict(source=path.relative_to(root).as_posix(),require_packed=True,sha256=fingerprint['blend_sha256'],profile=profile,
                   capture=capture,out=str(out))
        write(scratch/'job.json',[job])
        worker = Path(__file__).with_name('model_preview_blender.py')
        run = subprocess.run([blender_executable(blender),'-b','--factory-startup','--disable-autoexec','--python-exit-code',
                              '1','-P',str(worker),'--',str(scratch/'job.json')],cwd=root,
                             creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0),
                             stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
        if run.returncode:
            raise RuntimeError(run.stdout[-1600:].decode('utf-8','replace'))
        cameras, media, files = [], [], {}
        poses = read(out/'poses.json')
        validate_poses(views, poses)
        width, height = capture.get('size', [640, 640])
        for view in views:
            transform = poses[view]
            image = out/(view+'.png')
            with Image.open(image) as frame:
                if frame.size!=(width,height) or all(a==b for a,b in frame.getextrema()):
                    raise ValueError('Empty render '+view)
                frame.load()
            lighting = capture.get('lighting', 'workbench')
            cameras.append(Camera(view.lower(),view,'rest',transform,capture['scale_mm'],
                                  [0,0,width,height],lighting,camera_settings(capture, view)))
            media.append(Media(view.lower(),'render',view.lower(),image.name,digest(image)))
        for key in profile['objects']:
            asset = out/(identifier(key)+'.glb')
            doc = validate_glb(asset)
            info = read(asset.with_suffix('.json'))
            if sum('mesh' in node for node in doc['nodes'])!=info['meshes']:
                raise ValueError('Unexpected mesh count')
            files[key]=dict(info,file=asset.name,sha256=digest(asset),bytes=asset.stat().st_size)
        write(out/'preview.json',dict(source=fingerprint['blend'],sha256=fingerprint['blend_sha256'],
                                     profile=profile,files=files))
        inputs=dict(config.get('inputs',{}),**fingerprint,preview_sha256=digest(out/'preview.json'),previous_current=config.get('current'))
        if automatic:
            inputs['automatic'] = True
        # Equipped and bind-pose assemblies are two poses of the same body.
        body_side = 'center' if side == 'equipped' else 'both' if len(files)==2 else side
        revision = Revision(model,part,version,body_side,parent,source,
            record.sources[source]['sha256'],config.get('baseline','unmeasured'),config.get('design','unregistered'),
            config.get('dependencies',{}),cameras,media,evidence,inputs,changes,
            dict(media='passed',fit='untested'),[],datetime.now(timezone.utc).isoformat())
        ready=scratch/'history'
        snap=scratch/'snapshot'
        ready.mkdir()
        snap.mkdir()
        for item in media:
            shutil.copyfile(out/item.path,ready/item.path)
        for name in [f['file'] for f in files.values()]+['preview.json']:
            shutil.copyfile(out/name,snap/name)
        shutil.copyfile(path,snap/'model.blend')
        if not current(snap/'model.blend',sha) or not current(path,sha):
            raise ValueError('Input changed during publish')
        if record!=Model.load(root,model):
            raise ValueError('Manifest changed during publish')
        write(ready/'version.json',asdict(revision))
        install(scratch,home,store,version,lambda: Revision.read(root,dest),root=root)
        return dict(id=revision.id,meshes=sum(v['meshes'] for v in files.values()))
