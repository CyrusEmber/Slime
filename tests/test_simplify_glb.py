import unittest

import numpy as np

from tools.hero1_runtime import OUTPUT, decode, read_array
from tools.simplify_glb import boundary, reduce_glb


class SimplifyGlbTest(unittest.TestCase):
    def test_restore_only_faded_narrow_scores(self):
        from tools.hero1_armor_lod import faded_scratches

        stroke = np.array([[0, 0, 0], [5, 0, 0], [5, .4, 0], [0, .4, 0]]) * .001
        points = np.vstack([stroke, stroke * [1, 5, 1], stroke])
        faces = np.array([[0, 1, 2], [0, 2, 3]])
        high = np.vstack([faces, faces+4, faces+8])
        src = np.repeat(np.arange(3), 2)
        keep = [0, 2, 4, 5]
        restored = faded_scratches(points, np.zeros(len(points), dtype=int),
                                   high, high[keep], src, src[keep], [0])
        np.testing.assert_array_equal(restored, [0])

    def test_split_armor_trim_reduces_without_opening_seams(self):
        from tools.hero1_armor_lod import compact_armor
        from tools.hero1_runtime import encode

        doc, raw = decode((OUTPUT / 'assembly.glb').read_bytes())
        names = {'Filigree | Hand.L', '09 | Cuirass | Rubs and nicks'}
        doc['meshes'] = [m for m in doc['meshes'] if m['name'] in names]
        self.assertEqual(len(doc['meshes']), 2)
        reduced, data = decode(compact_armor(encode(doc, bytearray(raw)), 10))

        def faces(model, binary, mesh):
            for p in mesh['primitives']:
                xyz = read_array(model, binary, p['attributes']['POSITION'])
                ids = read_array(model, binary, p['indices']).reshape(-1, 3)
                self.assertGreater(len(ids), 0)
                yield xyz[ids]

        for original, low in zip(doc['meshes'], reduced['meshes'], strict=True):
            source = np.vstack(list(faces(doc, raw, original)))
            result = np.vstack(list(faces(reduced, data, low)))
            self.assertLess(len(result), len(source) * .8)
            if low['name'] == 'Filigree | Hand.L':
                _, ids = np.unique(result.reshape(-1, 3), axis=0, return_inverse=True)
                self.assertEqual(boundary(ids).size, 0)

    def test_armor_recovers_missing_small_stud_without_changing_steel_neighbors(self):
        from tools.hero1_part_trials import refine_armor

        tetra = np.array([[0, 0, 0], [1, 0, 0], [0, 1, 0], [0, 0, 1]], dtype=np.float32)
        pos = np.vstack([tetra, tetra * .01 + 2])
        kept = np.array([0, 2, 1, 0, 1, 3, 0, 3, 2, 1, 2, 3], dtype=np.uint32)
        ids = np.concatenate([kept, kept+4])
        args = ids, pos, np.zeros_like(pos), np.array([], dtype=int), kept, .001
        recovered, _ = refine_armor('Torso | Burnished studs.001', *args)
        np.testing.assert_array_equal(recovered, ids)
        cloth, _ = refine_armor('Oxblood wool', *args)
        np.testing.assert_array_equal(cloth, kept)

    def test_equipment_trial_preserves_necklace_binding_and_inlay_carrier(self):
        from tools.hero1_part_trials import trial

        blob = (OUTPUT / 'assembly.glb').read_bytes()
        reduced, parts = trial(blob, 10, True)

        def protected(data):
            doc, raw = decode(data)
            for name in ('Chain | L', 'Chain | R', 'Pauldron.R'):
                mesh = next(n['mesh'] for n in doc['nodes'] if n['name'] == name)
                for p in doc['meshes'][mesh]['primitives']:
                    for stream in [p['indices'], *p['attributes'].values()]:
                        yield read_array(doc, raw, stream)

        for a, b in zip(protected(blob), protected(reduced), strict=True):
            np.testing.assert_array_equal(a, b)
        def crown(data):
            doc, raw = decode(data)
            mesh = next(n['mesh'] for n in doc['nodes'] if n['name'] == 'Hood')
            p = doc['meshes'][mesh]['primitives'][0]
            xyz = read_array(doc, raw, p['attributes']['POSITION'])
            return xyz[xyz[:, 1] >= 1.105]

        np.testing.assert_array_equal(crown(blob), crown(reduced))
        self.assertLess(sum(parts['Hood']), 40000)
        self.assertLess(sum(parts['Cape | Ashen Pilgrim']), 41000)

    def test_pauldron_preserves_trim_and_open_edges(self):
        blob = (OUTPUT / 'assembly.glb').read_bytes()
        candidate, rows = reduce_glb(blob, ['Pauldron.R'], 0.10, surface=0)
        self.assertEqual([r['surface'] for r in rows], [0])
        self.assertAlmostEqual(rows[0]['remaining'] / rows[0]['triangles'], 0.10, delta=0.001)

        def protected(data):
            doc, raw = decode(data)
            mesh = next(n['mesh'] for n in doc['nodes'] if n['name'] == 'Pauldron.R')
            main, *trim = doc['meshes'][mesh]['primitives']
            edges = boundary(read_array(doc, raw, main['indices']))
            pos = read_array(doc, raw, main['attributes']['POSITION'])
            yield pos[np.stack([edges >> 32, edges & 0xffffffff], axis=1)]
            for p in trim:
                yield p['material']
                yield read_array(doc, raw, p['indices'])
                for a in p['attributes'].values():
                    yield read_array(doc, raw, a)

        for before, after in zip(protected(blob), protected(candidate), strict=True):
            np.testing.assert_array_equal(before, after)
        with self.assertRaisesRegex(ValueError, 'valid surface'):
            reduce_glb(blob, ['Pauldron.R'], 0.1, surface=99)

    def test_paired_cape_preserves_thickness_and_rim(self):
        blob = (OUTPUT / 'assembly.glb').read_bytes()
        name = 'Cape | Ashen Pilgrim'
        candidate, rows = reduce_glb(blob, [name], 0.1, paired=True)
        self.assertLessEqual(sum(r['remaining'] for r in rows), sum(r['triangles'] for r in rows) * 0.1)

        def layers(data):
            doc, raw = decode(data)
            mesh = next(n['mesh'] for n in doc['nodes'] if n['name'] == name)
            return [(read_array(doc, raw, p['indices']).reshape(-1, 3),
                     read_array(doc, raw, p['attributes']['POSITION']))
                    for p in doc['meshes'][mesh]['primitives']]

        (outer, front), (inner, back) = layers(candidate)
        (old, original), (lining, _) = layers(blob)
        # Both materials use the same surviving vertex IDs with opposite winding.
        np.testing.assert_array_equal(outer[:len(inner)], inner[:, ::-1])
        np.testing.assert_array_equal(front[outer[len(inner):]], original[old[len(lining):]])
        thickness = np.linalg.norm(front[:len(back)] - back, axis=1)
        self.assertGreater(thickness.min(), 0.0003)
        self.assertLess(thickness.max(), 0.00053)

    def test_paired_rejects_single_surface(self):
        with self.assertRaisesRegex(ValueError, 'two material surfaces'):
            reduce_glb((OUTPUT / 'assembly.glb').read_bytes(), ['Hood'], 0.1, paired=True)

    def test_cape_only(self):
        blob = (OUTPUT / 'assembly.glb').read_bytes()
        name = 'Cape | Ashen Pilgrim'
        candidate, rows = reduce_glb(blob, [name], 0.25)
        doc, raw = decode(blob)
        out, data = decode(candidate)
        self.assertEqual(doc['nodes'], out['nodes'])
        self.assertEqual(doc['materials'], out['materials'])
        self.assertEqual(len(rows), 2)
        self.assertLess(len(candidate), len(blob))
        target = next(n['mesh'] for n in doc['nodes'] if n['name'] == name)
        for i, mesh in enumerate(doc['meshes']):
            for slot, p in enumerate(mesh['primitives']):
                q = out['meshes'][i]['primitives'][slot]
                self.assertEqual(p['material'], q['material'])
                old = read_array(doc, raw, p['indices'])
                new = read_array(out, data, q['indices'])
                if i != target:
                    np.testing.assert_array_equal(old, new)
                    for key, a in p['attributes'].items():
                        np.testing.assert_array_equal(read_array(doc, raw, a),
                                                      read_array(out, data, q['attributes'][key]))
                    continue
                self.assertAlmostEqual(len(new) / len(old), 0.25, delta=0.001)
                pos = read_array(out, data, q['attributes']['POSITION'])
                self.assertLess(new.max(), len(pos))
                self.assertEqual(len(np.unique(new)), len(pos))
                self.assertEqual(len(pos), len(read_array(out, data, q['attributes']['NORMAL'])))
                original = read_array(doc, raw, p['attributes']['POSITION'])
                for ids, vertices in [(old, original), (new, pos)]:
                    edges = boundary(ids)
                    coords = vertices[np.stack([edges >> 32, edges & 0xffffffff], axis=1)]
                    if ids is old:
                        expected = coords
                    else:
                        np.testing.assert_array_equal(expected, coords)

    def test_unknown_node(self):
        with self.assertRaisesRegex(ValueError, 'unshared mesh'):
            reduce_glb((OUTPUT / 'assembly.glb').read_bytes(), ['not present'], 0.5)

    def test_baked_sword_cannot_be_reduced_as_untextured(self):
        with self.assertRaisesRegex(ValueError, 'untextured GLB'):
            reduce_glb((OUTPUT / 'vespers.glb').read_bytes(), ['Grip | foundation'], 0.5)
