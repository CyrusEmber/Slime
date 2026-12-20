"""Fit 05 chest inlay. Continue the V22 raised ribs in the plate's material."""
import numpy as np

from ashen_dawn_cuirass_v9 import coords


def paths(group):
    # Work in the front elevation of the existing plate in mm, from the clasp outward.
    def ends(name):
        rings = coords(group.objects[name])[:-2].reshape(-1,12,3)*1000
        return rings[:,5,:][:,[0,2]].astype(float)

    hub = np.array([0.,1144.])
    for j, (start, width) in enumerate([((1,1.22),.83), ((1,.79),.80), ((1,.315),.77)]):
        path = ends(f'Breast wing {j+2}.L')
        yield hub, path[0], start, path[3]-path[0], width
    for j, start in enumerate([(1,-2.02),(1,-.84),(1,.018)]):
        path = ends('Dawn ray east'+str(j))
        yield hub, path[0], start, path[3]-path[0], .69
        # Finish the three trails at the inside edge of the waist binding.
        x,z = [(23.3,963.7),(56.1,981.9),(80.2,991.9)][j]
        yield path[-1], np.array([x,z]), path[-1]-path[-4], (x-path[-1,0],z-path[-1,1]), [.59,.54,.45][j]
    axis = ends('Sun axis')
    yield hub, axis[0], (0,-1), (0,-1), .68
    yield axis[-1], np.array([0,946.8]), (0,-1), (0,-1), .62


def field(points, origin, tip, initial, final, width):
    # Hermite offset in the local chord frame matches each rib's end tangent.
    chord = tip-origin
    length = np.linalg.norm(chord)
    along = chord/length
    perp = np.array([-along[1], along[0]])
    def slope(v):
        return (v@perp)/(v@along)
    s = (points-origin)@along
    t = np.clip(s/length,0.,1.)
    offset = length*t*(1-t)*((1-t)*slope(initial)-t*slope(final))
    cross = (points-origin)@perp-offset
    return np.stack((cross, np.maximum(-s-1,s-length-.85), np.zeros_like(s)),axis=1)/width


def filigree(group):
    # The original ribs start as hairline points. Gild just the first
    # narrow rings so the engraved part meets metal of the same width.
    for side in ('L','R'):
        for j, rings in ((2,3),(3,5),(4,7)):
            obj = group.objects[f'Breast wing {j}.'+side]
            for poly in obj.data.polygons[:12*rings]:
                if poly.material_index in (0,4):
                    poly.material_index = 1
    plate = group.objects['Breast plate'].data
    points = coords(group.objects['Breast plate'])[:,[0,2]].astype(float)*1000
    points[:,0] = abs(points[:,0])
    surface = plate.materials[0].copy()
    surface.name = 'Morning Wings | V24 solar inlay'
    plate.materials[0] = plate.materials[3] = surface
    tree = surface.node_tree
    shader = next(n for n in tree.nodes if n.type == 'BSDF_PRINCIPLED')
    def node(kind,x,y):
        item = tree.nodes.new('ShaderNode'+kind)
        item.location = (x,y)
        return item
    def math(op,a,b,x,y):
        n = node('Math',x,y)
        n.operation = op
        tree.links.new(a,n.inputs[0])
        if b is not None:
            tree.links.new(b,n.inputs[1])
        return n.outputs[0]
    distance = None
    for j, path in enumerate(paths(group)):
        data = field(points,*path)
        name = 'Solar line '+str(j)
        attr = plate.attributes.new(name,'FLOAT_VECTOR','POINT')
        attr.data.foreach_set('vector',np.ascontiguousarray(data,dtype=np.float32).ravel())
        y = 3260-j*300
        source = node('Attribute',-1800,y)
        source.attribute_name = name
        split = node('SeparateXYZ',-1580,y)
        tree.links.new(source.outputs['Vector'],split.inputs[0])
        cross = math('ABSOLUTE',split.outputs[0],None,-1400,y)
        d = math('MAXIMUM',cross,split.outputs[1],-1210,y)
        distance = d if distance is None else math('MINIMUM',distance,d,-994,y+110)
    ramp = node('ValToRGB',-590,587)
    colors = ramp.color_ramp
    colors.elements.remove(colors.elements[1])
    for i,(position,color) in enumerate([(0,(.875,.52,.192)),(.42,(.77,.39,.092)),
        (.67,(.54,.224,.048)),(.82,(.24,.083,.022)),(1,tuple(surface.diffuse_color[:3]))]):
        stop = colors.elements.new(position) if i else colors.elements[0]
        stop.color = (*color,1)
    tree.links.new(distance,ramp.inputs[0])
    tree.links.new(ramp.outputs[0],shader.inputs['Base Color'])
    shine = node('MapRange',-574,313)
    shine.inputs['To Min'].default_value = .264
    shine.inputs['To Max'].default_value = .50
    tree.links.new(distance,shine.inputs['Value'])
    tree.links.new(shine.outputs[0],shader.inputs['Roughness'])
    preview(plate, surface, points, list(paths(group)))


def preview(plate, surface, points, strokes):
    # The board's texture-free GLB uses swatches. Integrate the narrow inlay
    # over each quad while retaining the same continuous shader for the studio.
    indices = np.array([p.index for p in plate.polygons if p.material_index in (0,3)])
    corners = np.array([plate.polygons[int(i)].vertices[:] for i in indices])
    quads = points[corners]
    axis = (np.arange(6)+.5)/6
    u,v = np.meshgrid(axis,axis)
    weights = np.array([(1-u)*(1-v),u*(1-v),u*v,(1-u)*v]).reshape(4,-1)
    dist = np.full((len(indices),weights.shape[1]),10.)
    lower,upper = quads.min(1),quads.max(1)
    for stroke in strokes:
        start,end = stroke[:2]
        nearby = ((lower < np.maximum(start,end)+4) & (upper > np.minimum(start,end)-4)).all(1)
        q = np.einsum('ijk,jp->ipk',quads[nearby],weights).reshape(-1,2)
        d = field(q,*stroke)
        radius = np.maximum(abs(d[:,0]),d[:,1]).reshape(-1,weights.shape[1])
        dist[nearby] = np.minimum(dist[nearby],radius)
    coverage = (dist < .98).mean(1)
    base = len(plate.materials)
    for i,mix in enumerate((.25,.5,.77,1.)):
        swatch = surface.copy()
        swatch.name = 'Morning Wings | Sunline '+str(i+1)
        swatch.diffuse_color = tuple((1-mix)*np.array(surface.diffuse_color)+mix*np.array([.74,.34,.055,1]))
        swatch.roughness = .50-.20*mix
        swatch.metallic = .61+.18*mix
        plate.materials.append(swatch)
    for idx,cov in zip(indices,coverage):
        if cov >= .055:
            plate.polygons[int(idx)].material_index = base+int(np.clip(np.rint(cov*5)-1,0,3))
    plate.update()
