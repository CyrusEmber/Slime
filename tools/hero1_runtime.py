"""Build rigid game GLBs from Hero1 board exports. Never edit the board GLB or blend."""
import hashlib
import json
import os
import re
import struct
import tempfile
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
PARTS = {'assembly': 'assembly', 'vespers': 'parts/vespers'}
OUTPUT = Path('production/runtime/hero1')
DTYPES = {5120: 'i1', 5121: 'u1', 5122: '<i2', 5123: '<u2', 5125: '<u4', 5126: '<f4'}
WIDTH = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}

# Only known rigid pieces may share a node. Keep the first member's real name
# so the game binds it exactly like the artist's part. Unlisted nodes stay separate.
GROUPS = {
    'Torso': ('Back', 'Breast', 'Front', 'Rear', 'Left', 'Right', 'Waist', 'Hip',
              'Cuirass', 'Gorget', 'Lumbar', 'Breast | Gorget leaf', 'Filigree | Torso',
              'Filigree | Skirt', 'Pauldron', 'Filigree | Shoulder'),
    'Visor': ('Helm',),
    'Thigh': ('Cuisse', 'Filigree | Thigh'),
    'Knee': ('Knee', 'Hairline scuffs'),
    'Shin': ('Greave', 'Collar', 'Greave | engraved wear and pins'),
    'Boot': ('Boot', 'Gilt stud', 'Heel', 'Lining', 'Sabatons', 'Sole', 'Toe', 'Vine'),
    'Forearm': ('Couter', 'Elbow', 'Underlap', 'Vambrace'),
    'Hand': ('Flute', 'Metacarpal', 'Palm', 'Rivet', 'Thumb'),
}
JOINT = {stem: joint for joint, stems in GROUPS.items() for stem in stems}
POLISHED = {'Knee', 'Elbow', 'Shoulder', 'Forearm', 'Greave', 'Upper', 'Boot',
            'Hand', 'Torso', 'Skirt', 'Thigh'}
TRIM = {'Bevel', 'Burnished studs', 'Inlay', 'Rolled gold', 'Scuff', 'Line cut', 'Underplate'}


def signature(material, part):
    """Equal GLB values alone do not imply equal game roughness or weather."""
    label = material.get('name', '')
    # Blender auto-suffixes duplicate generic wear materials. The sword and
    # pendant also have names used as selectors by the attack, so retain them.
    key = re.sub(r'\.\d{3,}$', '', label) if label.startswith('H1 | ') else label
    if part == 'assembly' and label.startswith('H1 · '):
        area, _, tail = label.removeprefix('H1 · ').partition(' | ')
        region = area.split('.')[0]
        finish = tail.split('.')[0]
        if region in POLISHED:
            if finish == 'Steel':
                key = (region, finish)
            elif finish in TRIM or finish in ('Doublet', 'Cordovan', 'Fluted steel and gold'):
                key = ('shared', finish)
    return key, json.dumps({k: v for k, v in material.items() if k != 'name'}, sort_keys=True)


def motion(part, label):
    if part == 'vespers':
        # Blade strata and the fire meshes receive named overlays during Sunset.
        return None if label.startswith(('01', 'Fire | ')) else 'sword'
    if label in ('Helm.Visor', 'Helm.Coif', 'Breast.Shell'):
        return None
    if label.startswith(('L.Arm.', 'R.Arm.', 'L.Lame.', 'R.Lame.')):
        return 'Upper'
    if label.startswith(('Shin | ', 'Calf | ', 'Palm | ')):
        return 'Shin'
    if label.startswith(('L.', 'R.')):
        return 'Torso'
    segment = re.fullmatch(r'(Index|Middle|Ring|Little)\.([123])(?:\.Joint)?\.[LR]', label)
    if segment:
        return segment.group(1, 2)
    # Glove anchors, finger joints, spanning wear, garments and chain links
    # have their own names, pivots or surface indices at runtime.
    return JOINT.get(label.split('.')[0])


