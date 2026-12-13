"""One Blender master for every shore rock. Bake relief in the six face charts."""
from pathlib import Path
import bpy
import numpy as np

HERE = Path(__file__).resolve().parent
# Each chart has its own gutter. The shared borders sample identical 3D coordinates.
TILE, PAD = 384, 12
FACES = [(0, 1), (0, -1), (1, 1), (1, -1), (2, 1), (2, -1)]
RANDOM = np.random.default_rng(5837).random((64, 64, 64), dtype=np.float32) - 0.5


def noise(p):
    cell = np.floor(p).astype('i')
    u = p - cell
    u *= u * (3 - 2*u)
    a, b, c = cell.transpose(2, 0, 1)
    x, y, z = u.transpose(2, 0, 1)
    def plane(k):
        i, j = a % 64, b % 64
        ix, jy = (a+1) % 64, (b+1) % 64
        return ((1-y)*((1-x)*RANDOM[i,j,k] + x*RANDOM[ix,j,k]) +
                y*((1-x)*RANDOM[i,jy,k] + x*RANDOM[ix,jy,k]))
    return plane(c % 64)*(1-z) + plane((c+1) % 64)*z


def chart(face, grid):
    axis, sign = FACES[face]
    v, u = np.meshgrid(grid, grid, indexing='ij')
    p = np.empty((*u.shape, 3), np.float32)
    p[...,axis] = sign
    p[...,(axis+1)%3] = u
    p[...,(axis+2)%3] = v*sign
    return p


def edge_breaks(d, fine):
    # Work in cube directions, so each bite crosses two charts without a seam.
    # Each wedge has a steep fracture plane, a sloping floor and a shorter return.
    rng = np.random.default_rng(406)
    spalls = np.random.default_rng(521)
    if fine:
        lip = .018*noise(d*26) + .032*noise(d*9)
    depth = np.zeros_like(d[..., 0])
    for axis in range(3):
        along = d[..., axis]
        for sa, sb in [(-1, -1), (-1, 1), (1, -1), (1, 1)]:
            a = 1 - sa*d[..., (axis+1) % 3]
            b = 1 - sb*d[..., (axis+2) % 3]
            for side in (-1, 1):
                mid = side * rng.uniform(.16, .85)
                width = rng.uniform(.18, .38)
                floor = 1 - a/rng.uniform(.23, .48) - b/rng.uniform(.22, .44)
                t = (along - mid + .43*a - .31*b) / width
                edge = np.minimum(1.65 + t*1.65, 2.9 - t*2.9)
                bite = np.minimum(floor, edge) * rng.uniform(.082, .166)
                depth = np.maximum(depth, bite)
                if fine:
                    # The lips shed small slivers along intersecting planes.
                    for sign in (-1, 1):
                        center = mid + sign * width * spalls.uniform(.66, 1.1)
                        u = (along - center - .29*a + .25*b + lip) / spalls.uniform(.05, .13)
                        end = np.minimum(1.36 + u, 1.73 - 1.85*u)
                        plane = 1 - a/spalls.uniform(.09, .27) - b/spalls.uniform(.06, .21) + 3*lip
                        flake = np.minimum(plane, end) * spalls.uniform(.024, .061)
                        depth = np.maximum(depth, flake)
    if fine:
        depth += np.clip(depth*18, 0, 1)*lip*.29
    return depth


def sculpt(d, fine, chipped=True):
    # Radial intersection of half-spaces. Large planes survive under chipped bevels.
    x,y,z = d.transpose(2,0,1)
    m = np.maximum.reduce((abs(x+.06*y), abs(y-.07*z), abs(z-.08*x+.045*y)))
    rng = np.random.default_rng(281)
    for i in range(36):
        n = rng.normal(size=3)
        n /= np.linalg.norm(n)
        q = (n[0]*x+n[1]*y+n[2]*z) / rng.uniform(1.02, 1.26)
        m = np.maximum(q,m) + np.maximum(.06-abs(q-m), 0)**2/.24
    p = d / m[...,None]
    x,y,z = p.transpose(2,0,1)
    broad = noise(p*1.85)
    chips = noise(p*5.7)
    gouge = np.maximum(0, .24 - np.abs(chips + .5*broad))
    r = .077*broad + .024*chips - .035*gouge
    ao = np.ones_like(r)
    # Intersecting, tapering joints with a narrow dark core and chipped shoulders.
    for a,b,c,off,width in [(1,.33,-.28,.22,.049),(.23,1,.44,-.32,.032),
                            (.57,-.04,-1,.07,.038),(-.78,.47,.31,.54,.025)]:
        dist = abs(a*x + b*y + c*z - off + .16*broad + .084*chips)
        strength = np.clip(.33 + noise(p*1.9+off*12)*2.3, 0, 1)
        crack = np.maximum(0, 1-dist/width)*strength
        r -= .067*crack + .013*np.maximum(0,1-dist/(width*3))*strength
        ao -= .62*crack
    if fine:
        # Thin ledges of chipped stone interrupt the long cracks. Keep broad planes quiet.
        bedding = noise(p*[3.1, 3.1, 9.8] + broad[...,None])
        flake = noise(p*14)
        grit = noise(p*46)
        shelf = np.clip((bedding + .22*flake - .06)*11, 0, 1)
        exposure = np.clip(.5 + 2.4*chips - broad, 0, 1)
        r += .018*exposure*shelf + .009*flake + .003*grit + .0012*noise(p*114)
        ao += exposure*(.10*shelf - .20*(1-abs(2*shelf-1))) + .15*flake + .11*grit + .16*chips
    if chipped:
        depth = edge_breaks(d, fine)
        r -= depth
        ao -= .94*depth
    return p*(1+r[...,None])*.5, np.clip(ao, .12, 1.15)


