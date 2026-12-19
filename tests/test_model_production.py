import json
import tempfile
import unittest
from dataclasses import replace
from pathlib import Path
from unittest.mock import patch

from tools import model_board
from tools.model_records import Camera, Media, Model, PRODUCTION, Revision, digest, histories, Progress
from tools.model_context import context, resolve
from tools.model_progress import review, summarize
from tools.model_compare import capture_key, compose
from PIL import Image


class ProductionTest(unittest.TestCase):
    def test_latest_replaces_exports_and_preserves_local_history(self):
        from tools.model_storage import install, paths, snapshot_path
        home, store = paths(self.root,'hero1','arms')
        for version in ('v1','v2','v3'):
            scratch = self.root/version
            project = self.file(f'{version}/snapshot/model.blend',version.encode())
            if version == 'v1':
                self.file('v1/snapshot/left.glb')
            inputs = dict(blend_sha256=digest(project) if version != 'v3' else 'bad')
            self.file(f'{version}/history/version.json',json.dumps(dict(inputs=inputs)).encode())
            if version == 'v3':
                with self.assertRaises(ValueError):
                    install(scratch,home,store,version)
            else:
                install(scratch,home,store,version)
        self.assertFalse((home/'latest/left.glb').exists())
        self.assertTrue((store/'v1/left.glb').exists())
        self.assertFalse((store/'v3').exists())
        self.assertFalse((home/'history/v3').exists())
        clean = self.root/'empty'
        self.assertFalse(snapshot_path(home,clean,'v1').exists())
        self.assertEqual((snapshot_path(home,clean,'v2')/'model.blend').read_bytes(),b'v2')

    def setUp(self):
        self.root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.file(PRODUCTION / '.gdignore')
        for model in ('hero1', 'ashen_dawn'):
            original = self.file(f'originals/{model}.glb', model.encode())
            source = dict(path=f'originals/{model}.glb', sha256=digest(original))
            manifest = dict(id=model, title=model, sources={'original': source})
            self.file(PRODUCTION / model / 'model.json', json.dumps(manifest).encode())

    def file(self, name, data=b'data'):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
        return path

    def revision(self, model, version):
        path = self.file(PRODUCTION / model / 'parts/greave_l/history' / version / 'front.png', model.encode())
        camera = Camera('front', 'Front', 'rest', [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1],
                        400, [0, 0, 100, 200], 'soft', {'samples': 5})
        media = Media('shot', 'render', camera.id, path.name, digest(path))
        return Revision(model, 'greave_l', version, 'left', 'v2' if version == 'v10' else None,
                        'original', digest(self.root / f'originals/{model}.glb'), 'base01', 'silver_hd',
                        {'knee_l': 'v2'}, [camera], [media], ['art.front'], {'seed': 1}, 'fit', {}, [],
                        '2026-12-17T00:00:00Z')

    def test_independent_histories_and_pending(self):
        for model in ('hero1', 'ashen_dawn'):
            self.revision(model, 'v2').publish(self.root)
        new = self.revision('ashen_dawn', 'v10')
        old_board, _ = model_board.scan(self.root)
        self.assertEqual([v['status'] for v in old_board['models'][1]['parts'][0]['versions']],
                         ['complete', 'pending'])
        new.publish(self.root)
        with self.assertRaises(FileExistsError):
            new.publish(self.root)
        versions = {m.id: [v.version for v in rows] for m, _, rows, _ in histories(self.root)}
        self.assertEqual(versions, {'hero1': ['v2'], 'ashen_dawn': ['v10', 'v2']})
        (new.directory(self.root) / 'front.png').write_bytes(b'truncated')
        _, _, rows, pending = next(histories(self.root))
        self.assertEqual([v.version for v in rows], ['v2'])
        self.assertIn('Invalid media', pending['v10'])
        self.assertEqual(resolve(self.root, 'ashen_dawn', 'greave_l', 'latest').version, 'v2')
        with self.assertRaisesRegex(ValueError, 'Invalid media'):
            resolve(self.root, 'ashen_dawn', 'greave_l', 'v10')

    def test_latest_requires_a_valid_revision(self):
        revision = self.revision('hero1', 'v2')
        revision.publish(self.root)
        review(self.root, 'hero1', 'greave_l', 'v2', 'accepted')
        (revision.directory(self.root) / 'version.json').write_bytes(b'{')
        with self.assertRaisesRegex(ValueError, 'No completed revision'):
            resolve(self.root, 'hero1', 'greave_l', 'latest')
        self.revision('hero1', 'v10').publish(self.root)
        with self.assertRaises(json.JSONDecodeError):
            resolve(self.root, 'hero1', 'greave_l', 'accepted')

    def test_reject_unpinned_or_incomplete_media(self):
        revision = self.revision('hero1', 'v2')
        for bad in (replace(revision, dependencies={'knee_l': 'latest'}),
                    replace(revision, media=[replace(revision.media[0], path='../front.png')]),
                    replace(revision, media=[]), replace(revision, source_sha256='stale')):
            with self.assertRaises(ValueError):
                bad.publish(self.root)
        self.assertFalse((revision.directory(self.root) / 'version.json').exists())

    def test_mixed_index_and_import_boundary(self):
        self.file('output/hero1_greave_v1/Front.png')
        self.revision('hero1', 'v2').publish(self.root)
        data, images = model_board.scan(self.root)
        self.assertEqual({p['id'] for p in data['models'][0]['parts']}, {'greave_l'})
        self.assertEqual(len(images), 1)
        (self.root / PRODUCTION / '.gdignore').unlink()
        with self.assertRaisesRegex(ValueError, 'gdignore'):
            model_board.scan(self.root)

    def test_review_counts_and_pins(self):
        self.revision('hero1', 'v2').publish(self.root)
        review(self.root, 'hero1', 'greave_l', 'v2', 'accepted')
        replace(self.revision('hero1', 'v10'), checks={'fit': 'passed'}).publish(self.root)
        model = model_board.scan(self.root)[0]['models'][0]
        self.assertEqual(model['counts'], dict(total=1, produced=1, verified=1, accepted=0))
        self.assertEqual(model['parts'][0]['progress']['status'], 'pending')
        self.assertEqual(resolve(self.root, 'hero1', 'greave_l', 'accepted').version, 'v2')
        self.assertEqual(resolve(self.root, 'hero1', 'greave_l', 'latest').version, 'v10')
        review(self.root, 'hero1', 'greave_l', 'v10', 'changes', 'edge')
        self.assertEqual(model_board.scan(self.root)[0]['models'][0]['parts'][0]['progress']['issues'], ['edge'])
        record = Progress('sound', 'effects', 'Wind', 'quiet', 'accepted', ['take1'], ['clip'], '',
                          {'volume': 'passed'}, [], 'take1', '2026-12-17')
        self.assertEqual(summarize([record, replace(record, status='archived')]),
                         dict(total=1, produced=1, verified=1, accepted=1))

    def test_context_uses_review_for_the_pinned_revision(self):
        subject = self.root, 'hero1', 'greave_l'
        self.revision('hero1', 'v2').publish(self.root)
        review(*subject, 'v2', 'accepted')
        replace(self.revision('hero1', 'v10'), issues=['fit']).publish(self.root)
        self.assertEqual(context(*subject, 'latest', ['front'], [])['review'], 'pending')
        review(*subject, 'v10', 'changes', 'first')
        review(*subject, 'v10', 'changes', 'edge')
        latest = context(*subject, 'latest', ['front'], [])
        self.assertEqual(latest['review'], 'changes')
        self.assertEqual(latest['issues'], ['fit', 'edge'])
        self.assertEqual(latest['accepted_version'], 'v2')
        accepted = context(*subject, 'accepted', ['front'], [])
        self.assertEqual(accepted['review'], 'accepted')
        self.assertEqual(accepted['issues'], [])
        review(*subject, 'v10', 'accepted')
        self.assertEqual(context(*subject, 'v10', ['front'], [])['issues'], ['fit'])

    def test_capture_and_comparison(self):
        camera = self.revision('hero1', 'v2').cameras[0]
        self.assertEqual(capture_key(camera), capture_key(replace(camera)))
        for changed in (replace(camera, scale_mm=401), replace(camera, lighting='dark'),
                        replace(camera, crop=[1, 1, 100, 200]), replace(camera, pose='walk')):
            self.assertNotEqual(capture_key(camera), capture_key(changed))
        images = [Image.new('RGB', (4, 4), color) for color in ('black', 'white')]
        for opacity, value in [(0, 0), (.5, 127), (1, 255)]:
            self.assertEqual(compose(images, 'overlay', opacity, []).getpixel((2, 2)), (value,)*3)
        self.assertEqual(compose([images[1], *images], 'three', .5, []).size, (12, 4))

    def test_project_isolation(self):
        root = Path(__file__).resolve().parents[1]
        self.assertTrue((root / PRODUCTION / '.gdignore').is_file())
        for name in ('hero1', 'ashen_dawn'):
            model = Model.load(root, name)
            self.assertTrue(Path(model.sources['original']['path']).is_relative_to('ref/models'))
        for folder, pattern in [('scenes', '*.tscn'), ('data', '*.json'), ('scripts', '*.gd')]:
            for path in (root / folder).rglob(pattern):
                self.assertNotIn(PRODUCTION.as_posix(), path.read_text(encoding='utf-8'), path)