def decode(blob):
    magic, version, length, size, tag = struct.unpack_from('<4sIII4s', blob)
    if (magic, version, length, tag) != (b'glTF', 2, len(blob), b'JSON'):
        raise ValueError('Expected GLB 2.0')
    doc = json.loads(blob[20:20 + size])
    length, tag = struct.unpack_from('<I4s', blob, 20 + size)
    binary = memoryview(blob)[28 + size:]
    if tag != b'BIN\0' or len(binary) != length or len(doc['buffers']) != 1:
        raise ValueError('Expected a single embedded buffer')
    return doc, binary


def encode(doc, binary):
    doc['buffers'] = [{'byteLength': len(binary)}]
    text = json.dumps(doc, ensure_ascii=False, separators=(',', ':'), allow_nan=False).encode()
    text += b' ' * (-len(text) % 4)
    binary.extend(b'\0' * (-len(binary) % 4))
    return b''.join((struct.pack('<4sIII4s', b'glTF', 2, 28 + len(text) + len(binary),
                                 len(text), b'JSON'), text, struct.pack('<I4s', len(binary), b'BIN\0'), binary))


def read_array(doc, binary, index):
    acc = doc['accessors'][index]
    view = doc['bufferViews'][acc['bufferView']]
    if 'sparse' in acc or view['buffer'] != 0:
        raise ValueError('Unsupported accessor in rigid export')
    dtype = np.dtype(DTYPES[acc['componentType']])
    width = WIDTH[acc['type']]
    stride = view.get('byteStride', dtype.itemsize * width)
    start = view.get('byteOffset', 0)
    return np.ndarray((acc['count'], width), dtype, buffer=binary[start:start + view['byteLength']],
                      offset=acc.get('byteOffset', 0), strides=(stride, dtype.itemsize))


def write_array(doc, binary, values, spec, target):
    binary.extend(b'\0' * (-len(binary) % 4))
    view = dict(buffer=0, byteOffset=len(binary), byteLength=values.nbytes, target=target)
    binary.extend(values.tobytes())
    acc = dict(spec, bufferView=len(doc['bufferViews']), count=len(values))
    doc['bufferViews'].append(view)
    doc['accessors'].append(acc)
    return len(doc['accessors']) - 1


def layout(doc, primitive):
    return tuple((key, item['componentType'], item['type'], item.get('normalized', False))
                 for key, index in sorted(primitive['attributes'].items())
                 for item in [doc['accessors'][index]])


def combine(doc, raw, output, binary, primitives, material, reorder_opaque):
    layout_key = layout(doc, primitives[0])
    streams = {name: np.concatenate([read_array(doc, raw, p['attributes'][name]) for p in primitives])
               for name, *_ in layout_key}
    indices = []
    base = 0
    for p in primitives:
        count = doc['accessors'][p['attributes']['POSITION']]['count']
        idx = read_array(doc, raw, p['indices'])
        if (any(doc['accessors'][a]['count'] != count for a in p['attributes'].values())
                or idx.dtype.kind != 'u' or idx.shape[1] != 1 or len(idx) % 3 or idx.max() >= count):
            raise ValueError('Invalid triangle or mismatched vertex stream')
        indices.append(idx.astype('<u4') + base)
        base += count
    data = np.concatenate(indices)
    if reorder_opaque and len(data) >= 96:
        if __package__:
            from .hero1_meshopt import reorder
        else:
            from hero1_meshopt import reorder
        data, streams = reorder(data, streams)
    attrs = {}
    for semantic, component, shape, normalized in layout_key:
        values = streams[semantic]
        spec = dict(componentType=component, type=shape)
        if normalized:
            spec['normalized'] = True
        if semantic == 'POSITION':
            spec.update(min=values.min(axis=0).tolist(), max=values.max(axis=0).tolist())
        attrs[semantic] = write_array(output, binary, values, spec, 34962)
    component = 5123 if base <= 65535 else 5125
    data = data.astype(DTYPES[component], copy=False)
    index = write_array(output, binary, data, dict(componentType=component, type='SCALAR'), 34963)
    return dict(attributes=attrs, indices=index, material=material)