def unit(v):
    return v / np.maximum(np.linalg.norm(v,axis=-1,keepdims=True), 1e-9)


def relief_layer(chipped):
    # Linear data: tangent X, tangent Y, cavity. Use the same six charts at any LOD.
    atlas = np.ones((2*TILE,3*TILE,4), np.float32)
    grid = np.linspace(-1, 1, TILE-2*PAD, dtype=np.float32)
    for face in range(6):
        d = chart(face, grid)
        high, cavity = sculpt(d, True, chipped)
        dv, du = np.gradient(high, axis=(0,1))
        normal = unit(np.cross(du, dv))
        # Remove the normal already represented by the coarse sculpt.
        coarse = sculpt(chart(face,np.linspace(-1,1,15)),False,chipped)[0]
        cy,cx = np.gradient(coarse,axis=(0,1))
        frames = np.stack((unit(cx),unit(np.cross(cx,cy))),axis=2)
        u = (grid+1)*7
        a = np.minimum(u.astype(int),13)
        f = (u-a)[:,None,None]
        frames = frames[:,a]*(1-f)+frames[:,a+1]*f
        frames = frames[a]*(1-f[:,None])+frames[a+1]*f[:,None]
        t, n = unit(frames[:,:,0]), unit(frames[:,:,1])
        dx = np.sum(normal*t, axis=-1)
        dy = np.sum(normal*np.cross(n,t), axis=-1)
        cavity *= .65+.35*np.maximum(0, np.sum(normal*n,axis=-1))
        tile = np.stack((.5+.5*dx,.5+.5*dy,.84*cavity),axis=-1)
        y,x = divmod(face,3)
        atlas[y*TILE:(y+1)*TILE,x*TILE:(x+1)*TILE,:3] = np.pad(
            tile, ((PAD,PAD),(PAD,PAD),(0,0)), mode='edge')
    return atlas


def bake():
    # Blender stores the bottom row first. Godot samples intact stone at the top.
    atlas = np.vstack((relief_layer(True), relief_layer(False)))
    image = bpy.data.images.new("Shore relief",width=TILE*3,height=TILE*4,alpha=False)
    image.colorspace_settings.name = "Non-Color"
    image.pixels.foreach_set(atlas.ravel())
    image.filepath_raw = str(HERE.parent / "textures" / "shore_relief.png")
    image.save()
    bpy.data.images.remove(image)


def geometry(n):
    grid = np.linspace(-1,1,n+1,dtype=np.float32)
    u, v = np.meshgrid(np.arange(n+1),np.arange(n+1))
    s = (u[:-1,:-1]+(n+1)*v[:-1,:-1]).reshape(-1,1)
    tri = np.concatenate((s+[0,1,n+2],s+[0,n+2,n+1]),axis=1).reshape(-1,3)
    pts,uvs,faces,ao = [],[],[],[]
    for face in range(6):
        p, cavity = sculpt(chart(face,grid), n > 14, chipped=n > 14)
        pts.append(p.reshape(-1,3))
        ao.append(cavity.ravel())
        faces.append(tri+face*(n+1)**2)
        y,x = divmod(face,3)
        margin = (PAD+.5)/TILE
        uv = margin+(1-2*margin)*np.stack((u,v),axis=-1)/n
        uvs.append((uv.reshape(-1,2)+[x,y])/[3,2])
    return tuple(np.concatenate(a) for a in (pts,faces,uvs,ao))


def runtime_part():
    p, faces, uv, _ = geometry(14)
    grid = np.linspace(-1, 1, 15, dtype=np.float32)
    chips = np.concatenate([edge_breaks(chart(face, grid), False).ravel() for face in range(6)])
    p = p[:,[0,2,1]] * [1,1,-1]
    uv[:,1] = 1-uv[:,1]
    return dict(points=p.round(6).tolist(), indices=faces[:,::-1].ravel().tolist(),
                uv=uv.round(6).tolist(), chips=chips.round(6).tolist())


def master(scene):
    import bmesh
    p, faces, uv, cavity = geometry(128)
    mesh = bpy.data.meshes.new("Weathered sandstone")
    mesh.from_pydata(p.tolist(), [], faces.tolist())
    mesh.update()
    obj = bpy.data.objects.new("Shore rock • high", mesh)
    scene.collection.objects.link(obj)
    obj["master"] = True
    layer = mesh.uv_layers.new(name="Charts")
    layer.data.foreach_set("uv", uv[faces.ravel()].astype("f").ravel())
    colors = mesh.color_attributes.new(name="Patina", type="FLOAT_COLOR", domain="POINT")
    tone = (cavity * (1.0 + .55*p[:,2]))[:,None] * [.37,.298,.22]
    colors.data.foreach_set("color", np.c_[tone,np.ones(len(tone))].astype("f").ravel())
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=.00001)
    assert all(e.is_manifold for e in bm.edges)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    mat = bpy.data.materials.new("Stone • cavity")
    mat.use_nodes = True
    shader = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    attr = mat.node_tree.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Patina"
    mat.node_tree.links.new(attr.outputs[0], shader.inputs["Base Color"])
    shader.inputs["Roughness"].default_value = .78
    mesh.materials.append(mat)
    print("Watertight master", len(mesh.vertices), len(mesh.polygons))
