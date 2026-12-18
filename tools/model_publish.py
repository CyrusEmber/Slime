"""Explicit, immutable publication of a saved Blender working copy."""
from datetime import datetime, timezone
from pathlib import Path
import shutil
import subprocess
from dataclasses import asdict
from types import SimpleNamespace

from PIL import Image

if __package__:
    from .model_context import references
    from .model_views import STANDARD, review_views, validate_poses
    from .model_storage import paths, transaction, install, next_version
    from .model_catalog import current, read, write, validate_glb
    from .model_records import Camera, Media, Model, Revision, digest, identifier, local, rank
else:
    from model_context import references
    from model_views import STANDARD, review_views, validate_poses
    from model_storage import paths, transaction, install, next_version
    from model_catalog import current, read, write, validate_glb
    from model_records import Camera, Media, Model, Revision, digest, identifier, local, rank


def capture_plan(root, home, model, part, config, parent):
    inherited = []
    for version in dict.fromkeys((config.get('current'), parent)):
        if not version:
            continue
        rank(version)
        record = read(local(home, 'history/'+version+'/version.json'))
        inherited.extend(c['view'] for c in record.get('cameras', []) if c['pose'] == 'rest')
    target = SimpleNamespace(model=model, part=part, design=config.get('design'),
                             inputs=config.get('inputs', {}))
    capture = config['capture'].copy()
    views = review_views(capture, inherited, references(root, target))
    extra = [name for name in views if name not in STANDARD]
    if extra:
        capture['extra_views'] = extra
    return capture, views


def publish(root, model, part, version, blend, changes, evidence, blender):
    record = Model.load(root, model)
    config = record.parts[identifier(part)]
    profile = config['preview']
    side = config['capture']['side']
    if side not in profile['objects'] or not changes.strip() or not all(e.strip() for e in evidence) or not evidence:
        raise ValueError('Check side, change description and evidence')
    home, store = paths(root,model,part)
    path = local(root,blend)
    if path != local(store,'draft.blend'):
        raise ValueError('请从 production/.local/<模型>/<部件>/draft.blend 送审')
    source = config.get('source','original')
    with transaction(root,home) as scratch:
        sha = digest(path)
        latest = next_version(home,store)
        parent=read(store/'draft.json')['parent'] if (store/'draft.json').exists() else config.get('current')
        capture, views = capture_plan(root, home, model, part, config, parent)
        settings=dict(blend_sha256=sha,capture=capture,preview=profile)
        previous='v'+str(rank(latest)-1) if rank(latest)>1 else None
        retry=previous if version=='auto' else version
        if retry and retry!=latest and retry not in config.get('discarded',[]):
            rank(retry)
            existing=local(home,'history/'+retry)
            if (existing/'version.json').is_file():
                old=Revision.read(root,existing,skip_historical=True)
                if (old and old.changes==changes and old.evidence==evidence
                        and all(old.inputs.get(k)==v for k,v in settings.items())
                        and current(store/retry/'model.blend',sha)):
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
        run = subprocess.run([blender,'-b','--factory-startup','--disable-autoexec','--python-exit-code',
                              '1','-P',str(worker),'--',str(scratch/'job.json')],cwd=root,
                             stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
        if run.returncode:
            raise RuntimeError(run.stdout[-1600:].decode('utf-8','replace'))
        cameras, media, files = [], [], {}
        poses = read(out/'poses.json')
        validate_poses(views, poses)
        for view in views:
            transform = poses[view]
            image = out/(view+'.png')
            with Image.open(image) as frame:
                if frame.size!=(640,640) or all(a==b for a,b in frame.getextrema()):
                    raise ValueError('Empty render '+view)
                frame.load()
            lighting = capture.get('lighting', 'workbench')
            camera_settings = dict(center_mm=capture['center_mm'], size=[640,640])
            if lighting == 'hero1_studio':
                camera_settings.update(samples=capture['samples'], exposure=capture['exposure'])
                if 'inner_fill_w' in capture:
                    camera_settings['inner_fill_w'] = capture['inner_fill_w']
            cameras.append(Camera(view.lower(),view,'rest',transform,capture['scale_mm'],
                                  [0,0,640,640],lighting,camera_settings))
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
        revision = Revision(model,part,version,'both' if len(files)==2 else side,parent,source,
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
        install(scratch,home,store,version)
        try:
            Revision.read(root,dest)
        except Exception:
            dest.rename(ready)
            (store/version).rename(snap)
            raise
        return dict(id=revision.id,meshes=sum(v['meshes'] for v in files.values()))