def group_key(doc, part, node, primitives):
    joint = motion(part, node['name'])
    if not joint or node.keys() - {'name', 'mesh', 'translation', 'rotation', 'scale', 'matrix'}:
        return None
    materials = [doc['materials'][p['material']] for p in primitives]
    if any(m.get('alphaMode', 'OPAQUE') != 'OPAQUE' or 'KHR_materials_transmission' in m.get('extensions', {})
           for m in materials):
        return None
    transform = {k: v for k, v in node.items() if k not in ('name', 'mesh')}
    if part == 'vespers':
        return joint, json.dumps(transform, sort_keys=True)
    if transform:
        return None
    bounds = [doc['accessors'][p['attributes']['POSITION']] for p in primitives]
    right = (min(a['min'][0] for a in bounds) + max(a['max'][0] for a in bounds)) < 0
    # Mirror Hero1._light_armor at node granularity, including restored fluting.
    lit = any(m.get('pbrMetallicRoughness', {}).get('metallicFactor', 1) > 0.5 or
              ' | Fluted steel and gold' in m.get('name', '') for m in materials)
    return joint, right if joint not in ('Torso', 'Visor') else False, lit


def closed_shell(doc, raw, part, node, primitives):
    """Accept only opaque, outward-wound closed rigid parts. Check before batching."""
    label = node['name']
    if not motion(part, label) and label != 'Breast.Shell':
        return False
    if ('matrix' in node or min(node.get('scale', [1])) <= 0 or
            node.keys() - {'name', 'mesh', 'translation', 'rotation', 'scale'}):
        return False
    vertices, triangles = [], []
    offset = 0
    for p in primitives:
        mat = doc['materials'][p['material']]
        if (mat.get('alphaMode', 'OPAQUE') != 'OPAQUE' or not mat.get('doubleSided') or
                'KHR_materials_transmission' in mat.get('extensions', {})):
            return False
        points = read_array(doc, raw, p['attributes']['POSITION'])
        faces = read_array(doc, raw, p['indices']).astype(np.int64).reshape(-1, 3)
        if not len(faces) or faces.max() >= len(points) or points.shape[1] != 3:
            return False
        vertices.append(points)
        triangles.append(faces + offset)
        offset += len(points)
    # Weld exact positions for the topology query only. Do not weld the GLB.
    xyz = np.concatenate(vertices).astype(np.float64)
    xyz[xyz == 0] = 0
    _, remap = np.unique(np.ascontiguousarray(xyz).view('V24'), return_inverse=True)
    source = np.concatenate(triangles)
    faces = remap.reshape(-1)[source]
    a = faces.ravel()
    b = faces[:, [1, 2, 0]].ravel()
    edges = (a << 32) | b
    reverse = (b << 32) | a
    order = np.argsort(edges)
    directed = edges[order]
    if ((a == b).any() or (directed[1:] == directed[:-1]).any() or
            not np.array_equal(directed, np.sort(reverse))):
        return False
    # Opposite directed edges must belong to the same shell. Resolve connected
    # components by face adjacency so shells touching at one vertex stay separate.
    adjacent = np.searchsorted(directed, reverse)
    other = order[adjacent].reshape(-1, 3) // 3
    labels = np.arange(len(faces))
    while True:
        smaller = np.minimum(labels, labels[other].min(axis=1))
        smaller = smaller[smaller]
        if np.array_equal(smaller, labels):
            break
        labels = smaller
    p, q, r = (xyz[source[:, i]] for i in range(3))
    normal = np.cross(q-p, r-p)
    if not np.all(np.any(normal != 0, axis=1)):
        return False
    volume = np.einsum('ij,ij->i', p-p[labels], normal)
    volumes = np.bincount(labels, weights=volume)
    return bool(np.all(volumes[np.unique(labels)] > 0))


