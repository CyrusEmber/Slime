import json
import struct
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

from PIL import Image

from tools.model_board import scan
from tools.model_catalog import read, write
from tools.model_records import PRODUCTION, digest
from tools.model_storage import change, paths
from tools.model_sync import DraftWatcher, QUIET_SECONDS, sync
from tools.model_views import review_views


class DraftSyncTest(unittest.TestCase):
    def setUp(self):
        self.root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        (self.root/'temp').mkdir()
        self.key = ('sample', 'assembly')
        self.home, self.store = paths(self.root, *self.key)
        self.store.mkdir(parents=True)
        self.draft = self.store/'draft.blend'
        self.draft.write_bytes(b'base')
        sha = digest(self.draft)
        write(self.root/PRODUCTION/'sample/model.json', dict(
            id='sample', title='Sample', sources={'original': dict(sha256=sha)}, parts={'assembly': {}}))
        (self.root/PRODUCTION/'.gdignore').touch()
        write(self.home/'part.json', dict(current='v1', adopted=['v1'],
            capture=dict(side='center', size=[16, 24], center_mm=[0, 0, 0], scale_mm=100),
            preview=dict(frame='sample/rest', objects={'center': {'scene': True}})))
        display = dict(label='V1', changes='', issues=[], views={}, refs={}, pairs={}, projections={})
        write(self.home/'history/v1/version.json', dict(model='sample', part='assembly',
            version='v1', historical=True, inputs=dict(blend_sha256=sha, display=display)))
        write(self.store/'draft.json', dict(parent='v1'))
        self.watcher = DraftWatcher(self.root)
        self.clock = self.enterContext(patch('tools.model_sync.time'))
        self.worker = self.enterContext(patch('tools.model_publish.subprocess.run', side_effect=self.render))
        self.enterContext(patch('tools.model_sync.print'))

    def poll(self, seconds):
        self.clock.monotonic.return_value = seconds
        self.watcher.poll()

    def render(self, args, **kwargs):
        job, = read(Path(args[-1]))
        out = Path(job['out'])
        poses = {}
        for name, axis in review_views(job['capture']).items():
            frame = Image.new('RGB', (16, 24))
            frame.putpixel((1, 1), (255, 0, 0))
            frame.save(out/(name+'.png'))
            poses[name] = [[1, 0, 0], [0, 1, 0], axis]
        write(out/'poses.json', poses)
        data = json.dumps(dict(meshes=[{}], nodes=[dict(mesh=0)])).encode()
        header = struct.pack('<4sIIII', b'glTF', 2, 20+len(data), len(data), 0x4E4F534A)
        (out/'center.glb').write_bytes(header+data)
        write(out/'center.json', dict(meshes=1))
        return SimpleNamespace(returncode=0)

    def test_burst_publishes_last_save_once_and_preserves_current(self):
        self.poll(0)
        self.poll(QUIET_SECONDS)
        self.worker.assert_not_called()
        self.draft.write_bytes(b'first')
        self.poll(20)
        self.draft.write_bytes(b'final save')
        self.poll(25)
        self.poll(25+QUIET_SECONDS-1)
        self.worker.assert_not_called()
        self.poll(25+QUIET_SECONDS)
        self.assertFalse(self.watcher.status)
        self.assertEqual(read(self.home/'latest/revision.json'), dict(version='v2'))
        self.assertEqual((self.store/'v2/model.blend').read_bytes(), b'final save')
        self.assertEqual(read(self.home/'part.json')['current'], 'v1')
        self.assertFalse((self.home/'review.json').exists())
        data, _ = scan(self.root)
        versions = data['models'][0]['parts'][0]['versions']
        self.assertEqual([v['state'] for v in versions], ['候选', '当前'])
        self.assertEqual(versions[0]['revision'], 'v2')
        self.assertEqual(set(versions[0]['views']), set(review_views({})))
        self.assertIn('center', versions[0]['meshes'])
        self.watcher = DraftWatcher(self.root)
        self.poll(60)
        self.poll(60+QUIET_SECONDS)
        self.assertTrue(sync(self.root, *self.key)['unchanged'])
        self.worker.assert_called_once()
        self.assertFalse((self.home/'history/v3').exists())

    def test_save_during_render_discards_stale_output_and_retries(self):
        def changed(*args, **kwargs):
            self.draft.write_bytes(b'newest')
            return self.render(*args, **kwargs)
        self.draft.write_bytes(b'offline change')
        self.worker.side_effect = changed
        self.poll(0)
        self.poll(QUIET_SECONDS)
        self.assertIn('失败', self.watcher.status[self.key])
        self.assertFalse((self.home/'history/v2').exists())
        self.assertFalse((self.home/'.publish.lock').exists())
        self.worker.side_effect = self.render
        self.poll(20)
        self.poll(20+QUIET_SECONDS)
        self.assertEqual((self.home/'latest/model.blend').read_bytes(), b'newest')
        self.assertFalse(self.watcher.status)

    def test_matching_draft_reports_newest_export_and_never_revives_a_discard(self):
        self.draft.write_bytes(b'corrected export')
        config = read(self.home/'part.json')
        write(self.home/'part.json', dict(current='v1'))
        self.poll(0)
        self.poll(QUIET_SECONDS)
        self.assertIn('配置', self.watcher.status[self.key])
        write(self.home/'part.json', config)
        self.poll(20)
        self.poll(20+QUIET_SECONDS)
        self.assertFalse(self.watcher.status)
        self.assertEqual(change(self.root, *self.key, 'v2', 'recover'), 'v3')
        change(self.root, *self.key, 'v3', 'discard')
        self.assertEqual(sync(self.root, *self.key), dict(id='sample/assembly/v3', unchanged=True))
        self.worker.assert_called_once()
        self.assertFalse((self.home/'history/v4').exists())

    def test_busy_publisher_then_render_failure_keeps_previous_candidate(self):
        self.draft.write_bytes(b'offline change')
        self.poll(0)
        lock = self.home/'.publish.lock'
        lock.touch()
        self.poll(QUIET_SECONDS)
        self.assertTrue(lock.exists())
        self.worker.assert_not_called()
        lock.unlink()
        self.poll(2*QUIET_SECONDS)
        self.assertEqual(read(self.home/'latest/revision.json')['version'], 'v2')
        self.draft.write_bytes(b'bad')
        self.worker.side_effect = RuntimeError('bad render')
        self.poll(40)
        self.poll(40+QUIET_SECONDS)
        self.poll(100)
        self.assertIn('bad render', self.watcher.status[self.key])
        self.assertEqual(self.worker.call_count, 2)
        self.assertFalse((self.store/'v3').exists())
        self.assertEqual((self.home/'latest/model.blend').read_bytes(), b'offline change')
