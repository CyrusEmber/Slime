"""Version operations shared by the board, publisher and command line."""
import os
import shutil
import tempfile
from contextlib import contextmanager
from datetime import datetime, timezone
from pathlib import Path

if __package__:
    from .model_records import LOCAL, unit, local, rank, digest, Model, Revision
    from .model_catalog import read, write, current, previews, validate_glb
else:
    from model_records import LOCAL, unit, local, rank, digest, Model, Revision
    from model_catalog import read, write, current, previews, validate_glb


def paths(root, model, part):
    home = local(root, unit(model, part))
    return home, local(root, LOCAL/model/part)


def blender_executable(blender='blender'):
    if blender != 'blender' or shutil.which(blender):
        return blender
    steam = Path(os.environ.get('ProgramFiles(x86)', 'C:/Program Files (x86)'))/'Steam'
    for library in (steam, Path('D:/SteamLibrary'), Path('E:/SteamLibrary')):
        installed = library/'steamapps/common/Blender/blender.exe'
        if installed.is_file():
            return str(installed)
    return blender


def state_of(config, version, latest):
    if version == config.get('current'):
        return '当前'
    if version in config.get('discarded',[]):
        return '未采用'
    if rank(version)<latest or version in config.get('adopted',[]):
        return '历史'
    return '候选'


def next_version(home, store):
    used = [rank(p.name) for folder in (home/'history',store) for p in folder.glob('v*')
            if p.is_dir() and p.name[1:].isdigit()]
    if (home/'part.json').is_file():
        selected = read(home/'part.json').get('current')
        if selected:
            used.append(rank(selected))
    return 'v'+str(max(used,default=0)+1)


@contextmanager
def transaction(root, home):
    lock = local(home,'.publish.lock')
    with lock.open('x'):
        pass
    try:
        with tempfile.TemporaryDirectory(dir=root/'temp') as name:
            yield Path(name)
    finally:
        lock.unlink()


def copy_models(source, dest):
    dest.mkdir()
    for file in source.iterdir():
        if file.name in ('model.blend','preview.json') or file.suffix == '.glb':
            shutil.copyfile(local(source,file.name),dest/file.name)


def save_latest(scratch, home, store, version, root=None):
    """Keep one portable snapshot. Archive it locally when it is superseded."""
    rank(version)
    inputs = read(local(home,'history/'+version+'/version.json'))['inputs']
    staged = scratch/'snapshot'
    if digest(staged/'model.blend') != inputs['blend_sha256']:
        raise ValueError('最新工程摘要不符')
    if inputs.get('preview_sha256') and digest(staged/'preview.json') != inputs['preview_sha256']:
        raise ValueError('最新预览索引摘要不符')
    if (staged/'preview.json').exists():
        for item in read(staged/'preview.json')['files'].values():
            if digest(local(staged,item['file'])) != item['sha256']:
                raise ValueError('最新导出摘要不符')
    write(staged/'revision.json',dict(version=version))
    target = local(home,'latest')
    prior = None
    if target.exists():
        old = read(local(target,'revision.json'))['version']
        rank(old)
        archive = local(store,old)
        previous = read(local(home,'history/'+old+'/version.json'))['inputs']
        if (target/'model.blend').exists() and not current(local(target,'model.blend'), previous['blend_sha256']):
            raise ValueError('原最新工程已改变，无法归档')
        prior = scratch/'previous-latest' if archive.exists() else archive
        target.rename(prior)
    try:
        staged.rename(target)
    except Exception:
        if prior is not None:
            prior.rename(target)
        raise


def snapshot_path(home, store, version):
    rank(version)
    snap = local(store,version)
    marker = local(home,'latest/revision.json')
    if not snap.exists() and marker.is_file() and read(marker)['version'] == version:
        return marker.parent
    return snap