def optimize(blob, part, *, separate_shoulders=False):
    doc, raw = decode(blob)
    if (part not in PARTS or len(doc['scenes']) != 1 or
            sorted(doc['scenes'][0]['nodes']) != list(range(len(doc['nodes']))) or
            any(doc.get(k) for k in ('animations', 'skins', 'images', 'textures', 'extensions'))):
        raise ValueError('Expected a flat, unskinned Hero1 board export')
    output = dict(doc, nodes=[], meshes=[], materials=[], bufferViews=[], accessors=[])
    binary = bytearray()
    # Only split a finish when it is shared by culled and two-sided surfaces.
    # Mixed batches stay two-sided to avoid new draw calls or new material slots.
    groups, two_sided, unique = {}, set(), {}
    for index in doc['scenes'][0]['nodes']:
        node = doc['nodes'][index]
        if 'mesh' not in node or any(k in node for k in ('skin', 'children', 'weights', 'extensions')):
            raise ValueError('Unexpected non-rigid node')
        mesh = doc['meshes'][node['mesh']]
        primitives = mesh['primitives']
        if mesh.keys() - {'name', 'primitives'} or any(
                p.get('mode', 4) != 4 or p.keys() - {'attributes', 'indices', 'mode', 'material'}
                for p in primitives):
            raise ValueError('Unexpected mesh or non-triangle primitive')
        group = group_key(doc, part, node, primitives)
        if separate_shoulders and part == 'assembly' and group and group[0] == 'Torso':
            # The rigid cap, its pins and its rolled edges must move together.
            if node['name'].startswith(('L.', 'R.', 'Pauldron.', 'Filigree | Shoulder.')):
                group = ('Shoulder', node['name'].startswith('R.') or node['name'].endswith('.R'), group[2])
        if not closed_shell(doc, raw, part, node, primitives):
            two_sided.update(id(p) for p in primitives)
        _, buckets = groups.setdefault(group if group else index, (node, {}))
        for i, primitive in enumerate(primitives):
            mat = signature(doc['materials'][primitive['material']], part)
            key = (mat, layout(doc, primitive)) if group else (mat, i)
            buckets.setdefault(key, []).append(primitive)
    for node, buckets in groups.values():
        output['nodes'].append(dict(node, mesh=len(output['meshes'])))
        # Keep named overlays, cloth and transparency in their submission order.
        opaque = group_key(doc, part, node, doc['meshes'][node['mesh']]['primitives']) is not None
        primitives = []
        for members in buckets.values():
            source = doc['materials'][members[0]['material']]
            material = dict(source, doubleSided=False) if not any(id(p) in two_sided for p in members) else source
            key = signature(material, part)
            if key not in unique:
                unique[key] = len(output['materials'])
                output['materials'].append(material)
            primitives.append(combine(doc, raw, output, binary, members, unique[key], opaque))
        output['meshes'].append(dict(name=node['name'], primitives=primitives))
    output['scenes'] = [dict(doc['scenes'][0], nodes=list(range(len(groups))))]
    return encode(output, binary)


