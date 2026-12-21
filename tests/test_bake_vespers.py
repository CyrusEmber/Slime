import copy
import tempfile
from pathlib import Path
from io import BytesIO
import unittest

import numpy as np
from PIL import Image

from tools.bake_vespers import ASH, BLADE, CINDERS, loft, finish
from tools.hero1_runtime import ROOT, OUTPUT, decode, read_array, recover, prepare_geometry, stats
from tools.model_storage import blender_executable
from tools.vespers_lod import BUDGETS, guard_components, mesh_data, rebuild
from tools.bake_vespers import uv


class VespersBakeTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        with tempfile.TemporaryDirectory(dir=ROOT/'temp') as name:
            path = recover(ROOT, 'vespers', Path(name), blender_executable(), temporary=True)
            cls.source = prepare_geometry(path.read_bytes(), 'vespers')

    def test_split_delivery(self):
        doc, raw = decode((OUTPUT / 'vespers.glb').read_bytes())
        self.assertLessEqual(stats(doc)['triangles'], 21000)
        wrap = next(m for m in doc['meshes'] if m['name'] == 'Grip | crossing seam')
        bands, normals, _ = mesh_data(doc, raw, wrap)
        self.assertTrue(2500 <= len(bands) <= 3000)
        self.assertTrue(np.isfinite(normals).all())
        # Both ends must disappear under the metal fittings. No loose flap
        # or exposed squared end between the collar and the pommel.
        points = bands.reshape(-1, 3) * 1000
        ends = points[(points[:, 1] < -70) | (points[:, 1] > 68)]
        self.assertLess(np.hypot(ends[:, 0], ends[:, 2]/.92).max(), 11.6)
        self.assertGreater(np.hypot(points[:, 0], points[:, 2]/.92).max(), 13.5)
        self.assertEqual([m['name'] for m in doc['meshes'][:2]], [BLADE, ASH])
        self.assertEqual(doc['nodes'][-1]['name'], 'Wheel | fractured collar')
        self.assertEqual(doc['asset']['extras']['vespers_emission_scale'], 2.1)
        self.assertEqual(len(doc['images']), 2)
        for image in doc['images']:
            view = doc['bufferViews'][image['bufferView']]
            start = view['byteOffset']
            atlas = np.asarray(Image.open(BytesIO(raw[start:start+view['byteLength']])))
            self.assertEqual(atlas.shape, (4864, 768, 4))
            for side in np.hsplit(atlas, 2):
                for region in (side[300:950], side[1300:4200]):
                    self.assertGreater(np.ptp(region[:, :, 3]), 50)
        for mesh in [*doc['meshes'][:2], doc['meshes'][-1]]:
            if mesh is not doc['meshes'][-1]:
                self.assertEqual(len(mesh['primitives']), 1)
            xyz, normals, _ = mesh_data(doc, raw, mesh)
            self.assertTrue(np.isfinite(normals).all())
            _, inverse = np.unique(xyz.reshape(-1, 3), axis=0, return_inverse=True)
            faces = inverse.reshape(-1, 3)
            directed = np.column_stack([faces.ravel(), np.roll(faces, 1, axis=1).ravel()])
            self.assertEqual(len(np.unique(directed, axis=0)), len(directed))
            self.assertTrue((np.unique(np.sort(directed, axis=1), axis=0, return_counts=True)[1] == 2).all())

    def test_complete_sword_tiers(self):
        doc, raw = decode(self.source)
        for budget in BUDGETS:
            out = copy.deepcopy(doc)
            out.update(accessors=[], bufferViews=[])
            binary = bytearray()
            counts = rebuild(doc, raw, out, binary, budget, uv, split=True)
            self.assertLessEqual(sum(counts.values()), budget)
            self.assertEqual(len(counts), 16)
            for mesh in out['meshes']:
                if budget >= 20000 and mesh['name'] == 'Grip | crossing seam':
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
                if budget >= 20000 and mesh['name'] == 'Arch | recess.L':
                    source = next(m for m in doc['meshes'] if m['name'] == mesh['name'])
                    original, _, _ = mesh_data(doc, raw, source)
                    reduced, _, _ = mesh_data(out, binary, mesh)
                    # Each of the eight arches crosses this narrow axial band
                    # between the two rows of ribs. Preserve its exact profile.
                    groups, lo, hi, _ = guard_components(original, separate_collar=True)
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
                    if mesh['name'] in (BLADE, ASH):
                        self.assertGreater(np.linalg.norm(xyz.mean(1)[:, :2], axis=1).min(), .022)
                        tex = read_array(out, binary, primitive['attributes']['TEXCOORD_0'])
                        self.assertTrue((tex >= 0).all() and (tex <= 1).all())
                self.assertEqual(total, counts[mesh['name']])
                if mesh['name'].startswith('Fire | '):
                    master = next(m for m in doc['meshes'] if m['name'] == mesh['name'])
                    self.assertEqual({p['material'] for p in mesh['primitives']},
                                     {p['material'] for p in master['primitives']})

    def test_blade_seat_and_winding(self):
        doc, raw = decode(self.source)
        high = []
        for node in doc['nodes']:
            if node['name'] not in (BLADE, CINDERS, ASH):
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
