"""Rehearse a board checkout without output, review rounds or local ignored models."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT))
from tools.model_board import scan
from tools.model_catalog import PRODUCTION, audit


def rehearse():
    # Include eligible but uncommitted files. Never write through a link.
    files=subprocess.check_output(['git','-c',f'safe.directory={ROOT.as_posix()}','ls-files','-co',
                                   '--exclude-standard','-z','--','production','ref/models','assets/models'],cwd=ROOT)
    with tempfile.TemporaryDirectory(dir=ROOT/'temp') as name:
        root=Path(name)
        for text in files.decode('utf-8').split('\0'):
            if not text:
                continue
            path=Path(text)
            assert '.local' not in path.parts and 'originals' not in path.parts
            if not (ROOT/path).is_file() or (ROOT/path).is_symlink():
                continue
            target=root/path
            target.parent.mkdir(parents=True,exist_ok=True)
            os.link(ROOT/path,target)
        report=audit(root)
        if report['errors']:
            raise AssertionError(report['errors'])
        result,paths=scan(root)
        parts={(model['id'],part['id']):part['versions'] for model in result['models'] for part in model['parts']}
        hands=parts['hero1','hands']
        assert [v['revision'] for v in hands[:5]]==['v5','v4','v3','v2','v1']
        assert len(hands[0]['meshes'])==2 and hands[0]['state']=='当前' and not hands[0]['blocked']
        assert hands[1]['blocked'] and not hands[1].get('meshes')
        assert all(len(v['views'])==8 and not v.get('video') for v in hands[:2])
        assert parts['hero1','assembly'][0]['meshes'] and parts['hero1','cloth'][0]['meshes']
        assert parts['hero1','shoulder_r'][0]['version']=='v24'
        assert all(v['views'] or v.get('video') or v.get('meshes') or v.get('issues') or v.get('blocked') or v.get('issue')=='源文件已登记 · 待配置预览'
                   for versions in parts.values() for v in versions)
        print('Eligible-file checkout',report['counts'],len(parts),'parts')
        print('Local-only dependencies:',len(report['warnings']))


if __name__=='__main__':
    rehearse()
