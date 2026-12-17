import json
import tempfile
import threading
import unittest
from pathlib import Path
from urllib.error import HTTPError
from urllib.request import Request, urlopen

from tools import model_board as board


class ModelBoardTest(unittest.TestCase):
    def setUp(self):
        self.root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.folder = self.root / 'output/knight_helmet_v2'
        self.folder.mkdir(parents=True)
        (self.folder / 'Front.png').write_bytes(b'render')
        (self.folder / 'shape.blend').write_bytes(b'original')

    def test_scan_versions_and_references(self):
        ref = self.root / 'ref/knight/helmet'
        ref.mkdir(parents=True)
        (ref / 'Front.png').write_bytes(b'art')
        second = self.folder.with_name('knight_helmet_v10')
        second.mkdir()
        for file in ['Draft-Front.png', 'After-Front.png', 'Before-Front.png', 'Ref-Front.png']:
            (second / file).touch()
        self.folder.with_name('knight_whole_v1').mkdir()
        self.folder.with_name('other_helmet_v1').mkdir()
        data, files = board.scan(self.root)
        self.assertEqual([m['id'] for m in data['models']], ['knight', 'other'])
        whole, helmet = data['models'][0]['parts']
        self.assertEqual(whole['id'], 'whole')
        self.assertEqual(whole['versions'][0]['views'], {})
        new, old = helmet['versions']
        self.assertEqual([new['label'], old['label']], ['V10', 'V2'])
        self.assertEqual(files[new['views']['Front'][0]], second / 'After-Front.png')
        self.assertEqual(files[new['refs']['Front'][0]], second / 'Ref-Front.png')
        self.assertEqual(files[old['refs']['Front'][0]], ref / 'Front.png')

    def test_shoulder_history_and_whole(self):
        for name in ['hero1_shoulders_v4', 'hero1_shoulders_v5', 'hero1_cloth_v2']:
            self.folder.with_name(name).mkdir()
        (self.folder.with_name('hero1_shoulders_v5') / 'V4-Front.png').touch()
        (self.folder.with_name('hero1_cloth_v2') / 'take_416.png').touch()
        data, files = board.scan(self.root)
        whole, shoulders, cloth = data['models'][0]['parts']
        self.assertEqual(whole['versions'][0]['views']['Front'][1], [960, 0, 480, 800])
        self.assertEqual(whole['versions'][0]['folder'], '')
        self.assertEqual(cloth['versions'][0]['folder'], 'hero1_cloth_v2')
        v5, v4 = shoulders['versions']
        self.assertEqual(v5['views'], {})
        self.assertEqual(files[v4['views']['Front'][0]].name, 'V4-Front.png')
        board.move(self.root, 'hero1_shoulders_v4', False)
        data, _ = board.scan(self.root)
        self.assertEqual(len(data['models'][0]['parts'][1]['versions']), 1)

    def test_video_ranges(self):
        folder = self.folder.with_name('hero1_cloth_v2')
        folder.mkdir()
        (folder / 'motion.mp4').write_bytes(b'0123456789')
        http = self.enterContext(board.server(self.root))
        threading.Thread(target=http.serve_forever, daemon=True).start()
        self.addCleanup(http.shutdown)
        base = f'http://127.0.0.1:{http.server_port}'
        with urlopen(base + '/api', timeout=5) as response:
            clip = json.load(response)['models'][0]['parts'][0]['versions'][0]['video']
        for spec, expected in [('2-5', b'2345'), ('8-', b'89'), ('-3', b'789')]:
            with urlopen(Request(base+'/video/'+clip, headers={'Range': 'bytes='+spec}), timeout=5) as response:
                self.assertEqual(response.status, 206)
                self.assertEqual(response.headers['Accept-Ranges'], 'bytes')
                self.assertEqual(response.read(), expected)
        for endpoint, status in [('/video/'+clip, 416), ('/image/'+clip, 404), ('/video/unregistered', 404)]:
            with self.assertRaises(HTTPError) as error:
                urlopen(Request(base+endpoint, headers={'Range': 'bytes=10-'}), timeout=5)
            self.assertEqual(error.exception.code, status)
            error.exception.close()

    def test_archive_restore(self):
        http = self.enterContext(board.server(self.root))
        threading.Thread(target=http.serve_forever, daemon=True).start()
        self.addCleanup(http.shutdown)
        base = f'http://127.0.0.1:{http.server_port}'

        def post(action, name, origin=base):
            req = Request(base + action, json.dumps(name).encode(), {'Origin': origin, 'Content-Type': 'application/json'})
            try:
                with urlopen(req, timeout=5) as response:
                    return json.load(response)
            except HTTPError as err:
                err.close()
                raise

        with urlopen(base + '/api', timeout=5) as response:
            v = json.load(response)['models'][0]['parts'][0]['versions'][0]
        with urlopen(base + '/image/' + v['views']['Front'][0], timeout=5) as response:
            self.assertEqual(response.read(), b'render')
        with self.assertRaises(HTTPError) as failed:
            post('/archive', self.folder.name, 'http://example.org')
        self.assertEqual(failed.exception.code, 403)
        with self.assertRaises(HTTPError):
            post('/archive', '../output/' + self.folder.name)
        self.assertTrue(post('/archive', self.folder.name))
        self.assertFalse(self.folder.exists())
        self.assertEqual(board.scan(self.root)[0]['archive'][0]['name'], self.folder.name)
        self.folder.mkdir()
        with self.assertRaises(HTTPError) as failed:
            post('/restore', self.folder.name)
        self.assertEqual(failed.exception.code, 409)
        self.folder.rmdir()
        self.assertTrue(post('/restore', self.folder.name))
        self.assertEqual((self.folder / 'shape.blend').read_bytes(), b'original')
        self.assertEqual(board.scan(self.root)[0]['archive'], [])
