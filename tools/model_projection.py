"""Orthographic source projections with per-pixel surface provenance."""
import json

import numpy as np
from PIL import Image, ImageDraw

if __package__:
    from .model_body import key, anchor
    from .model_records import digest
    from .model_spatial import write_record
else:
    from model_body import key, anchor
    from model_records import digest
    from model_spatial import write_record


VIEWS = {'front': ([1, 0, 0], [0, 1, 0]), 'left': ([0, 1, 0], [-1, 0, 0]),
         'back': ([-1, 0, 0], [0, -1, 0]), 'right': ([0, -1, 0], [1, 0, 0])}


def camera(model, view):
    horizontal, ray = VIEWS[view]
    center, extent = ([120, 18, 325], 480) if model == 'ashen_dawn' else ([115, 1, 250], 520)
    return dict(view=view, axes=[horizontal, [0, 0, -1], ray], center_mm=center, scale_mm=extent,
                size=[480, 960], crop=[0, 0, 480, 960], pose='source_rest', lighting='normal_preview')


def project(points, profile):
    coords = (points - np.array(profile['center_mm'])) @ np.array(profile['axes']).T
    size = np.array(profile['size'])
    coords[..., :2] = coords[..., :2] * size[1] / profile['scale_mm'] + size/2
    return coords


def rasterize(surfaces, profile):
    width, height = profile['size']
    depth = np.full(width*height, np.inf)
    normals = np.zeros((width*height, 3), np.float32)
    source = np.full((width*height, 3), -1, np.int32)
    for surface in surfaces:
        screen = project(surface.points, profile)
        for start in range(0, len(surface.faces), 4096):
            faces = surface.faces[start:start+4096]
            tri = screen[faces]
            lo = np.maximum(np.ceil(tri[:, :, :2].min(1)-.5).astype(int), 0)
            hi = np.minimum(np.floor(tri[:, :, :2].max(1)-.5).astype(int)+1, [width, height])
            sizes = np.maximum(hi-lo, 0)
            counts = sizes.prod(1)
            if not counts.any():
                continue
            ends = counts.cumsum()
            for begin in range(0, ends[-1], 200000):
                offsets = np.arange(begin, min(begin+200000, ends[-1]))
                ids = ends.searchsorted(offsets, side='right')
                local = offsets - (ends-counts)[ids]
                x = lo[ids, 0] + local % sizes[ids, 0]
                y = lo[ids, 1] + local // sizes[ids, 0]
                a, b, c = tri[ids].transpose(1, 0, 2)
                u, v = b-a, c-a
                dx, dy = x+.5-a[:, 0], y+.5-a[:, 1]
                det = u[:, 0]*v[:, 1] - u[:, 1]*v[:, 0]
                with np.errstate(divide='ignore', invalid='ignore'):
                    s = (dx*v[:, 1]-dy*v[:, 0])/det
                    t = (dy*u[:, 0]-dx*u[:, 1])/det
                    inside = (s >= 0) & (t >= 0) & (s+t <= 1)
                if not inside.any():
                    continue
                pixel = (y*width+x)[inside]
                z = a[inside, 2] + s[inside]*u[inside, 2] + t[inside]*v[inside, 2]
                closer = z < depth[pixel]
                np.minimum.at(depth, pixel, z)
                keep = closer & (z == depth[pixel])
                hit, face = pixel[keep], ids[inside][keep]
                source[hit, 0], source[hit, 1], source[hit, 2] = surface.node, surface.primitive, start+face
                p, q, r = surface.points[faces[face]].transpose(1, 0, 2)
                n = np.cross(q-p, r-p)
                normals[hit] = n / np.linalg.norm(n, axis=1, keepdims=True)
    shape = (height, width)
    return depth.reshape(shape), normals.reshape(*shape, 3), source.reshape(*shape, 3)


