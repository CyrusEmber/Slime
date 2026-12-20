"""Pinned review layers shared by the board and CLI."""
from dataclasses import asdict, replace
from io import BytesIO

import numpy as np
from PIL import Image, ImageChops, ImageFilter, ImageOps

if __package__:
    from .model_context import art_design, assembly_record, assembly_records, resolve, references, read, context, unit
    from .model_context import section_profile, source_evidence
    from .model_records import PRODUCTION, local, digest, identifier, rank
    from .model_body import key
else:
    from model_context import art_design, assembly_record, assembly_records, resolve, references, read, context, unit
    from model_context import section_profile, source_evidence
    from model_records import PRODUCTION, local, digest, identifier, rank
    from model_body import key


PAPER = '#f7f5f5'
MODES = ('pair', 'overlay', 'split', 'diff', 'three', 'contour')


def capture_key(camera):
    profile = asdict(camera)
    profile.pop('id')
    return key(profile)


def camera_limits(first, second):
    limits = [field for field in ('pose', 'transform', 'scale_mm', 'crop', 'lighting')
              if first[field] != second[field]]
    a, b = first['settings'], second['settings']
    for field in sorted((a.keys() | b.keys()) - {'composition', 'snapshot'}):
        if a.get(field) != b.get(field):
            limits.append(field)
    return limits


def calibrated(profile, size):
    settings = profile['settings']
    axes = np.asarray(profile['transform'], dtype=float)
    center = np.asarray(settings.get('center_mm'), dtype=float)
    return (settings.get('size') == list(size) and profile['crop'] == [0, 0, *size]
            and bool(profile['pose'] and profile['lighting'])
            and np.isfinite(profile['scale_mm']) and profile['scale_mm'] > 0
            and center.shape == (3,) and np.isfinite(center).all()
            and axes.shape == (3, 3) and np.allclose(axes @ axes.T, np.eye(3)))


def render_for_view(revision, view, match=None):
    candidates = [(media, camera) for camera in revision.cameras if camera.view.lower() == view
                  for media in revision.media if media.camera == camera.id and media.role in ('render', 'recapture')]
    if match:
        matched = [pair for pair in candidates if not camera_limits(asdict(pair[1]), match)]
        if len(matched) == 1:
            return matched[0]
    originals = [pair for pair in candidates if pair[0].role == 'render']
    if len(originals) != 1:
        raise ValueError(f'Missing or ambiguous render: {revision.id}/{view}')
    return originals[0]


def paired_layers(root, first, second, view):
    older, newer = sorted((first, second), key=lambda r: rank(r.version))
    current = layer(root, newer, view, newer.version)
    folder = newer.directory(root)
    index = local(folder, 'recaptures.json')
    record = read(index) if index.is_file() else newer.inputs.get('recaptures',{})
    entry = record.get('views', {}).get(view)
    if (entry and record['subject'] == older.id and record['host'] == newer.id
            and older.baseline == newer.baseline
            and record['hashes'][newer.id] == current['camera']['settings'].get('composition')
            and all(c.settings.get('composition') == record['hashes'][older.id] for c in older.cameras)
            and entry['camera'] == key(current['camera'])):
        path = local(folder, entry['path'])
        if not path.is_file() or digest(path) != entry['sha256']:
            original = layer(root, older, view, older.version)
            original['warning'] = 'Stale recapture'
            return (original, current) if first is older else (current, original)
        camera = render_for_view(newer, view)[1]
        settings = dict(camera.settings, composition=key(record['hashes']))
        profile = replace(camera, settings=settings)
        profile = replace(profile, id='c_'+capture_key(profile))
        previous = dict(id=older.id, role='render', media='recapture_'+view, host=newer.id,
                        sha256=entry['sha256'], camera=asdict(profile), capture=capture_key(profile),
                        design=older.design, baseline=older.baseline, path=path)
    else:
        render = render_for_view(older, view, current['camera'])
        previous = layer(root, older, view, older.version, render)
    return (previous, current) if first is older else (current, previous)


