import json
import tempfile
import unittest
from dataclasses import replace
from pathlib import Path
from unittest.mock import patch

from tools import model_board, model_inventory
from tools.model_records import Camera, Media, Model, PRODUCTION, Revision, digest, histories, Progress
from tools.model_context import context, resolve
from tools.model_progress import review, summarize
from tools.model_compare import capture_key, compose
from tools.model_migration import copy_verified, mappings, stage_work, rehearse
from PIL import Image


class ProductionTest(unittest.TestCase):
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
        path = self.file(PRODUCTION / model / 'parts/greave_l' / version / 'front.png', model.encode())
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

    def test_archive_distinguishes_script_inputs_from_outputs(self):
        helmet = self.file('output/hero1_helmet_v1/Hero1-Helmet.blend')
        cloth = self.file('output/hero1_cloth_v3/Cloth.glb')
        self.file('tools/hero1_cloth.py', b"out = root / 'output/hero1_cloth_v3'\n"
                                         b"source = root / 'output/hero1_helmet_v1/Hero1-Helmet.blend'")
        with self.assertRaisesRegex(ValueError, 'tools/hero1_cloth.py'):
            model_board.move(self.root, helmet.parent.name, False)
        self.assertTrue(helmet.is_file())
        model_board.move(self.root, cloth.parent.name, False)
        self.assertFalse(cloth.exists())
        model_board.move(self.root, cloth.parent.name, True)
        self.assertEqual(cloth.read_bytes(), b'data')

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
        self.assertEqual({p['id'] for p in data['models'][0]['parts']}, {'greave', 'greave_l'})
        self.assertEqual(len(images), 2)
        (self.root / PRODUCTION / '.gdignore').unlink()
        with self.assertRaisesRegex(ValueError, 'gdignore'):
            model_board.scan(self.root)

    def test_inventory_preserves_aliases_and_unknown_files(self):
        name = 'output/hero1_shoulders_v5/V4-Front.png'
        alias = self.file(name)
        self.file('_backup/model-board/hero1_helmet_v3/Front.png')
        self.file('output/unrelated/photo.png')
        self.file('output/ashen_dawn_02/front.tmp')
        self.file('tools/hero1_helmet.py', b"base=root/'output/hero1_shoulders_v5/a.blend'")
        self.file('tools/ashen_dawn_leg.py', b"base=g.out/'Ashen Dawn - Greave Assembly.blend'")
        before = set(self.root.rglob('*'))
        result = model_inventory.inventory(self.root)
        self.assertEqual(set(self.root.rglob('*')), before)
        row = next(item for item in result['files'] if item['source'] == name)
        self.assertIn('/shoulders/v4/legacy/hero1_shoulders_v5/', row['target'])
        self.assertEqual(row['sha256'], digest(alias))
        self.assertEqual(result['summary']['unresolved'], ['output/unrelated/photo.png'])
        self.assertEqual(result['summary']['counts']['archive'], 1)
        self.assertEqual(result['summary']['active_writes'], ['output/ashen_dawn_02/front.tmp'])
        self.assertEqual(result['summary']['missing_inputs'], ['output/ashen_dawn_02/Ashen Dawn - Greave Assembly.blend',
                                                              'output/hero1_shoulders_v5/a.blend'])

    def test_migration_preflights_full_restore(self):
        alias = self.file('output/hero1_shoulders_v5/V4-Front.png')
        archived = self.file('_backup/model-board/hero1_helmet_v3/Front.png')
        self.file('output/unrelated/photo.png')
        rows = list(mappings(model_inventory.inventory(self.root)))
        stage, target = self.root / 'stage', self.root / 'restored'
        self.assertEqual(copy_verified(self.root, stage, rows), 2)
        undo = [(b, a, sha) for a, b, sha in rows]
        conflict = self.file(target / undo[-1][1], b'owner')
        with self.assertRaisesRegex(ValueError, 'Conflicting migration'):
            copy_verified(stage, target, undo)
        self.assertFalse((target / undo[0][1]).exists())
        self.assertEqual(conflict.read_bytes(), b'owner')
        clean = self.root / 'clean'
        self.assertEqual(copy_verified(stage, clean, undo), 2)
        for path in (alias, archived):
            self.assertEqual(digest(clean / path.relative_to(self.root)), digest(path))
        self.assertFalse((clean / 'output/unrelated').exists())

    def test_modified_during_scan(self):
        name = 'output/ashen_dawn_02/Front.png'
        self.file(name)
        with patch.object(model_inventory, 'stamp', side_effect=[(1, 1, 1), (1, 2, 2)]):
            result = model_inventory.inventory(self.root)
        self.assertEqual(result['summary']['active_writes'], [name])
        self.assertIsNone(result['files'][0]['sha256'])

    def test_work_migration_and_archive_shadow(self):
        legacy = self.file('output/hero1_helmet_v1/Front.png')
        self.file('output/hero1_shoulders_v5/V4-Front.png')
        self.file('output/hero1_shoulders_v4/Study-Left.png')
        self.file('output/other/log.txt')
        with patch('tools.model_migration.blend_paths', return_value=[]):
            self.assertEqual(stage_work(self.root, 'blender')['copied'], 3)
            self.assertEqual(rehearse(self.root, 'blender')['restored'], 3)
        folder = self.root / PRODUCTION / 'hero1/work/hero1_helmet_v1'
        images = model_board.scan(self.root)[1].values()
        self.assertIn(folder / 'Front.png', images)
        self.assertNotIn(legacy, images)
        self.assertIn(folder.parent / 'hero1_shoulders_v5/V4-Front.png', images)
        name = folder.name
        model_board.move(self.root, name, False)
        self.assertTrue(legacy.exists())
        self.assertNotIn(legacy, model_board.scan(self.root)[1].values())
        model_board.move(self.root, name, True)
        self.file('tools/hero1_cloth.py', b"base=root/'assets/models/production/hero1/work/hero1_helmet_v1/Front.png'")
        with self.assertRaisesRegex(ValueError, 'hero1_cloth.py'):
            model_board.move(self.root, name, False)
        (folder / 'Front.png').write_bytes(b'new work')
        with self.assertRaisesRegex(ValueError, 'Conflicting migration'):
            stage_work(self.root, 'blender')
        self.assertEqual((folder / 'Front.png').read_bytes(), b'new work')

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
            for source in model.sources.values():
                self.assertFalse(Path(source['path']).is_relative_to(PRODUCTION))
        for folder, pattern in [('scenes', '*.tscn'), ('data', '*.json'), ('scripts', '*.gd')]:
            for path in (root / folder).rglob(pattern):
                self.assertNotIn(PRODUCTION.as_posix(), path.read_text(encoding='utf-8'), path)
