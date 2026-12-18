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

    def test_unregistered_output_is_ignored(self):
        stale=self.root/'output/hero1_helmet_v99'
        stale.mkdir(parents=True)
        (stale/'Front.png').write_bytes(b'old')
        self.assertFalse(board.scan(self.root)[0]['models'])

    def test_review_media(self):
        base = self.root / 'screenshots'
        subject = base / 'review/跳跃'
        for version in ('v2', 'v10', 'draft'):
            path = subject / version
            path.mkdir(parents=True)
            (path / 'motion.mp4').write_bytes(b'movie')
        for name in ('base', 'trial', 'broken'):
            folder = base / 'islet' / name
            folder.mkdir(parents=True)
            (folder / 'hero.png').touch()
        (folder / 'meta.json').write_text('{')
        meta = base / 'islet/trial/meta.json'
        meta.write_text(json.dumps(dict(label='trial', baseline='base', shots=['hero', '../escape'])))
        data, images = board.scan(self.root)
        rounds, custom = [m for m in data['models'] if m.get('gallery')]
        a, b = rounds['parts'][0]['versions']
        self.assertEqual(set(a['views']), {'hero'})
        self.assertEqual(images[b['views']['hero'][0]], base / 'islet/base/hero.png')
        versions = custom['parts'][0]['versions']
        self.assertEqual([v['label'] for v in versions], ['v10', 'v2'])
        self.assertTrue(all(not v['views'] and v['video'] for v in versions))
        self.assertEqual(images[versions[0]['video']], subject / 'v10/motion.mp4')
        meta.write_text(json.dumps(dict(label='trial', baseline='../base', shots=['hero'])))
        self.assertEqual([m['name'] for m in board.scan(self.root)[0]['models'] if m.get('gallery')], ['自定义对比'])

    def test_video_ranges(self):
        folder = self.root / 'screenshots/review/demo/v1'
        folder.mkdir(parents=True)
        second=folder.with_name('v2')
        second.mkdir()
        (second/'motion.mp4').write_bytes(b'0123456789')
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


        for action in ('archive','restore'):
            request=Request(base+'/'+action,data=b'{}',headers={'Content-Type':'application/json','Origin':base})
            with self.assertRaises(HTTPError) as error:
                urlopen(request,timeout=5)
            self.assertEqual(error.exception.code,403)
            error.exception.close()