def layer(root, revision, view, selector, render=None):
    base = local(root, PRODUCTION / revision.model / 'spatial' / revision.baseline)
    if selector == 'ref':
        row = references(root, revision).get(view)
        if not row and revision.part == 'assembly':
            # Numbered assemblies can use a complete drawing directly, without
            # the per-part registration needed for a cropped armor detail.
            profile = read(local(root, unit(revision.model, revision.part) / 'part.json'))
            ref = profile.get('references', {}).get(view.title())
            if ref and not ref.get('crop') and profile.get('design') == art_design(revision):
                path = local(root, ref['path'])
                if digest(path) != ref['sha256']:
                    raise ValueError(f'Stale assembly reference: {view}')
                return dict(id=ref['sha256'], design=art_design(revision), role='ref',
                            quality='master', mirrored=False, visibility='visible', path=path)
        if not row or row['visibility'] not in ('visible', 'partial', 'occluded'):
            raise ValueError(f'Unavailable reference: {art_design(revision)}/{view}')
        return dict(id=row['id'], design=row['design'], role='ref', quality=row['quality'],
                    transform=row['transform'], crop=row['crop'], mirrored=row['mirrored'], visibility=row['visibility'],
                    path=local(root, row['directory'] + '/registered.png'), mask=local(root, row['directory'] + '/mask.png'))
    if selector == 'glb':
        source_evidence(root, revision)
        entry = revision.inputs.get('projections', {}).get(view)
        if not entry:
            raise ValueError(f'Unavailable projection: {view}')
        path = local(base, entry['path'])
        data = read(path)
        profile = data['inputs']['camera']
        if (data['inputs']['geometry'] != revision.baseline or key(data['inputs']) != entry['id']
                or profile['view'] != view or any(digest(local(path.parent, f)) != data['files'][f]
                                                for f in ('source.png', 'part.png'))):
            raise ValueError('Stale source projection')
        return dict(id=entry['id'], role='glb', quality=data['membership'], camera=profile,
                    path=path.parent / 'source.png', mask=path.parent / 'part.png')
    media, camera = render or render_for_view(revision, view)
    return dict(id=revision.id, role='render', media=media.id, sha256=media.sha256,
                camera=asdict(camera), capture=capture_key(camera),
                design=revision.design, baseline=revision.baseline, path=local(revision.directory(root), media.path))


def flatten(item):
    with Image.open(item['path']) as source:
        rgba = source.convert('RGBA')
        image = Image.new('RGB', source.size, PAPER)
        image.paste(rgba, mask=rgba.getchannel('A'))
        mask = rgba.getchannel('A') if 'A' in source.getbands() else None
    if 'mask' in item:
        with Image.open(item['mask']) as file:
            mask = file.convert('L')
    return image, mask


def compose(images, mode, opacity, masks):
    if mode not in MODES or not 0 <= opacity <= 1:
        raise ValueError('Invalid mode or opacity')
    a, b = images[-2:]
    w, h = b.size
    if mode in ('pair', 'three'):
        result = Image.new('RGB', (w*len(images), h), PAPER)
        for index, image in enumerate(images):
            result.paste(ImageOps.pad(image, b.size, color=PAPER), (index*w, 0))
        return result
    a = ImageOps.pad(a, b.size, color=PAPER)
    if mode == 'overlay':
        return Image.blend(a, b, opacity)
    if mode == 'diff':
        return ImageChops.difference(a, b)
    if mode == 'split':
        cut = round(w*opacity)
        a.paste(b.crop((cut, 0, w, h)), (cut, 0))
        return a
    if any(mask is None for mask in masks):
        raise ValueError('Missing contour mask')
    result = Image.blend(a, b, .5)
    for mask, color in zip(masks, ('#bd4520', '#087f99')):
        mask = ImageOps.pad(mask, b.size, color=0)
        edge = ImageChops.subtract(mask.filter(ImageFilter.MaxFilter(3)), mask.filter(ImageFilter.MinFilter(3)))
        result.paste(color, (0, 0, w, h), edge)
    return result


def crop_panels(image, count, crop):
    if crop is None:
        return image
    x, y, w, h = crop
    width = image.width // count
    if min(x, y) < 0 or min(w, h) < 1 or x+w > width or y+h > image.height:
        raise ValueError(f'Crop outside {width}x{image.height} panel')
    result = Image.new('RGB', (count*w, h))
    for i in range(count):
        left = i*width+x
        result.paste(image.crop((left, y, left+w, y+h)), (i*w, 0))
    return result


def pair_files(a, b, output, crop=None):
    if output.suffix.lower() != '.png':
        raise ValueError('Choose a new PNG output')
    cameras = [path.parent / 'camera.json' for path in (a, b)]
    if all(path.is_file() for path in cameras) and read(cameras[0]) != read(cameras[1]):
        raise ValueError('Different camera profiles')
    images = [flatten(dict(path=path))[0] for path in (a, b)]
    if images[0].size != images[1].size:
        raise ValueError('Different screenshot sizes')
    result = crop_panels(compose(images, 'pair', .5, ()), 2, crop)
    with output.open('xb') as stream:
        result.save(stream, 'PNG')