def install(scratch, home, store, version, validate=None, *, root=None):
    rank(version)
    folder = local(home,'history/'+version)
    snap = local(store,version)
    if folder.exists() or snap.exists():
        raise FileExistsError(version)
    folder.parent.mkdir(parents=True,exist_ok=True)
    store.mkdir(parents=True,exist_ok=True)
    (scratch/'history').rename(folder)
    try:
        if validate:
            validate()
        save_latest(scratch,home,store,version,root)
    except Exception:
        folder.rename(scratch/'history')
        raise


def unavailable(snap, inputs):
    path = local(snap,'model.blend')
    if inputs.get('blocked') or inputs.get('external'):
        return inputs.get('blocked') or '外部依赖尚未固定'
    if not inputs.get('blend_sha256') or not current(path,inputs['blend_sha256']):
        return '本地工程缺失或摘要不符'
    return ''


def preserve_current(home, store, config, version, inputs, scratch):
    # A fresh checkout has a current project, but no ignored snapshot.
    if config.get('current') != version:
        return
    target = local(store, version+'/model.blend')
    source = local(home,'model.blend')
    if target.exists() or not current(source,inputs.get('blend_sha256')):
        return
    target.parent.mkdir(parents=True,exist_ok=True)
    copy = scratch/'preserved.blend'
    shutil.copyfile(source,copy)
    if digest(copy)!=inputs['blend_sha256']:
        raise ValueError('当前工程在复制时发生变化')
    copy.rename(target)


def check_evidence(root, folder, data):
    if not data.get('historical'):
        Revision.read(root,folder)
        return
    views = data['inputs']['display']['views']
    for item in views.values():
        if digest(local(root,item['path']))!=item['sha256']:
            raise ValueError('留图摘要不符')


def promote(root, scratch, home, store, config, version, data):
    old = config.get('current')
    target = local(home,'model.blend')
    if old:
        rank(old)
        prior = (dict(blend_sha256=config['blend_sha256']) if config.get('blend_sha256')
                 else read(local(home,'history/'+old+'/version.json'))['inputs'])
        if digest(target)!=prior['blend_sha256']:
            raise ValueError('当前工程已有修改，请先保存为草稿')
        preserve_current(home,store,config,old,prior,scratch)
        reason = unavailable(local(store,old),prior)
        if reason:
            raise ValueError(reason)
    elif target.exists():
        raise ValueError('存在未登记工程，无法覆盖')
    snap = snapshot_path(home,store,version)
    staged = scratch/'current'
    staged.mkdir()
    shutil.copyfile(snap/'model.blend',staged/'model.blend')
    if digest(staged/'model.blend')!=data['inputs']['blend_sha256']:
        raise ValueError('候选工程已变更')
    assets = {}
    profile = data['inputs'].get('preview') or Model.load(root,data['model']).parts[data['part']].get('preview')
    if (snap/'preview.json').is_file():
        preview = read(local(snap,'preview.json'))
        if (preview['sha256']!=data['inputs']['blend_sha256'] or not preview['files']
                or profile and (profile!=preview['profile'] or set(preview['files'])!=set(profile['objects']))):
            raise ValueError('预览已过期')
        for side,row in preview['files'].items():
            mesh = local(snap,row['file'])
            validate_glb(mesh)
            name = 'model.glb' if len(preview['files'])==1 else 'model-'+side+'.glb'
            dest = local(staged,name)
            shutil.copyfile(mesh,dest)
            if digest(dest)!=row['sha256']:
                raise ValueError('预览摘要不符')
            assets[side]=dict(file=name,sha256=row['sha256'],frame=preview['profile']['frame'],
                              mirrored=side in preview['profile'].get('mirrored',[]))
    elif data['inputs'].get('mesh'):
        mesh=data['inputs']['mesh']
        source=local(root,mesh['path'])
        validate_glb(source)
        shutil.copyfile(source,staged/'model.glb')
        if digest(staged/'model.glb')!=mesh['sha256']:
            raise ValueError('模型导出摘要不符')
        assets['center']=dict(file='model.glb',frame=mesh['frame'],sha256=mesh['sha256'],mirrored=False)
    elif profile:
        raise ValueError('请先生成 3D 预览')
    before = scratch/'before'
    before.mkdir()
    old_names = set()
    for asset in config.get('exports',{}).values():
        name = asset['file']
        if Path(name).name!=name or not name.startswith('model') or not name.endswith('.glb'):
            raise ValueError('导出文件名不合法')
        file=local(home,name)
        if file.exists() and digest(file)!=asset['sha256']:
            raise ValueError('当前导出已有修改，无法覆盖')
        old_names.add(name)
    runtime = data['model']=='hero1' and data['part'] in ('assembly','vespers')
    if runtime:
        if __package__:
            from . import hero1_runtime
        else:
            import hero1_runtime
        built = hero1_runtime.build(snap, data['part'], scratch/'runtime')
        trial = local(store, 'reduction/'+version+'.json')
        if data['part'] == 'vespers' and trial.is_file() and built['sha256'] != read(trial)['sha256']:
            raise ValueError('重建的晚祷与已评审减面版不一致，未替换当前版本')
    config.update(current=version, exports=assets, blend_sha256=data['inputs']['blend_sha256'])
    names = [p.name for p in staged.iterdir()]
    installed = []
    try:
        for name in sorted(old_names.union(names)):
            path = local(home,name)
            if path.exists():
                if name!='model.blend' and name not in old_names:
                    raise ValueError('存在未登记导出')
                path.rename(before/name)
            if name in names:
                os.replace(staged/name,path)
                installed.append(path)
        profile_path = home/'part.json'
        shutil.copyfile(profile_path, before/'part.json')
        write(profile_path,config)
        if runtime:
            hero1_runtime.install(scratch/'runtime', root, data['part'])
    except Exception:
        for path in installed:
            path.rename(staged/path.name)
        for path in before.iterdir():
            os.replace(path, home/path.name)
        raise


