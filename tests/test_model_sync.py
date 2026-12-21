import json
import struct
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

from PIL import Image

from tools.model_art import register_view
from tools.model_board import scan
from tools.model_body import key
from tools.model_catalog import read, write
from tools.model_records import PRODUCTION, digest
from tools.model_storage import change, paths, snapshot_path
from tools.model_sync import sync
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
        self.worker = self.enterContext(patch('tools.model_publish.subprocess.run', side_effect=self.render))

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
        for side in job['profile']['objects']:
            (out/(side+'.glb')).write_bytes(header+data)
            write(out/(side+'.json'), dict(meshes=1))
        return SimpleNamespace(returncode=0)

    def test_part_lighting_records_the_active_limb_and_studio_settings(self):
        profile = read(self.home/'part.json')
        profile['capture'].update(lighting='hero1_part_studio', side='left',
                                  center_mm=[110, 19, 215], opposite_view='Right',
                                  samples=16, exposure=-.5, inner_fill_w=5)
        profile['preview']['objects'] = {'left': {'scene': True}, 'right': {'scene': True}}
        write(self.home/'part.json', profile)
        self.draft.write_bytes(b'part lighting')
        sync(self.root, *self.key)
        cameras = read(self.home/'history/v2/version.json')['cameras']
        for camera in cameras:
            self.assertEqual(camera['lighting'], 'hero1_part_studio')
            x = -110 if camera['view'] == 'Right' else 110
            self.assertEqual(camera['settings'], dict(center_mm=[x, 19, 215], size=[16, 24],
                                                      samples=16, exposure=-.5, inner_fill_w=5))

    def test_capture_change_renders_saved_part_once_and_archives_previous(self):
        self.draft.write_bytes(b'finished metal')
        sync(self.root, *self.key)
        self.assertFalse((self.store/'v2').exists())
        profile = read(self.home/'part.json')
        profile['capture'].update(lighting='hero1_part_studio', samples=17, exposure=0)
        write(self.home/'part.json', profile)
        sync(self.root,*self.key)
        record = read(self.home/'history/v3/version.json')
        self.assertEqual(record['parent'], 'v2')
        self.assertEqual(record['inputs']['capture']['samples'], 17)
        self.assertEqual((self.store/'v2/model.blend').read_bytes(), self.draft.read_bytes())
        self.assertTrue((self.store/'v2/center.glb').is_file())
        self.assertFalse((self.store/'v3').exists())
        self.assertTrue(sync(self.root, *self.key)['unchanged'])
        self.assertEqual(self.worker.call_count, 2)
        self.assertEqual(read(self.home/'part.json')['current'], 'v1')

    def test_sync_checkout_without_draft_reuses_verified_latest(self):
        self.draft.write_bytes(b'portable')
        sync(self.root, *self.key)
        self.draft.unlink()
        (self.store/'draft.json').unlink()
        self.assertTrue(sync(self.root, *self.key)['unchanged'])
        profile = read(self.home/'part.json')
        profile['capture']['scale_mm'] += 1
        write(self.home/'part.json', profile)
        self.assertEqual(sync(self.root, *self.key)['id'], 'sample/assembly/v3')
        self.assertFalse(self.draft.exists())
        self.assertEqual((self.home/'latest/model.blend').read_bytes(), b'portable')
        (self.home/'latest/model.blend').write_bytes(b'changed')
        with self.assertRaises(ValueError):
            sync(self.root, *self.key)
        self.assertEqual(self.worker.call_count, 2)

    def test_latest_can_be_adopted_and_edited_without_changing_its_snapshot(self):
        (self.home/'model.blend').write_bytes(b'base')
        self.draft.write_bytes(b'approved')
        sync(self.root, *self.key)
        change(self.root, *self.key, 'v2', 'adopt')
        self.assertFalse((self.store/'v2').exists())
        self.draft.unlink()
        change(self.root, *self.key, 'v2', 'draft')
        self.draft.write_bytes(b'edit')
        sync(self.root, *self.key)
        self.assertEqual((self.home/'model.blend').read_bytes(), b'approved')
        self.assertEqual((self.store/'v2/model.blend').read_bytes(), b'approved')
        self.assertEqual((self.home/'latest/model.blend').read_bytes(), b'edit')
        self.assertEqual(read(self.home/'part.json')['current'], 'v2')

    def test_failed_latest_swap_restores_the_previous_revision(self):
        self.draft.write_bytes(b'first')
        sync(self.root, *self.key)
        self.draft.write_bytes(b'second')
        rename = Path.rename
        def fail_install(source, target):
            if source.name == 'snapshot' and target == self.home/'latest':
                raise PermissionError('busy')
            return rename(source, target)
        with patch.object(Path, 'rename', fail_install), self.assertRaises(PermissionError):
            sync(self.root, *self.key)
        self.assertFalse((self.home/'history/v3').exists())
        self.assertEqual(read(self.home/'latest/revision.json')['version'], 'v2')
        self.assertEqual((self.home/'latest/model.blend').read_bytes(), b'first')
        self.assertEqual(sync(self.root, *self.key)['id'], 'sample/assembly/v3')

    def test_equipped_review_preserves_runtime_body_and_center_side(self):
        profile = read(self.home/'part.json')
        profile['preview']['objects']['equipped'] = {'collection': 'Equipped'}
        profile['capture']['side'] = 'equipped'
        write(self.home/'part.json', profile)
        self.draft.write_bytes(b'equipped assembly')
        sync(self.root, *self.key)
        record = read(self.home/'history/v2/version.json')
        self.assertEqual(record['side'], 'center')
        self.assertEqual(record['inputs']['capture']['side'], 'equipped')
        preview = read(self.home/'latest/preview.json')
        for key in ['center', 'equipped']:
            self.assertEqual(digest(self.home/'latest'/(key+'.glb')), preview['files'][key]['sha256'])

    def test_burst_publishes_last_save_once_and_preserves_current(self):
        self.worker.assert_not_called()
        self.draft.write_bytes(b'first')
        self.draft.write_bytes(b'final save')
        self.worker.assert_not_called()
        sync(self.root,*self.key)
        self.assertEqual(read(self.home/'latest/revision.json'), dict(version='v2'))
        self.assertEqual((snapshot_path(self.home, self.store, 'v2')/'model.blend').read_bytes(), b'final save')
        self.assertEqual(read(self.home/'part.json')['current'], 'v1')
        self.assertFalse((self.home/'review.json').exists())
        data, _ = scan(self.root)
        versions = data['models'][0]['parts'][0]['versions']
        self.assertEqual([v['state'] for v in versions], ['候选', '当前'])
        self.assertEqual(versions[0]['revision'], 'v2')
        self.assertEqual(set(versions[0]['views']), set(review_views({})))
        self.assertIn('center', versions[0]['meshes'])
        self.assertTrue(sync(self.root, *self.key)['unchanged'])
        self.worker.assert_called_once()
        self.assertFalse((self.home/'history/v3').exists())

    def test_two_iterations_are_independent_per_part_and_leave_assembly_alone(self):
        manifest = self.root/PRODUCTION/'sample/model.json'
        data = read(manifest)
        parts = ('helmet', 'gorget')
        for part in parts:
            data['parts'][part] = {'title': part}
            home, store = paths(self.root, 'sample', part)
            profile = read(self.home/'part.json')
            write(home/'part.json', dict(profile, current=None, adopted=[]))
            store.mkdir(parents=True)
            (store/'draft.blend').write_bytes(b'first')
        write(manifest, data)
        # Each request targets only the selected part.
        for part in parts:
            result = sync(self.root, 'sample', part)
            self.assertEqual(result['id'], f'sample/{part}/v1')
            _, store = paths(self.root, 'sample', part)
            write(store/'draft.json', dict(parent='v1'))
            (store/'draft.blend').write_bytes(b'second')
        for part in parts:
            sync(self.root, "sample", part)
        for part in parts:
            home, store = paths(self.root, 'sample', part)
            self.assertEqual((store/'v1/model.blend').read_bytes(), b'first')
            self.assertEqual((snapshot_path(home, store, 'v2')/'model.blend').read_bytes(), b'second')
            self.assertEqual(read(home/'history/v2/version.json')['parent'], 'v1')
            self.assertEqual(sync(self.root, 'sample', part), dict(id=f'sample/{part}/v2', unchanged=True))
            self.assertIsNone(read(home/'part.json')['current'])
            self.assertFalse((home/'review.json').exists())
        self.assertEqual(self.worker.call_count, 4)
        self.assertFalse((self.home/'history/v2').exists())

    def test_late_part_art_reaches_prior_round_and_is_pinned_on_next_save(self):
        manifest = self.root/PRODUCTION/'sample/model.json'
        data = read(manifest)
        data['parts']['helmet'] = {'title': 'Helmet'}
        write(manifest, data)
        home, store = paths(self.root, 'sample', 'helmet')
        profile = dict(read(self.home/'part.json'), design='silver_hd', current=None, adopted=[])
        write(home/'part.json', profile)
        store.mkdir(parents=True)
        draft = store/'draft.blend'
        draft.write_bytes(b'first')
        sync(self.root, 'sample', 'helmet')
        first = home/'history/v1/version.json'
        original = digest(first)
        master = Path('art.png')
        Image.new('RGB', (16, 24), 'silver').save(self.root/master)
        row = register_view(self.root, 'sample', 'silver_hd', 'helmet', 'front', dict(master=master))
        index = dict(model='sample', design='silver_hd', views=[row])
        index['id'] = key(index)
        write(self.root/'ref/models/sample/registration/silver_hd/registered'/(index['id']+'.json'), index)
        profile['inputs'] = {'registration': index['id']}
        write(home/'part.json', profile)
        self.assertFalse((home/'history/v2').exists())
        draft.write_bytes(b'second')
        sync(self.root,'sample','helmet')
        self.assertEqual(digest(first), original)
        self.assertEqual(read(home/'history/v2/version.json')['inputs']['registration'], index['id'])
        board, images = scan(self.root)
        rows = next(p['versions'] for p in board['models'][0]['parts'] if p['id'] == 'helmet')
        self.assertEqual(len(rows), 2)
        for version in rows:
            self.assertEqual(images[version['refs']['Front'][0]], self.root/'temp/model-art'/row['id']/'registered.png')

    def test_save_during_render_discards_stale_output_and_retries(self):
        def changed(*args, **kwargs):
            self.draft.write_bytes(b'newest')
            return self.render(*args, **kwargs)
        self.draft.write_bytes(b'offline change')
        self.worker.side_effect = changed
        with self.assertRaises(ValueError):
            sync(self.root,*self.key)
        self.assertFalse((self.home/'history/v2').exists())
        self.assertFalse((self.home/'.publish.lock').exists())
        self.worker.side_effect = self.render
        sync(self.root,*self.key)
        self.assertEqual((self.home/'latest/model.blend').read_bytes(), b'newest')

    def test_matching_draft_reports_newest_export_and_never_revives_a_discard(self):
        self.draft.write_bytes(b'corrected export')
        config = read(self.home/'part.json')
        write(self.home/'part.json', dict(current='v1'))
        with self.assertRaisesRegex(ValueError,'配置'):
            sync(self.root,*self.key)
        write(self.home/'part.json', config)
        sync(self.root,*self.key)
        self.assertEqual(change(self.root, *self.key, 'v2', 'recover'), 'v3')
        change(self.root, *self.key, 'v3', 'discard')
        self.assertEqual(sync(self.root, *self.key), dict(id='sample/assembly/v3', unchanged=True))
        self.worker.assert_called_once()
        self.assertFalse((self.home/'history/v4').exists())


    def test_clean_checkout_renders_adopted_source_on_request(self):
        import shutil
        profile = read(self.home/'part.json')
        (self.home/'model.blend').write_bytes(self.draft.read_bytes())
        profile['blend_sha256'] = digest(self.home/'model.blend')
        write(self.home/'part.json',profile)
        shutil.rmtree(self.home/'history')
        shutil.rmtree(self.store)
        scan(self.root)
        self.worker.assert_not_called()
        self.assertEqual(sync(self.root,*self.key)['id'],'sample/assembly/v2')
        self.assertEqual(read(self.home/'part.json'),profile)

    def test_busy_publisher_preserves_current(self):
        self.draft.write_bytes(b'changed')
        (self.home/'.publish.lock').touch()
        with self.assertRaises(FileExistsError):
            sync(self.root,*self.key)
        self.worker.assert_not_called()
