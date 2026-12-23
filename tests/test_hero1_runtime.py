"""Lossless Hero1 game exports and integration with the board transaction."""
import hashlib
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import numpy as np

from tools import hero1_ao, hero1_runtime as runtime, model_storage as storage
from tools.model_catalog import read, write
from tools.model_records import digest


def fixture(count=3):
    doc = dict(asset={'version': '2.0'}, scenes=[{'nodes': [0, 1]}], nodes=[], meshes=[],
               materials=[], accessors=[], bufferViews=[])
    data = bytearray()
    for i, (label, area) in enumerate([('Breast.Edge', 'Torso'), ('Back.Edge', 'Skirt')]):
        doc['nodes'].append(dict(name=label, mesh=i))
        doc['materials'].append(dict(name=f'H1 · {area} | Rolled gold.001'))
        attributes = {}
        for semantic, width in [('POSITION', 3), ('NORMAL', 3), ('TANGENT', 4),
                                ('TEXCOORD_0', 2), ('TEXCOORD_1', 2)]:
            values = np.arange(count*width, dtype='<f4').reshape(count, width) + i + len(attributes)
            spec = dict(type=f'VEC{width}', componentType=5126)
            if semantic == 'POSITION':
                spec.update(min=values[0].tolist(), max=values[-1].tolist())
            attributes[semantic] = runtime.write_array(doc, data, values, spec, 34962)
        indices = runtime.write_array(doc, data, np.array([0, 1, count-1], dtype='<u2'),
                                      dict(type='SCALAR', componentType=5123), 34963)
        doc['meshes'].append(dict(primitives=[dict(attributes=attributes, indices=indices, material=i)]))
    return doc, data