def spatial_metrics(root, revision, view):
    result = {}
    sections = revision.inputs.get('sections', {}).get('world')
    entry = revision.inputs.get('projections', {}).get(view)
    if not sections and not entry:
        return result
    if missing := source_evidence(root, revision):
        result['warnings'] = ['缺少原始模型 ' + missing]
    if sections:
        path, data = section_profile(root, revision, sections)
        if data is None:
            result.setdefault('warnings', []).append('缺少截面数据 ' + path.relative_to(root).as_posix())
        else:
            valid = [r for r in data['rows'] if r['selected'] is not None]
            if valid:
                result['source_sections'] = dict(count=len(valid), unavailable=sections['unavailable'],
                    samples=[dict(z_mm=r['offset_mm'], **r['components'][r['selected']]['metrics'])
                             for r in valid[::max(1, len(valid)//4)]])
    if not entry:
        return result
    base = local(root, PRODUCTION / revision.model / 'spatial' / revision.baseline)
    path = local(base, entry['path'])
    surface = local(path.parent, 'surface.npz')
    if not path.is_file():
        result.setdefault('warnings', []).append('缺少投影数据 ' + path.relative_to(root).as_posix())
        return result
    record = read(path)
    if (record['inputs']['geometry'] != revision.baseline or key(record['inputs']) != entry['id']
            or record['inputs']['camera']['view'] != view):
        raise ValueError(f'Stale projection: {path}')
    if not surface.is_file():
        result.setdefault('warnings', []).append('缺少表面数据 ' + surface.relative_to(root).as_posix())
        return result
    if digest(surface) != record['files']['surface.npz']:
        raise ValueError(f'Stale projection: {surface}')
    with np.load(surface) as arrays:
        depth = arrays['depth_mm']
        node = record['inputs']['node']
        visible = np.isfinite(depth)
        if node is not None:
            visible &= arrays['source'][:, :, 0] == node
        if visible.any():
            result['source_surface'] = dict(id=entry['id'], membership=record['membership'],
                depth_range_mm=[float(depth[visible].min()), float(depth[visible].max())], datum=record['depth'])
    return result


def assembly_layer(root, model, selector, view):
    if selector.startswith('v') or selector in ('current', 'latest', 'accepted'):
        revision = resolve(root, model, 'assembly', selector)
        return layer(root, revision, view, revision.version), revision, None
    if len(selector) != 20 or any(c not in '0123456789abcdef' for c in selector):
        raise ValueError('Expected a pinned assembly ID')
    folder = local(root, PRODUCTION / identifier(model) / 'assembly' / selector)
    config = read(local(folder, 'composition.json'))
    if key(config) != selector or config['model'] != model or view.title() not in config['views']:
        raise ValueError('Unknown assembly or view')
    record = assembly_record(root, folder, config)
    path = local(folder, view.title()+'.png')
    whole = resolve(root, model, 'whole', config['revisions']['whole'])
    if whole.baseline != config['baseline']:
        raise ValueError('Incompatible whole snapshot')
    profile = next(c for c in whole.cameras if c.view.lower() == view)
    camera = asdict(profile)
    camera['settings'] = dict(profile.settings, samples=8, composition=selector)
    camera['settings'].pop('snapshot', None)
    camera['id'] = 'c_' + key(camera)
    return dict(id=selector, role='assembly', mode=config['mode'], revisions=config['revisions'],
                baseline=config['baseline'], design=whole.design, greave_design=config['design'],
                camera=camera, path=path), whole, record


def indexed_pair(root, model, part, a, b, view, crop):
    """Local captures lack registered cameras. Only show a visual pair."""
    items, limits = [], ['Visual only: local camera and registered views are not calibrated together']
    for selector, other in ((a, b), (b, a)):
        revision = other if selector == 'ref' else selector
        data = context(root, model, part, revision, [view], ['silhouette'], brief=True)
        role = 'art' if selector == 'ref' else 'render'
        image = next((i for i in data['images'] if i['role'] == role), None)
        if not image:
            raise ValueError(f'No verified {view} {role} for {revision}')
        if image.get('mirrored') or image.get('visibility', 'visible') != 'visible':
            limits.append('Mirrored or partially visible reference')
        if role == 'art' and data.get('art_from'):
            limits.append('Reference from ' + data['art_from'])
        items.append(dict(image, revision=data['id'], sha256=digest(local(root, image['path']))))
    images = [flatten(dict(path=local(root, i['path'])))[0] for i in items]
    output = BytesIO()
    crop_panels(compose(images, 'pair', .5, ()), 2, crop).save(output, 'PNG')
    return dict(layers=items, limits=limits, view=view, mode='pair', crop=crop), output.getvalue()


def compare(root, model, part, a, b, view, mode='pair', opacity=.5, *, crop=None):
    if part == 'assembly':
        pinned = {s: assembly_layer(root, model, s, view) for s in sorted({a, b} - {'ref'})}
        if not pinned:
            raise ValueError('Select a pinned assembly')
        assemblies = [item[2] for item in pinned.values() if item[2] is not None]
        pairs = [pinned.get(s) for s in (a, b)]
        selected = [pair[1] if pair else None for pair in pairs]
        target = selected[1] or selected[0]
        layers = [pair[0] if pair else layer(root, target, view, 'ref') for pair in pairs]
        if mode == 'three' and not all(pairs):
            raise ValueError('Select two assemblies for a three-way comparison')
    else:
        home = local(root, unit(model, part))
        for selector in (a, b):
            if selector == 'current':
                selector = read(local(home, 'part.json')).get('current')
            if selector == 'latest' and local(home, 'evidence').is_dir():
                selector = max((p.parent.name for p in (home/'history').glob('v*/version.json')),
                               key=rank, default=None)
            if selector and selector.startswith('v'):
                rank(selector)
                if local(home, f'evidence/{selector}/index.json').is_file():
                    if mode != 'pair' or 'glb' in (a, b):
                        raise ValueError('Local captures support visual pairs only')
                    return indexed_pair(root, model, part, a, b, view, crop)
        selected = [None if s in ('ref', 'glb') else resolve(root, model, part, s) for s in (a, b)]
        target = selected[1] or selected[0]
        if not target:
            raise ValueError('Select a pinned revision for the comparison')
        assemblies = list(assembly_records(root, *(r for r in selected if r)))
        if all(selected):
            layers = list(paired_layers(root, *selected, view))
        else:
            layers = [layer(root, revision or target, view, selector)
                      for revision, selector in zip(selected, (a, b))]
    if mode == 'three':
        layers.insert(0, layer(root, target, view, 'ref' if a != 'ref' and b != 'ref' else 'glb'))
    images, masks = zip(*(flatten(item) for item in layers))
    limits = [item['warning'] for item in layers if 'warning' in item]
    if any(item['role'] == 'ref' for item in layers):
        limits.append('Art registration is not physically calibrated')
    if any(item['role'] == 'glb' for item in layers):
        limits.append('Source pose and mesh membership differ from isolated armor')
    if all(selected):
        if selected[0].baseline != selected[1].baseline:
            limits.append('baseline')
        if selected[0].design != selected[1].design:
            limits.append(f'Different designs: {selected[0].design} / {selected[1].design}')
        first, second = [item['camera'] for item in layers[-2:]]
        limits.extend(camera_limits(first, second))
        for profile, image in zip((first, second), images[-2:]):
            if not calibrated(profile, image.size):
                limits.append('missing or inconsistent camera calibration')
                break
    metrics = dict(silhouette_iou=None, section_mm=None, surface_mm=None, joint_mm=None, interference=None)
    if not limits and all(mask is not None for mask in masks) and images[0].size == images[1].size:
        left, right = [np.asarray(mask) > 127 for mask in masks]
        union = np.count_nonzero(left | right)
        if union and left.any() and right.any():
            metrics['silhouette_iou'] = float(np.count_nonzero(left & right)/union)
    delta = ImageChops.difference(ImageOps.pad(images[-2], images[-1].size, color=PAPER), images[-1])
    spatial = spatial_metrics(root, target, view)
    spatial['assemblies'] = assemblies
    if not limits:
        metrics['joint_mm'] = {item['id']: item['joints'] for item in assemblies} or None
        metrics['interference'] = {item['id']: item['issues'] for item in assemblies} or None
        metrics['surface_mm'] = {item['id']: item['gaps_mm'] for item in assemblies} or None
        if metrics['silhouette_iou'] is not None:
            scale = second['scale_mm'] / max(images[1].size)
            valid = left.any(axis=1) & right.any(axis=1)
            if valid.any():
                def widths(mask):
                    return mask.shape[1] - mask.argmax(axis=1) - mask[:, ::-1].argmax(axis=1)
                delta_width = (widths(right)[valid] - widths(left)[valid]) * scale
                metrics['projected_width_mae_mm'] = float(np.mean(np.abs(delta_width)))
    report = dict(view=view, mode=mode, opacity=opacity, limits=limits, metrics=metrics,
                  warnings=spatial.pop('warnings', []), spatial=spatial,
                  rgb_mae=float(np.asarray(delta).mean()), layers=[{k: v for k, v in item.items()
                  if k not in ('path', 'mask')} for item in layers])
    buffer = BytesIO()
    if crop is not None:
        report['crop'] = crop
        report['metrics_scope'] = 'full view'
    count = len(images) if mode in ('pair', 'three') else 1
    crop_panels(compose(images, mode, opacity, masks), count, crop).save(buffer, 'PNG')
    return report, buffer.getvalue()
