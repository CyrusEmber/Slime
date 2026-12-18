"""Exercise board actions on copies only. Run using tools/with-temp.ps1."""
import json
import shutil
import sys
import threading
import urllib.request
import urllib.error
from pathlib import Path
from unittest.mock import patch

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT))
from tools.model_board import server
from tools.model_catalog import audit,read,write
from tools.model_records import PRODUCTION,LOCAL,digest


def check(root):
    assert root.resolve().is_relative_to(ROOT/'temp')
    (root/'temp').mkdir()
    home=PRODUCTION/'hero1/parts/hands'
    store=LOCAL/'hero1/hands'
    shutil.copytree(ROOT/home,root/home)
    shutil.copytree(ROOT/store,root/store)
    (root/PRODUCTION/'.gdignore').touch()
    write(root/PRODUCTION/'hero1/model.json',dict(id='hero1',title='Hero1',sources={},parts={'hands':{}}))
    with server(root) as http:
        url=f'http://127.0.0.1:{http.server_port}'
        threading.Thread(target=http.serve_forever,daemon=True).start()
        def action(op,v):
            data=json.dumps(dict(model='hero1',part='hands',version=v,action=op)).encode()
            req=urllib.request.Request(url+'/version',data,{'Content-Type':'application/json','Origin':url})
            return json.load(urllib.request.urlopen(req))
        def versions():
            return json.load(urllib.request.urlopen(url+'/api'))['models'][0]['parts'][0]['versions']
        assert len(versions())==5
        assert versions()[0]['state']=='当前'
        action('draft','v5')
        draft=root/store/'draft.blend'
        draft.write_bytes(b'unsaved work')
        assert action('recover','v2')=='v6'
        action('discard','v6')
        assert action('recover','v1')=='v7'
        assert versions()[0]['revision']=='v7'
        assert not (root/store/'v7/extra').exists()
        assert not list((root/home/'history/v7').glob('*.png'))
        export=root/home/'model-left.glb'
        saved=export.read_bytes()
        export.write_bytes(b'owner changes')
        assert str(export) in audit(root)['errors']
        try:
            action('adopt','v7')
        except urllib.error.HTTPError as error:
            assert error.code==409 and export.read_bytes()==b'owner changes'
        else:
            raise AssertionError('Overwrote a modified export')
        export.write_bytes(saved)
        assert not audit(root)['errors']
        with patch('tools.model_storage.write',side_effect=OSError('injected failure')):
            try:
                action('adopt','v7')
            except urllib.error.HTTPError as error:
                assert error.code==409
            else:
                raise AssertionError('Adoption unexpectedly succeeded')
        assert read(root/home/'part.json')['current']=='v5'
        assert digest(root/home/'model.blend')==digest(root/store/'v5/model.blend')
        action('adopt','v7')
        assert read(root/home/'part.json')['current']=='v7'
        assert digest(root/home/'model.blend')==digest(root/store/'v1/model.blend')
        assert not (root/home/'model.blend').samefile(root/store/'v7/model.blend')
        assert draft.read_bytes()==b'unsaved work'
        assert all((root/store/f'v{i}/model.blend').exists() for i in range(1,8))
        (root/store).rename(root/'offline')
        rows=versions()
        assert not rows[0]['blocked'] and all(row['blocked'] for row in rows[1:])
        assert not (root/store).exists()
        action('draft','v7')
        assert digest(root/store/'draft.blend')==digest(root/home/'model.blend')
        assert digest(root/store/'v7/model.blend')==digest(root/home/'model.blend')
        assert rows[0]['views'] and len(rows[0]['meshes'])==2
        http.shutdown()
    print('Board restore, discard, failed adoption, draft and portable views passed')


if __name__=='__main__':
    check(Path(sys.argv[1]))