def stats(doc):
    primitives = [p for node in doc['nodes'] for p in doc['meshes'][node['mesh']]['primitives']]
    return dict(meshes=len(doc['nodes']), surfaces=len(primitives), materials=len(doc['materials']),
                vertices=sum(doc['accessors'][p['attributes']['POSITION']]['count'] for p in primitives),
                triangles=sum(doc['accessors'][p['indices']]['count'] for p in primitives) // 3)


def prepare_geometry(source, part):
    # The reviewed split-collar bake consumes the original mesh order and
    # vertex streams. Batching first would merge the broken ring with the guard.
    if part == 'vespers' and any(n['name'] == 'Wheel | fractured collar'
                                 for n in decode(source)[0]['nodes']):
        return source
    return optimize(source, part)


def build(folder, part, stage, *, adopted=False):
    if adopted:
        config = json.loads((folder/'part.json').read_text(encoding='utf-8'))
        preview = config['exports']['center']
        source = (folder/'model.glb').read_bytes()
    else:
        source = (folder/'center.glb').read_bytes()
        preview = json.loads((folder/'preview.json').read_text(encoding='utf-8'))['files']['center']
    origin = hashlib.sha256(source).hexdigest()
    if origin != preview['sha256']:
        raise ValueError('Hero1 preview changed during export')
    runtime = prepare_geometry(source, part)
    before, after = stats(decode(source)[0]), stats(decode(runtime)[0])
    if (not adopted and before['meshes'] != preview['meshes']) or any(before[k] != after[k] for k in ('vertices', 'triangles')):
        raise ValueError('Geometry counts changed')
    if part == 'vespers':
        if __package__:
            from .bake_vespers import ASH, split_sword
        else:
            from bake_vespers import ASH, split_sword
        if any(n['name'] == ASH for n in decode(runtime)[0]['nodes']):
            runtime = split_sword(runtime)
            after = stats(decode(runtime)[0])
    info = dict(source_sha256=origin, sha256=hashlib.sha256(runtime).hexdigest(),
                source=before, runtime=after)
    stage.mkdir(parents=True, exist_ok=True)
    (stage/(part+'.glb')).write_bytes(runtime)
    (stage/(part+'.json')).write_text(json.dumps(info, indent=2)+'\n', encoding='utf-8')
    return info


def install(stage, root, part):
    dest = root/OUTPUT
    dest.mkdir(parents=True, exist_ok=True)
    # The index is the commit point. A reader will reject mismatched hashes
    # during the short interval between the two replacements.
    model = dest/(part+'.glb')
    backup = stage/(part+'.previous')
    if model.exists():
        model.rename(backup)
    try:
        os.replace(stage/model.name, model)
        os.replace(stage/(part+'.json'), dest/(part+'.json'))
    except Exception:
        if backup.exists():
            os.replace(backup, model)
        elif model.exists():
            model.rename(stage/model.name)
        raise


def recover(root, part, stage, blender, *, temporary=False):
    """Rebuild a local intermediate from the adopted project only."""
    import subprocess
    folder = root/'production/models/hero1'/PARTS[part]
    config = json.loads((folder/'part.json').read_text(encoding='utf8'))
    blend = folder/'model.blend'
    if not config.get('current') or not blend.exists() or not config.get('exports', {}).get('center'):
        raise ValueError(f'{part}: no adopted source. Keep the installed game GLB and restore the approved project first.')
    sha = hashlib.sha256(blend.read_bytes()).hexdigest()
    if config.get('blend_sha256') != sha:
        raise ValueError(f'{part}: adopted Blender digest mismatch')
    target = folder/'model.glb'
    expected = config['exports']['center']['sha256']
    if target.exists():
        if hashlib.sha256(target.read_bytes()).hexdigest() != expected:
            raise ValueError(f'{part}: existing intermediate changed')
        return target
    job = dict(source=blend.relative_to(root).as_posix(), sha256=sha, profile=config['preview'],
               out=str(stage/part), require_packed=True)
    jobs = stage/'jobs.json'
    jobs.write_text(json.dumps([job]), encoding='utf8')
    subprocess.run([blender,'-b','--factory-startup','--disable-autoexec','--python-exit-code','1',
                    '-P',str(root/'tools/model_preview_blender.py'),'--',str(jobs)],cwd=root,check=True,
                   creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0))
    fresh = stage/part/'center.glb'
    if hashlib.sha256(blend.read_bytes()).hexdigest()!=sha or hashlib.sha256(fresh.read_bytes()).hexdigest()!=expected:
        raise ValueError(f'{part}: source or export changed. Check Blender version and adopted profile.')
    if temporary:
        return fresh
    fresh.rename(target)
    return target


def assembly_test_source():
    """Supply an isolated fixture for explicit geometry checks on fresh clones."""
    if __package__:
        from .model_storage import blender_executable
    else:
        from model_storage import blender_executable
    with tempfile.TemporaryDirectory(dir=ROOT/'temp') as name:
        path = recover(ROOT, 'assembly', Path(name), blender_executable(), temporary=True)
        return path.read_bytes()


def main():
    import argparse
    from model_storage import blender_executable
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--part', choices=PARTS, required=True)
    parser.add_argument('--blender',default='blender')
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(dir=ROOT/'temp') as name:
        stage = Path(name)
        recover(ROOT,args.part,stage,blender_executable(args.blender))
        folder = ROOT/'production/models/hero1'/PARTS[args.part]
        info = build(folder,args.part,stage,adopted=True)
        installed = json.loads((ROOT/OUTPUT/(args.part+'.json')).read_text(encoding='utf8'))
        if info['sha256'] != installed['sha256']:
            raise ValueError('Rebuild differs from installed release. Use explicit adoption to change it.')
        install(stage,ROOT,args.part)
        print(args.part,info['runtime'])


if __name__ == '__main__':
    main()