def hero_previews(folder, report, surfaces):
    """Whole source views at two pixels per mm for the legacy review crops."""
    dest = folder / 'review'
    dest.mkdir(exist_ok=True)
    files = {}
    for view, (horizontal, ray) in VIEWS.items():
        profile = dict(axes=[horizontal, [0, 0, -1], ray], center_mm=[0, 0, 570],
                       size=[1440, 2400], scale_mm=1200)
        depth, normals, _ = rasterize(surfaces, profile)
        light = np.array([-.4, -.6, -.7]) @ np.array(profile['axes'])
        gray = 100 + 130*np.clip(normals @ light, 0, 1)
        gray[~np.isfinite(depth)] = 247
        path = dest / (view+'.png')
        Image.fromarray(gray.astype('uint8')).save(path)
        files[view] = digest(path)
    write_record(dest / 'views.json', dict(source=report['inputs']['source'], files=files))


def projection(folder, report, record, surfaces, view):
    model = report['model']
    profile = camera(model, view)
    dawn = model == 'ashen_dawn'
    selected = next(n['node'] for n in report['nodes'] if n['name'] == 'tripo_part_1') if dawn else None
    inputs = dict(geometry=report['id'], camera=profile, node=selected, projection=1)
    dest = folder / 'projections' / key(inputs)
    metadata = dest / 'projection.json'
    if metadata.exists():
        result = json.loads(metadata.read_text(encoding='utf-8'))
        if result['inputs'] != inputs or any(digest(dest / name) != sha for name, sha in result['files'].items()):
            raise ValueError(f'Stale projection: {metadata}')
    else:
        dest.mkdir(parents=True, exist_ok=True)
        depth, normals, source = rasterize(surfaces, profile)
        visible = np.isfinite(depth)
        mask = source[:, :, 0] == selected if dawn else visible.copy()
        if not dawn:
            rows, cols = np.indices(mask.shape)
            if view in ('front', 'back'):
                mask &= (115 + (cols+.5-240)*520/960 * (1 if view == 'front' else -1)) > 4
            else:
                mask &= depth < 111 if view == 'left' else depth > -111
            mask &= (250 - (rows+.5-480)*520/960) < 420
        Image.fromarray(visible).save(dest / 'silhouette.png')
        Image.fromarray(mask).save(dest / 'part.png')
        Image.fromarray(np.uint16(source[:, :, 0]+1)).save(dest / 'nodes.png')
        Image.fromarray(np.uint8(np.clip(127.5*(1+normals), 0, 255)*visible[..., None])).save(dest / 'normal.png')
        low, high = depth[visible].min(), depth[visible].max()
        shade = np.zeros(depth.shape, np.uint8)
        shade[visible] = 255 - (depth[visible]-low)*210/max(high-low, 1e-6)
        Image.fromarray(shade).save(dest / 'depth.png')
        np.savez_compressed(dest / 'surface.npz', depth_mm=depth.astype('f4'), source=source, normals=normals)
        light = np.array([-.4, -.6, -.7]) @ np.array(profile['axes'])
        gray = 100 + 130*np.clip(normals @ light, 0, 1)
        rgb = np.full((*visible.shape, 3), [247, 245, 245], dtype='uint8')
        rgb[visible] = [220, 218, 215]
        rgb[mask] = gray[mask, None]
        Image.fromarray(rgb).save(dest / 'source.png')
        files = {p.name: digest(p) for p in dest.iterdir() if p.is_file()}
        result = dict(id=key(inputs), inputs=inputs, files=files, depth_range_mm=[float(low), float(high)],
                      membership='leg mesh, visible only' if dawn else 'estimated left leg region, single mesh',
                      source_channels=['node', 'primitive', 'triangle'], depth='signed along camera ray from center')
        write_record(metadata, result)
    landmarks = {j: anchor(record, j) for j in ('knee_l', 'ankle_l')}
    name = 'landmarks_' + key(landmarks)
    if not (dest / (name+'.json')).exists():
        image = Image.open(dest / 'source.png').convert('RGB')
        draw = ImageDraw.Draw(image)
        for label, joint in landmarks.items():
            x, y, depth = project(np.array(joint['center_mm']), profile)
            joint['projected'] = [float(x), float(y), float(depth)]
            draw.ellipse((x-6, y-6, x+6, y+6), outline='#bc3e12', width=3)
            draw.text((x+10, y), label+' '+joint['state'], fill='#9a2b12')
        image.save(dest / (name+'.png'))
        write_record(dest / (name+'.json'), landmarks)
    return dict(id=result['id'], path=metadata.relative_to(folder).as_posix(), landmarks=name+'.json')
