"""Section profiles and sampled 3D surface measurements in source millimeters."""
import json
import numpy as np

if __package__:
    from .model_sections import plane_axes, section
    from .model_spatial import Surface
else:
    from model_sections import plane_axes, section
    from model_spatial import Surface


def node_meshes(surfaces):
    """Join material splits in one node, retaining original primitive and face indices."""
    groups = {}
    for surface in surfaces:
        groups.setdefault(surface.node, []).append(surface)
    for node, parts in groups.items():
        starts = np.cumsum([0] + [len(p.faces) for p in parts])
        if len(parts) == 1:
            yield parts[0], parts, starts
            continue
        offsets = np.cumsum([0] + [len(p.points) for p in parts])
        mesh = Surface(node, None, np.concatenate([p.points for p in parts]),
                       np.concatenate([p.faces + offsets[i] for i,p in enumerate(parts)]))
        yield mesh, parts, starts


def adjacency(surface):
    """Pair unambiguous reversed half-edges only, including exact UV/material seams."""
    points, faces = surface.welded()
    u = faces.ravel()
    v = faces[:, [1,2,0]].ravel()
    keys = np.minimum(u,v)*np.int64(len(points)) + np.maximum(u,v)
    order = keys.argsort()
    keys = keys[order]
    starts = np.flatnonzero(np.diff(keys, prepend=-1))
    paired = starts[np.diff(starts, append=len(keys)) == 2]
    a, b = order[paired], order[paired+1]
    good = (u[a] == v[b]) & (u[a] != v[a]) & (a//3 != b//3)
    a, b = a[good], b[good]
    neighbors = np.full(len(u), -1, dtype=np.int32)
    neighbors[a], neighbors[b] = b//3, a//3
    return neighbors.reshape(-1,3)


def shell_labels(neighbors):
    roots = np.arange(len(neighbors),dtype=np.int32)
    a,b = np.where(neighbors > roots[:,None])
    a, b = a.astype(np.int32), neighbors[a,b]
    while len(a):
        np.minimum.at(roots, np.maximum(a,b), np.minimum(a,b))
        while not np.array_equal(roots,roots[roots]):
            roots = roots[roots]
        a, b = roots[a], roots[b]
        active = a != b
        a, b = a[active], b[active]
    return roots


def inside(point, triangles):
    """Absolute signed solid angle is independent of shell winding."""
    a,b,c = (p-point for p in triangles.transpose(1,0,2))
    x,y,z = (np.linalg.norm(t,axis=1) for t in (a,b,c))
    det = np.einsum('ij,ij->i',a,np.cross(b,c))
    den = x*y*z + (a*b).sum(1)*z + (b*c).sum(1)*x + (c*a).sum(1)*y
    return abs(np.arctan2(det,den).sum()) > np.pi


def shell_orientation(surface, neighbors, normal, area):
    """Use even/odd solid fill for nested watertight shells within a node."""
    p,f = surface.points,surface.faces
    labels = shell_labels(neighbors)
    ids, counts = np.unique(labels,return_counts=True)
    bad = np.zeros(len(f),bool)
    bad[labels[(neighbors < 0).any(1) | (area == 0)]] = True
    sign = np.ones(len(f))
    order = labels.argsort() if len(ids)>1 else np.arange(len(f))
    closed = []
    for label,indices in zip(ids,np.split(order,counts.cumsum()[:-1])):
        if bad[label]:
            continue
        a = p[f[indices,0]]
        volume = np.einsum('ij,ij->',a-a[0],normal[indices])
        if not volume:
            bad[label] = True
            continue
        sign[label] = np.sign(volume)
        if len(ids)>1:
            coords = p[f[indices].ravel()]
            closed.append((label,indices,coords.min(0),coords.max(0)))
    for label,indices,low,high in closed:
        for outer,faces,lo,hi in closed:
            if outer != label and np.all(lo < low) and np.all(hi > high):
                if inside(p[f[indices[0],0]],p[f[faces]]):
                    sign[label] *= -1
    return sign[labels], ~bad[labels]


class Probe:
    """Group nearby triangles into bounded blocks for ray and neighborhood queries."""

    def __init__(self, surface, thickness):
        self.surface = surface
        self.neighbors = adjacency(surface)
        p, f = surface.points, surface.faces
        a, b, c = (p[i] for i in f.T)
        normal = np.cross(b-a, c-a)
        area = np.linalg.norm(normal, axis=1)
        self.area = area
        self.centers = (a+b+c)/3
        sign, self.oriented = shell_orientation(surface,self.neighbors,normal,area)
        self.closed = bool(self.oriented.all())
        self.normals = normal * (sign/np.where(area > 0,area,1))[:,None]
        self.visited = np.zeros(len(f),bool)
        if not thickness:
            return
        # Sort by Morton code so most blocks have a small bounding box.
        xyz = ((self.centers-p.min(0)) / np.maximum(np.ptp(p,axis=0), 1e-12)*1023).astype(np.int64)
        code = np.zeros(len(f), dtype=np.int64)
        for bit in range(10):
            for axis in range(3):
                code |= ((xyz[:,axis] >> bit) & 1) << (3*bit+axis)
        order = code.argsort()
        self.blocks = np.pad(order, (0, -len(f)%128), mode='edge').reshape(-1,128)
        self.low = np.minimum(np.minimum(a,b),c)[self.blocks].min(1)
        self.high = np.maximum(np.maximum(a,b),c)[self.blocks].max(1)

    def chord(self, point, face):
        """First inward hit. Reject glancing or similarly oriented surfaces."""
        if not self.oriented[face]:
            return None
        ray = -self.normals[face]
        moving = ray != 0
        a = (self.low[:,moving]-point[moving])/ray[moving]
        b = (self.high[:,moving]-point[moving])/ray[moving]
        hit = np.maximum(np.minimum(a,b).max(1),0) <= np.maximum(a,b).min(1)
        if not moving.all():
            hit &= ((self.low[:,~moving] <= point[~moving]) &
                    (point[~moving] <= self.high[:,~moving])).all(1)
        ids = self.blocks[hit].ravel()
        ids = ids[ids != face]
        a,b,c = (self.surface.points[i] for i in self.surface.faces[ids].T)
        e, f, delta = b-a, c-a, point-a
        h = np.cross(ray, f)
        q = np.cross(delta, e)
        dot = lambda x,y: np.einsum('ij,ij->i', x,y)
        with np.errstate(divide='ignore', invalid='ignore'):
            det = dot(e,h)
            u, v, t = dot(delta,h)/det, (q @ ray)/det, dot(f,q)/det
            valid = np.flatnonzero((u >= -1e-9) & (v >= -1e-9) & (u+v <= 1+1e-9) & (t > 1e-6))
        if len(valid):
            i = valid[t[valid].argmin()]
            if self.oriented[ids[i]] and self.normals[ids[i]] @ ray >= .5:
                return float(t[i])
        return None

    def curvature(self, point, face, radius):
        """Local normal derivative in a tangent frame. Convex outward is positive."""
        n = self.normals[face]
        # Flood only across adjacent faces inside the local tangent patch.
        front = np.array([face])
        visited, patch = [], []
        while len(front):
            self.visited[front] = True
            visited.append(front)
            offset = self.centers[front]-point
            valid = ((np.einsum('ij,ij->i',offset,offset) < radius**2) &
                     (self.normals[front] @ n > .7) & (np.abs(offset @ n) < .35*radius))
            if not valid.any():
                break
            patch.append(front[valid])
            neighbors = np.unique(self.neighbors[front[valid]])
            front = neighbors[(neighbors>=0) & ~self.visited[neighbors]]
        self.visited[np.concatenate(visited)] = False
        if not patch:
            return None
        ids = np.concatenate(patch)
        delta = self.centers[ids]-point
        d2 = np.einsum('ij,ij->i',delta,delta)/radius**2
        if len(ids) < 6:
            return None
        basis = plane_axes(n)[:2].T
        weights = np.sqrt(self.area[ids]) * (1-d2)
        xy = delta @ basis / radius
        design = np.column_stack((xy,np.ones(len(xy)))) * weights[:,None]
        values = (self.normals[ids] @ basis) * weights[:,None]
        fit, _, rank, singular = np.linalg.lstsq(design, values, rcond=None)
        if rank < 3 or singular[-1] < .01*singular[0]:
            return None
        shape = fit[:2]/radius
        return np.linalg.eigvalsh((shape + shape.T)/2).tolist()


def sample_loop(loop, probe, args, radius, count, parts, starts):
    points = np.array(loop['raw_mm'])
    distance = np.r_[0,np.linalg.norm(np.diff(points,axis=0),axis=1).cumsum()]
    at = (np.arange(count)+.5)*distance[-1]/count
    positions = np.column_stack([np.interp(at,distance,col) for col in points.T])
    samples = []
    for i, point in enumerate(positions):
        face = loop['face_ids'][np.searchsorted(distance,at[i],side='right')-1]
        part = np.searchsorted(starts,face,side='right')-1
        row = dict(xyz_mm=point.tolist(), node=parts[part].node, primitive=parts[part].primitive,
                   face=int(face-starts[part]), arc_mm=float(distance[-1]/count))
        if args.thickness:
            row['normal_chord_mm'] = probe.chord(point, face)
            if row['normal_chord_mm'] is None:
                row['thickness_gap'] = 'open or inconsistent shell' if not probe.oriented[face] else 'no reliable opposite hit'
        if args.curvature:
            row['principal_per_mm'] = probe.curvature(point, face, radius)
            if row['principal_per_mm'] is None:
                row['curvature_gap'] = 'insufficient connected patch'
        samples.append(row)
    return samples


def weighted(samples, key, quantiles):
    pairs = sorted((value(s,key),s['arc_mm']) for s in samples if s[key] is not None)
    values, weights = np.array(pairs).T
    cumulative = np.cumsum(weights)
    return values[np.searchsorted(cumulative,np.array(quantiles)*cumulative[-1])]


def value(sample, key):
    v = sample[key]
    return max(map(abs,v)) if isinstance(v,list) else v


def stats(samples, key, invalid):
    valid = [s for s in samples if s[key] is not None]
    total = sum(s['arc_mm'] for s in samples)
    coverage = sum(s['arc_mm'] for s in valid)/total if total else 0
    status = 'unavailable' if not valid else 'partial' if invalid or len(valid)<len(samples) else 'complete'
    result = dict(valid=len(valid), coverage=round(coverage,5), status=status)
    if valid:
        result['p10_p50_p90'] = weighted(valid,key,[.1,.5,.9]).round(6).tolist()
        for name, fn in [('min',min),('max',max)]:
            s = fn(valid,key=lambda s:value(s,key))
            result[name] = dict(value=round(value(s,key),7),xyz_mm=np.round(s['xyz_mm'],4).tolist(),
                                node=s['node'],primitive=s['primitive'],face=s['face'])
    gap = 'thickness_gap' if key=='normal_chord_mm' else 'curvature_gap'
    for s in samples:
        if gap in s:
            result['example_gap'] = dict(reason=s[gap],xyz_mm=np.round(s['xyz_mm'],4).tolist())
            break
    return result


def analyze_slices(surfaces, args):
    levels = args.sections or [25,50,75]
    if not all(0 < level < 100 for level in levels) or not np.isfinite(args.normal).all():
        raise ValueError('Expected finite normal and percentages strictly between 0 and 100')
    for path, suffix in [(args.details,'.json'),(args.svg,'.svg')]:
        if path and (path.suffix.lower()!=suffix or path.exists() or not path.parent.is_dir()):
            raise ValueError(f'Choose a new {suffix} path in an existing directory: {path}')
    axes = plane_axes(args.normal)
    bounds = np.array([[s.points.min(0),s.points.max(0)] for s in surfaces])
    span = (bounds[:,1].max(0)-bounds[:,0].min(0)).max()
    radius = args.radius_mm if args.radius_mm is not None else span*.02
    if not np.isfinite(radius) or radius <= 0:
        raise ValueError('Expected positive finite radius')
    meshes = list(node_meshes(surfaces))
    heights = [s.points @ axes[2] for s,_,_ in meshes]
    lo, hi = min(h.min() for h in heights), max(h.max() for h in heights)
    if hi <= lo:
        raise ValueError('No extent along section normal')
    rows = [dict(percent=v, offset_mm=float(lo+(hi-lo)*v/100), contours=[]) for v in levels]
    warnings = []
    for (surface, parts, starts), h in zip(meshes, heights):
        for row in rows:
            level = row['offset_mm']
            if not h.min() <= level <= h.max():
                continue
            loops = section(surface,h,level,np.zeros(3),axes)['components']
            for loop in loops:
                ids = np.asarray(loop['face_ids'])
                indices = np.searchsorted(starts,ids,side='right')-1
                primitive_ids = [parts[i].primitive for i in np.unique(indices)]
                contour = dict(node=surface.node, primitives=primitive_ids,
                               primitive=primitive_ids[0] if len(primitive_ids)==1 else None,
                               samples=[], face_ids=loop['face_ids'])
                contour['length_mm'] = float(np.linalg.norm(np.diff(loop.get('raw_mm',[]),axis=0),axis=-1).sum())
                for key in ('reason','raw_mm','segments_mm','metrics','hole'):
                    if key in loop:
                        contour[key] = loop[key]
                if not loop['reason'] and args.curvature:
                    contour.update(profile_mm=loop['profile_mm'],curvature_per_mm=loop['curvature_per_mm'])
                row['contours'].append(contour)
    for surface,parts,starts in meshes:
        probe = None
        for row in rows:
            active = [c for c in row['contours'] if not c['reason']]
            total = sum(c['length_mm'] for c in active)
            for contour in row['contours']:
                if contour['node'] != surface.node:
                    continue
                if not contour['reason'] and (args.thickness or args.curvature):
                    if probe is None:
                        probe = Probe(surface,args.thickness)
                        if not probe.closed:
                            warnings.append(f'Node {surface.node} contains open or ambiguous shells')
                    count = max(12, round(96*len(active)*contour['length_mm']/total))
                    contour['samples'] = sample_loop(contour,probe,args,radius,count,parts,starts)
                del contour['face_ids']
        del probe
    summary = []
    for row in rows:
        loops = row['contours']
        samples = [s for loop in loops for s in loop['samples']]
        parts = [loop['metrics'] for loop in loops if loop['metrics']]
        item = dict(percent=row['percent'],offset_mm=round(row['offset_mm'],4), contours=len(loops),
                    invalid=sum(bool(c['reason']) for c in loops), samples=len(samples),
                    closed_area_mm2=round(sum(p['area_mm2'] for p in parts),3) if parts else None)
        if args.thickness:
            item['normal_chord_mm'] = stats(samples,'normal_chord_mm',item['invalid'])
        if args.curvature:
            item['max_abs_principal_per_mm'] = stats(samples,'principal_per_mm',item['invalid'])
        if not loops:
            warnings.append(f"{row['percent']:g}%: no intersection")
        if item['invalid']:
            warnings.append(f"{row['percent']:g}%: {item['invalid']} invalid contours excluded")
        summary.append(item)
    result = dict(axes_uv_normal=axes.tolist(), rows=summary, warnings=warnings,
                  weighting='arc length on valid samples; coverage is fraction of sampled contour length',
                  method='normal chord estimates, nested closed shells use even-odd fill within each node')
    if args.curvature:
        result['fit_radius_mm'] = round(float(radius),6)
    if args.details:
        with args.details.open('x',encoding='utf-8') as stream:
            json.dump(dict(result, source=str(args.path), slices=rows),stream,allow_nan=False)
    if args.svg:
        draw_sections(args.svg,rows,axes,args)
    return result


def draw_sections(path, rows, axes, args):
    """Shared scale across cuts. Hover a sample for its value and source coordinates."""
    from html import escape
    panels = []
    if args.thickness:
        panels.append(('法线弦长 · mm', 'normal_chord_mm'))
    if args.curvature:
        panels.append(('最大绝对主曲率 · 1/mm', 'principal_per_mm'))
    if not panels:
        panels.append(('截面轮廓', None))
    width, height = 540*len(panels), 178+420*len(rows)
    out = [f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {width} {height}" width="{width}" height="{height}">',
           '<style>text{font-family:Segoe UI,Microsoft YaHei,sans-serif;fill:#15304a}circle:hover{stroke:#132537;stroke-width:2}</style>',
           '<rect width="100%" height="100%" fill="#f1f5f8"/>']
    def label(x,y,text,size=14):
        out.append(f'<text x="{x}" y="{y}" font-size="{size}">{escape(text)}</text>')
    label(24,36,f'{args.path.name}   /   截面分析',22)
    label(24,63,'法向 '+str(args.normal)+'   ·   原模尺寸   ·   悬停查看采样值')
    label(24,86,'色阶上限为弧长加权 P95，灰点代表无有效值')
    palette = ['#1f4e88','#167aa3','#11999d','#72b996','#e6bb55','#eb8238','#be442b']
    contours = [loop for row in rows for loop in row['contours']]
    points = [np.array(loop.get('raw_mm',loop.get('segments_mm'))).reshape(-1,3) for loop in contours]
    uv = np.concatenate(points) @ axes[:2].T if points else np.zeros((1,2))
    center = (uv.min(0)+uv.max(0))/2
    scale = min(474/max(1e-9,np.ptp(uv[:,0])),324/max(1e-9,np.ptp(uv[:,1])))
    for col,(title,key) in enumerate(panels):
        x = col*540
        label(x+24,117,title,18)
        valid = [s for loop in contours for s in loop['samples'] if s[key] is not None]
        limit = float(weighted(valid,key,[.95])[0]) if valid else 0
        if key:
            for j,color in enumerate(palette):
                out.append(f'<rect x="{x+54+j*42}" y="132" width="42" height="10" fill="{color}"/>')
            label(x+25,143,'0')
            label(x+360,143,f'≥ {limit:.4g}' if limit else '—')
        for i,row in enumerate(rows):
            y = 158 + 420*i
            out.append(f'<rect x="{x+12}" y="{y}" width="516" height="408" rx="10" fill="white"/>')
            label(x+30,y+30,f"{row['percent']:g}%   /   {row['offset_mm']:.2f} mm   ·   {len(row['contours'])} 条轮廓",16)
            if key:
                samples = [s for loop in row['contours'] for s in loop['samples']]
                total = sum(s['arc_mm'] for s in samples)
                valid_arc = sum(s['arc_mm'] for s in samples if s[key] is not None)
                label(x+312,y+30,f'采样弧长覆盖 {valid_arc/total:.1%}' if total else '无有效采样')
            def project(points):
                return (np.array(points) @ axes[:2].T-center)*[scale,-scale]+[x+270,y+224]
            for loop in row['contours']:
                for line in ([loop['raw_mm']] if 'raw_mm' in loop else loop['segments_mm']):
                    coords = ' '.join(f'{u:.2f},{v:.2f}' for u,v in project(line))
                    stroke = '#bc4130' if loop['reason'] else '#415978'
                    out.append(f'<polyline points="{coords}" fill="none" stroke="{stroke}" stroke-width="1.4"/>')
                for sample in loop['samples']:
                    u,v = project(sample['xyz_mm'])
                    val = value(sample,key)
                    color = '#bec6d0' if val is None else palette[min(6,int(val/max(limit,1e-12)*7))]
                    tip = '无有效值' if val is None else f'{val:.6g}'
                    xyz = ', '.join(f'{p:.2f}' for p in sample['xyz_mm'])
                    out.append(f'<circle cx="{u:.2f}" cy="{v:.2f}" r="3" fill="{color}"><title>{tip} | XYZ ({xyz}) mm</title></circle>')
    out.append('</svg>')
    with path.open('x', encoding='utf-8') as stream:
        stream.write('\n'.join(out))