class Hero1RuntimeTest(unittest.TestCase):
    def test_shoulder_trial_separates_caps_and_keeps_lower_lames_on_arm(self):
        doc, raw = fixture()
        doc['nodes'][1]['name'] = 'L.Pauldron.Pin'
        source = runtime.encode(doc, raw)
        self.assertEqual(len(runtime.decode(runtime.optimize(source, 'assembly'))[0]['nodes']), 1)
        trial = runtime.optimize(source, 'assembly', separate_shoulders=True)
        self.assertEqual([n['name'] for n in runtime.decode(trial)[0]['nodes']], ['Breast.Edge', 'L.Pauldron.Pin'])
        for name in ('Pauldron.R', 'L.Pauldron.Pin', 'Filigree | Shoulder.L', '10 | Pauldrons | Rubs and nicks'):
            self.assertEqual(hero1_ao.group(name, True), 'pauldrons')
        self.assertEqual(hero1_ao.group('R.Lame.0', True), 'upper_arm')
        self.assertEqual(hero1_ao.group('Breast.Shell', True), 'body')

    def test_armor_ao_keeps_geometry_and_ignores_cloth(self):
        doc, binary = fixture()
        doc['nodes'][1]['name'] = 'Hood'
        for mesh in doc['meshes']:
            p = mesh['primitives'][0]
            p['attributes']['NORMAL'] = runtime.write_array(
                doc, binary, np.tile(np.array([0, 1, 0], 'f'), (3, 1)),
                dict(componentType=5126, type='VEC3'), 34962)
        source = runtime.encode(doc, binary)
        original, raw = runtime.decode(source)
        baked = hero1_ao.bake(source, lambda *_: np.array([0., .5, 1.]))
        result, data = runtime.decode(baked)
        self.assertEqual(result['asset']['extras']['hero1_ao'], hashlib.sha256(source).hexdigest())
        self.assertEqual(data[:len(raw)], raw)
        self.assertEqual(result['materials'], original['materials'])
        self.assertEqual(result['meshes'][1], original['meshes'][1])
        attr = result['meshes'][0]['primitives'][0]['attributes']
        rgba = runtime.read_array(result, data, attr['COLOR_0'])
        self.assertTrue((rgba[:, :3] == 255).all())
        np.testing.assert_array_equal(rgba[:, 3], [0, 128, 255])
        with self.assertRaisesRegex(ValueError, 'unpainted'):
            hero1_ao.bake(baked, None)

    def check_streams(self, part, source, result):
        # Compare every source vertex including unreferenced seam vertices.
        # Decode each output surface in its intended motion/material bucket.
        doc, raw = runtime.decode(source)
        out, binary = runtime.decode(result)
        groups, protected = {}, set()
        for idx in doc['scenes'][0]['nodes']:
            node = doc['nodes'][idx]
            primitives = doc['meshes'][node['mesh']]['primitives']
            joint = runtime.group_key(doc, part, node, primitives)
            if not runtime.closed_shell(doc, raw, part, node, primitives):
                protected.update(id(p) for p in primitives)
            _, buckets = groups.setdefault(joint or idx, (node, {}))
            for i, p in enumerate(primitives):
                finish = runtime.signature(doc['materials'][p['material']], part)
                key = (finish, runtime.layout(doc, p), None if joint else i)
                buckets.setdefault(key, []).append(p)
        self.assertEqual(out['scenes'][0]['nodes'], list(range(len(groups))))
        self.assertEqual(len(out['nodes']), len(groups))
        for i, (node, buckets) in enumerate(groups.values()):
            self.assertEqual(out['nodes'][i], dict(node, mesh=i))
            surfaces = out['meshes'][i]['primitives']
            self.assertEqual(len(surfaces), len(buckets))
            for p, ((finish, layout, _), members) in zip(surfaces, buckets.items()):
                if not any(id(member) in protected for member in members):
                    original = doc['materials'][members[0]['material']]
                    finish = runtime.signature(dict(original, doubleSided=False), part)
                self.assertEqual(runtime.signature(out['materials'][p['material']], part), finish)
                self.assertEqual(runtime.layout(out, p), layout)
                indices = runtime.read_array(out, binary, p['indices'])
                streams = {k: runtime.read_array(out, binary, a) for k, a in p['attributes'].items()}
                expected = {k: [] for k in streams}
                triangles = []
                base = 0
                for member in members:
                    triangles.append(runtime.read_array(doc, raw, member['indices']).astype('<u4') + base)
                    for k, a in member['attributes'].items():
                        expected[k].append(runtime.read_array(doc, raw, a))
                    base += len(expected['POSITION'][-1])
                self.assertEqual(base, len(streams['POSITION']))
                self.assertEqual(sum(map(len, triangles)), len(indices))
                self.assertLess(int(indices.max()), base)
                # Compare all attributes as a single byte record per vertex. A
                # permutation may move a seam, but cannot swap its UV independently.
                def records(arrays):
                    data = np.hstack([arrays[k].copy().view('u1') for k in sorted(arrays)])
                    return data.view(f'V{data.shape[1]}').ravel()

                before = records({k: np.concatenate(v) for k, v in expected.items()})
                after = records(streams)
                if np.array_equal(before, after) and np.array_equal(np.concatenate(triangles), indices):
                    continue
                _, ranks = np.unique(np.concatenate([before, after]), return_inverse=True)
                old, new = ranks.reshape(2, base)
                self.assertTrue(np.array_equal(np.bincount(old), np.bincount(new)), node['name'])

                def oriented(order, faces):
                    corners = order[faces.ravel()].astype('<u4').reshape(-1, 3)
                    return np.sort(corners.view('V12').ravel())

                self.assertTrue(np.array_equal(oriented(old, np.concatenate(triangles)),
                                               oriented(new, indices)), node['name'])

    def test_shipped_glbs(self):
        for part, location in runtime.PARTS.items():
            with self.subTest(part=part):
                folder = runtime.ROOT/'production/models/hero1'/location/'latest'
                dest = runtime.ROOT/runtime.OUTPUT
                info = read(dest/(part+'.json'))
                result = (dest/(part+'.glb')).read_bytes()
                self.assertEqual(info['sha256'],hashlib.sha256(result).hexdigest())
                self.assertEqual(info['runtime'],runtime.stats(runtime.decode(result)[0]))
                self.assertLess(info['runtime']['surfaces'],info['source']['surfaces'])
                candidates = [folder.parent/'model.glb', folder/'center.glb']
                matching = [p for p in candidates if p.is_file() and digest(p)==info['source_sha256']]
                if not matching:
                    continue
                source = matching[0].read_bytes()
                for key, data in [('source', source), ('runtime', result)]:
                    self.assertEqual(info[key], runtime.stats(runtime.decode(data)[0]))
                    self.assertEqual(info['source_sha256' if key == 'source' else 'sha256'],
                                     hashlib.sha256(data).hexdigest())
                self.assertLess(info['runtime']['surfaces'], info['source']['surfaces'])
                if part == 'vespers' and runtime.decode(result)[0].get('images'):
                    from tools.bake_vespers import split_sword
                    batched = runtime.optimize(source, part)
                    self.check_streams(part, source, batched)
                    prepared = runtime.prepare_geometry(source, part)
                    self.assertEqual(hashlib.sha256(split_sword(prepared)).hexdigest(), info['sha256'])
                else:
                    self.check_streams(part, source, result)

    def test_uvs_tangents_and_index_promotion(self):
        source = runtime.encode(*fixture(32769))
        result = runtime.optimize(source, 'assembly')
        doc, _ = runtime.decode(result)
        self.assertEqual(len(doc['materials']), 1)
        self.assertEqual(len(doc['meshes']), 1)
        p = doc['meshes'][0]['primitives'][0]
        self.assertEqual(doc['accessors'][p['indices']]['componentType'], 5125)
        self.check_streams('assembly', source, result)

    def test_reorder_with_uv_seams_and_unreferenced_vertices(self):
        doc, data = fixture(121)
        for mesh in doc['meshes']:
            faces = np.arange(120, dtype='<u2').reshape(-1, 3)[::-1].copy()
            mesh['primitives'][0]['indices'] = runtime.write_array(
                doc, data, faces.ravel(), dict(type='SCALAR', componentType=5123), 34963)
        source = runtime.encode(doc, data)
        result = runtime.optimize(source, 'assembly')
        self.check_streams('assembly', source, result)
        doc, raw = runtime.decode(result)
        attrs = doc['meshes'][0]['primitives'][0]['attributes']
        self.assertEqual(len(runtime.read_array(doc, raw, attrs['POSITION'])), 242)
        # First-use remap must leave both unused vertices at the end.
        self.assertEqual(runtime.read_array(doc, raw, attrs['POSITION'])[-2:, 0].tolist(), [360, 361])

    def test_closed_shell_checks_each_component_and_winding(self):
        doc, data = fixture()
        for mat in doc['materials']:
            mat['doubleSided'] = True
        verts = np.array([[0,0,0], [1,0,0], [0,1,0], [0,0,1]], dtype='<f4')
        faces = np.array([[0,2,1], [0,1,3], [0,3,2], [1,2,3]], dtype='<u2')

        def shell(i, triangles):
            xyz = np.vstack([verts, verts + 2])[triangles.ravel()]
            # Independent seam vertices must still close by position.
            pos = runtime.write_array(doc, data, xyz, dict(componentType=5126, type='VEC3',
                min=xyz.min(axis=0).tolist(), max=xyz.max(axis=0).tolist()), 34962)
            idx = runtime.write_array(doc, data, np.arange(len(xyz), dtype='<u2'),
                                      dict(componentType=5123, type='SCALAR'), 34963)
            ps = [dict(indices=idx, attributes={'POSITION': pos}, material=i)]
            doc['meshes'][i]['primitives'] = ps
            return runtime.closed_shell(doc, data, 'assembly', doc['nodes'][i], ps)

        self.assertFalse(shell(0, faces[:-1]))
        self.assertFalse(shell(0, faces[:, ::-1]))
        self.assertFalse(shell(0, np.vstack([faces, faces[0]])))
        self.assertFalse(shell(0, np.vstack([faces, faces[:, ::-1]+4])))
        self.assertTrue(shell(0, np.vstack([faces, faces+4])))
        doc['nodes'][0]['scale'] = [-1, 1, 1]
        self.assertFalse(shell(0, faces))
        del doc['nodes'][0]['scale']
        self.assertTrue(shell(0, faces))
        self.assertTrue(shell(1, faces))
        out, _ = runtime.decode(runtime.optimize(runtime.encode(doc, data), 'assembly'))
        self.assertFalse(out['materials'][0]['doubleSided'])
        self.assertFalse(shell(1, faces[1:]))
        out, _ = runtime.decode(runtime.optimize(runtime.encode(doc, data), 'assembly'))
        self.assertTrue(out['materials'][0]['doubleSided'])
        self.assertEqual(runtime.stats(out)['surfaces'], 1)

    def test_runtime_boundaries(self):
        for key in ['Helm.Coif', 'Helm.Visor', 'Breast.Shell', 'Glove.L', 'Hood', 'Chain | 01',
                    '11 | Upper arms | Rubs and nicks', 'Cape | Ashen Pilgrim', 'Unknown']:
            self.assertIsNone(runtime.motion('assembly', key))
        for key in ['Fire | rising', '01 | steel']:
            self.assertIsNone(runtime.motion('vespers', key))
        for first, second in [('L.Arm.Band', 'L.Mantle'), ('Index.1.L', 'Index.2.L'),
                              ('Thumb.L', 'Vambrace.L')]:
            self.assertNotEqual(runtime.motion('assembly', first), runtime.motion('assembly', second))
        for mode in ['sides', 'transform', 'alpha', 'layout', 'roughness', 'steel']:
            with self.subTest(mode=mode):
                doc, data = fixture()
                if mode == 'sides':
                    for n in doc['nodes']:
                        n['name'] = 'Knee.' + str(n['mesh'])
                    acc = doc['accessors'][doc['meshes'][1]['primitives'][0]['attributes']['POSITION']]
                    acc['min'][0], acc['max'][0] = -7, -1
                elif mode == 'transform':
                    doc['nodes'][1]['translation'] = [1, 0, 0]
                elif mode == 'alpha':
                    doc['materials'][1]['alphaMode'] = 'BLEND'
                elif mode == 'layout':
                    del doc['meshes'][1]['primitives'][0]['attributes']['TEXCOORD_1']
                elif mode == 'roughness':
                    doc['materials'][1]['pbrMetallicRoughness'] = {'roughnessFactor': 0.5}
                else:
                    for m in doc['materials']:
                        m['name'] = m['name'].replace('Rolled gold', 'Steel')
                output, _ = runtime.decode(runtime.optimize(runtime.encode(doc, data), 'assembly'))
                self.assertEqual(runtime.stats(output)['surfaces'], 2)
                if mode in ('sides', 'transform', 'alpha'):
                    self.assertEqual(len(output['nodes']), 2)
                if mode in ('roughness', 'steel', 'alpha'):
                    self.assertEqual(len(output['materials']), 2)

    def test_adoption_export_and_rollback(self):
        with tempfile.TemporaryDirectory(dir=runtime.ROOT/'temp') as temp:
            root = Path(temp)
            (root/'temp').mkdir()
            for part in runtime.PARTS:
                home, store = storage.paths(root, 'hero1', part)
                home.mkdir(parents=True)
                model = root/runtime.OUTPUT/(part+'.glb')
                for version, size in [('v1', 3), ('v2', 6)]:
                    with storage.transaction(root, home) as scratch:
                        snap = scratch/'snapshot'
                        snap.mkdir()
                        source = runtime.encode(*fixture(size))
                        (snap/'center.glb').write_bytes(source)
                        (snap/'model.blend').write_bytes(version.encode())
                        sha = digest(snap/'model.blend')
                        profile = dict(frame='test',objects=dict(center={}))
                        write(snap/'preview.json',dict(sha256=sha,profile=profile,files=dict(center=dict(
                            sha256=digest(snap/'center.glb'),file='center.glb',meshes=2))))
                        data = dict(model='hero1',part=part,inputs=dict(blend_sha256=sha,preview=profile))
                        write(scratch/'history/version.json',data)
                        if version=='v1':
                            write(home/'part.json',{})
                        old = model.read_bytes() if model.exists() else None
                        storage.install(scratch,home,store,version,root=root)
                        self.assertEqual(model.read_bytes() if model.exists() else None,old)
                    def adopt():
                        with storage.transaction(root,home) as scratch:
                            storage.promote(root,scratch,home,store,read(home/'part.json'),version,data)
                    if version=='v2':
                        with patch.object(runtime,'install',side_effect=OSError('busy')):
                            with self.assertRaises(OSError):
                                adopt()
                        self.assertEqual(model.read_bytes(),old)
                        self.assertEqual(read(home/'part.json')['current'],'v1')
                        self.assertEqual((home/'model.blend').read_bytes(),b'v1')
                    adopt()
                    self.assertEqual(model.read_bytes(),runtime.optimize(source,part))
                    self.assertEqual(read(model.with_suffix('.json'))['sha256'],digest(model))