def change(root, model, part, version, action, blender='blender'):
    rank(version)
    home,store = paths(root,model,part)
    with transaction(root,home) as scratch:
        config = read(local(home,'part.json'))
        folder = local(home,'history/'+version)
        data = read(local(folder,'version.json'))
        if (data['model'],data['part'],data['version'])!=(model,part,version):
            raise ValueError('版本不匹配')
        inputs = data['inputs']
        portable = snapshot_path(home,store,version)
        if portable == home/'latest' and action in ('video','preview'):
            reason = unavailable(portable,inputs)
            if reason:
                raise ValueError(reason)
            store.mkdir(parents=True,exist_ok=True)
            restored = scratch/'restored'
            copy_models(portable,restored)
            restored.rename(store/version)
        if not portable.exists() and action in ('draft','recover','preview','video'):
            preserve_current(home,store,config,version,inputs,scratch)
        snap = snapshot_path(home,store,version)
        reason = unavailable(snap,inputs)
        if reason:
            raise ValueError(reason)
        check_evidence(root,folder,data)
        if action=='draft':
            draft = local(store,'draft.blend')
            if draft.exists():
                raise FileExistsError('已有草稿，不能覆盖')
            shutil.copyfile(snap/'model.blend',scratch/'draft.blend')
            if digest(scratch/'draft.blend')!=inputs['blend_sha256']:
                raise ValueError('草稿来源已改变')
            write(store/'draft.json',dict(parent=version))
            (scratch/'draft.blend').rename(draft)
            return draft.relative_to(root).as_posix()
        if action in ('video','preview'):
            blender = blender_executable(blender)
            if action=='video':
                return turntable(root,snap,inputs,Model.load(root,model).parts[part],scratch,blender)
            return previews(root,[(model,part,version,(snap/'model.blend').relative_to(root).as_posix())],blender)
        if action=='recover':
            new = next_version(home,store)
            # Share immutable evidence by path. Do not clone videos, work files or draft backups.
            snapshot=scratch/'snapshot'
            snapshot.mkdir()
            shutil.copyfile(snap/'model.blend',snapshot/'model.blend')
            (scratch/'history').mkdir()
            for item in data.get('media',[]):
                dest=local(scratch/'history',item['path'])
                dest.parent.mkdir(parents=True,exist_ok=True)
                shutil.copyfile(local(folder,item['path']),dest)
                if digest(dest)!=item['sha256']:
                    raise ValueError('留图在恢复时发生变化')
            if digest(scratch/'snapshot/model.blend')!=inputs['blend_sha256']:
                raise ValueError('恢复点改变')
            inputs.pop('migrated',None)
            inputs.update(restored_from=version,previous_current=config.get('current'))
            inputs.pop('discarded',None)
            data.update(version=new,parent=version,updated_at=datetime.now(timezone.utc).isoformat(),
                        changes='恢复自 '+version.upper())
            inputs['blend']=(store/new/'model.blend').relative_to(root).as_posix()
            inputs.pop('recaptures',None)
            inputs.pop('preview_sha256',None)
            index=local(snap,'preview.json')
            if index.is_file():
                preview=read(index)
                meshes=preview['files']
                if (preview['sha256']==inputs['blend_sha256'] and meshes
                        and all(Path(f['file']).suffix=='.glb' and current(local(snap,f['file']),f['sha256'])
                                for f in meshes.values())):
                    for asset in meshes.values():
                        dest=local(snapshot,asset['file'])
                        dest.parent.mkdir(parents=True,exist_ok=True)
                        shutil.copyfile(local(snap,asset['file']),dest)
                    preview['source']=inputs['blend']
                    write(snapshot/'preview.json',preview)
                    inputs['preview_sha256']=digest(snapshot/'preview.json')
            if data.get('historical'):
                inputs['display'].update(label=new.upper(),rank=rank(new),changes=data['changes'])
            write(scratch/'history/version.json',data)
            install(scratch,home,store,new,root=root)
            return new
        latest=max(rank(p.parent.name) for p in (home/'history').glob('v*/version.json'))
        if data['inputs'].get('discarded') or state_of(config,version,latest)!='候选':
            raise ValueError('此版本已处理，请从历史恢复为新候选')
        if action=='discard':
            inputs['discarded'] = True
            write(folder/'version.json',data)
        elif action=='adopt':
            promote(root,scratch,home,store,config,version,data)
        else:
            raise ValueError('未知操作')
        return version

