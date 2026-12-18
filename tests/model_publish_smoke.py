"""Exercise two real releases in a disposable project using background Blender."""
import shutil
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT))
from tools.model_board import scan
from tools.model_catalog import PRODUCTION, audit, write, manifest_data, digest
from tools.model_publish import publish


def check(blender):
    with tempfile.TemporaryDirectory(dir=ROOT/'temp') as scratch:
        root = Path(scratch)
        (root/'temp').mkdir()
        folder = root/PRODUCTION/'test_actor'
        folder.mkdir(parents=True)
        (folder.parent/'.gdignore').touch()
        hero = ROOT/PRODUCTION/'hero1'
        config = manifest_data(hero/'model.json')['parts']['hands']
        config.update(current=None,adopted=[],exports={})
        hands = ROOT/'production/.local/hero1/hands'
        original = hands/'v4/model.blend'
        shutil.copyfile(original,folder/'original.blend')
        source = dict(path=(folder/'original.blend').relative_to(root).as_posix(), sha256=digest(original))
        write(folder/'model.json',dict(id='test_actor',title='Test',sources=dict(original=source),
                                      parts=dict(test_glove={})))
        write(folder/'parts/test_glove/part.json',config)
        for i in (1,2):
            path = root/'production/.local/test_actor/test_glove/draft.blend'
            path.parent.mkdir(parents=True,exist_ok=True)
            shutil.copyfile(hands/f'v{i+3}/model.blend',path)
            args = (root,'test_actor','test_glove',f'v{i}',path.relative_to(root).as_posix(),'test',['fixture'],blender)
            print(publish(*args))
            assert publish(*args)['unchanged']
            assert publish(*args[:3],'auto',*args[4:])['unchanged']
        data,_ = scan(root)
        versions = data['models'][0]['parts'][0]['versions']
        assert [v['version'] for v in versions]==['v2','v1']
        assert all(len(v['views'])==4 and not v.get('video') and len(v['meshes'])==2 for v in versions)
        assert not audit(root)['errors']
        path.write_bytes(b'changed')
        try:
            publish(*args)
        except FileExistsError:
            pass
        else:
            raise AssertionError('Overwrote a published version')
        assert not audit(root)['errors']
        print('Publication and retry checks passed')


if __name__=='__main__':
    check(sys.argv[1])
