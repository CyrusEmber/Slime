import copy
import unittest

import numpy as np

from tools.bake_vespers import BLADE, CINDERS, loft, finish
from tools.hero1_runtime import OUTPUT, decode, read_array
from tools.vespers_lod import BUDGETS, guard_components, mesh_data, rebuild
from tools.bake_vespers import uv


class VespersBakeTest(unittest.TestCase):
    def test_complete_sword_tiers(self):
        doc, raw = decode((OUTPUT / 'vespers.glb').read_bytes())
        for budget in BUDGETS:
            out = copy.deepcopy(doc)
            out['meshes'].pop(1)
            binary = bytearray()
            counts = rebuild(doc, raw, out, binary, budget, uv)
            self.assertLessEqual(sum(counts.values()), budget)
            self.assertEqual(len(counts), 14)
            for mesh in out['meshes']:
                if budget == 20000 and mesh['name'] == 'Grip | crossing seam':
                    bands, _, _ = mesh_data(out, binary, mesh)
                    a, b, c = bands.transpose(1, 0, 2)
                    outward = np.cross(b-a, c-a)[:, [0, 2]]
                    radial = bands.mean(1)[:, [0, 2]]
                    self.assertTrue(((outward * radial).sum(1) > 0).all())
                    # The two strips must wind in opposite directions.
                    edges = c-a
                    twist = (a[:, 0]*edges[:, 2] - a[:, 2]*edges[:, 0]) * edges[:, 1]
                    self.assertGreater((twist > 0).sum(), 200)
                    self.assertGreater((twist < 0).sum(), 200)
                if budget == 20000 and mesh['name'] == 'Arch | recess.L':
                    source = next(m for m in doc['meshes'] if m['name'] == mesh['name'])
                    original, _, _ = mesh_data(doc, raw, source)
                    reduced, _, _ = mesh_data(out, binary, mesh)
                    # Each of the eight arches crosses this narrow axial band
                    # between the two rows of ribs. Preserve its exact profile.
                    groups, lo, hi, _ = guard_components(original)
                    expected = original[(lo[groups, 1] > .212) & (hi[groups, 1] < .219)
                                        & (hi[groups, 1] > .2185)]
                    self.assertEqual(len(expected), 8 * 200)
                    self.assertTrue(set(map(bytes, expected)) <= set(map(bytes, reduced)))
                    for side in (-1, 1):
                        wing = reduced[:, :, 0].mean(1) * side > .055
                        self.assertGreater(wing.sum(), 1200)
                total = 0
                for primitive in mesh['primitives']:
                    ids = read_array(out, binary, primitive['indices']).reshape(-1, 3)
                    xyz = read_array(out, binary, primitive['attributes']['POSITION'])[ids]
                    total += len(ids)
                    a, b, c = xyz.transpose(1, 0, 2)
                    self.assertTrue((np.linalg.norm(np.cross(b-a, c-a), axis=1) > 0).all())
                    if mesh['name'] == BLADE:
                        self.assertGreater(np.linalg.norm(xyz.mean(1)[:, :2], axis=1).min(), .022)
                        tex = read_array(out, binary, primitive['attributes']['TEXCOORD_0'])
                        self.assertTrue((tex >= 0).all() and (tex <= 1).all())
                self.assertEqual(total, counts[mesh['name']])
                if mesh['name'].startswith('Fire | '):
                    self.assertEqual(len(mesh['primitives']), 9)

    def test_blade_seat_and_winding(self):
        doc, raw = decode((OUTPUT / 'vespers.glb').read_bytes())
        high = []
        for node in doc['nodes']:
            if node['name'] not in (BLADE, CINDERS):
                continue
            for p in doc['meshes'][node['mesh']]['primitives']:
                xyz = read_array(doc, raw, p['attributes']['POSITION'])
                high.append(xyz[read_array(doc, raw, p['indices']).reshape(-1, 3)])
        source = np.concatenate(high)
        points, normals, uv, faces = loft(source)
        self.assertLess(len(faces), len(source) / 10)
        self.assertTrue(np.isfinite(normals).all())
        self.assertTrue((uv >= 0).all() and (uv <= 1).all())
        self.assertGreater(np.linalg.norm(points[:, :2], axis=1).min(), .023)
        self.assertGreater(np.linalg.norm(points[faces].mean(axis=1)[:, :2], axis=1).min(), .023)
        np.testing.assert_allclose(points[:, 1].min(), source[:, :, 1].min())
        np.testing.assert_allclose(points[:, 1].max(), source[:, :, 1].max(), atol=1e-8)
        _, index = np.unique(points, axis=0, return_inverse=True)
        welded = index.ravel()[faces]
        directions = np.column_stack([welded.ravel(), np.roll(welded, 1, axis=1).ravel()])
        edges, counts = np.unique(np.sort(directions, axis=1), axis=0, return_counts=True)
        self.assertTrue((counts == 2).all())
        self.assertEqual(len(np.unique(directions, axis=0)), len(edges)*2)

    def test_ember_ramp(self):
        doc, _ = decode((OUTPUT / 'vespers.glb').read_bytes())
        heat = {m['name']: finish(m)[-1] for m in doc['materials'] if m['name'].startswith('VP.Cinders | ')}
        self.assertLess(heat['VP.Cinders | Charcoal'], heat['VP.Cinders | Deep'])
        self.assertLess(heat['VP.Cinders | Deep'], heat['VP.Cinders | Amber'])