def turntable(root,snap,inputs,config,scratch,blender):
    """Only called by explicit request. Keep rendered frames out of history."""
    import subprocess
    import imageio_ffmpeg
    destination=local(snap,'turntable.mp4')
    if destination.exists():
        return destination.name
    source=local(snap,'model.blend')
    profile=inputs.get('preview') or config['preview']
    capture=dict(inputs.get('capture') or config['capture'],video=True)
    job=dict(source=source.relative_to(root).as_posix(),sha256=inputs['blend_sha256'],
             profile=profile,capture=capture,out=str(scratch),require_packed=True)
    write(scratch/'job.json',[job])
    worker=Path(__file__).with_name('model_preview_blender.py')
    subprocess.run([blender,'-b','--factory-startup','--disable-autoexec','--python-exit-code',
                    '1','-P',str(worker),'--',str(scratch/'job.json')],cwd=root,check=True)
    clip=scratch/'turntable.mp4'
    subprocess.run([imageio_ffmpeg.get_ffmpeg_exe(),'-v','error','-framerate','18','-i',
                    str(scratch/'frames/%03d.png'),'-pix_fmt','yuv420p','-movflags','+faststart',str(clip)],
                   check=True)
    count,seconds=imageio_ffmpeg.count_frames_and_secs(str(clip))
    if count!=72 or abs(seconds-4)>.06 or digest(source)!=inputs['blend_sha256']:
        raise ValueError('视频或源工程校验失败')
    clip.rename(destination)
    return destination.name
