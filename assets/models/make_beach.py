"""Blender 5.x: build editable, unit-scale parts without touching the active scene."""
import json
from math import cos, sin, tau, pi
from pathlib import Path
from random import Random

import bmesh
import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent


def cut(bm, origin, normal):
    result = bmesh.ops.bisect_plane(
        bm, geom=list(bm.verts) + list(bm.edges) + list(bm.faces),
        plane_co=origin, plane_no=Vector(normal).normalized(), clear_outer=True, dist=1e-6)
    edges = [e for e in result["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
    if edges:
        bmesh.ops.holes_fill(bm, edges=edges)


def rock(shape):
    """One stepped bed, two complementary fracture faces, or a worn convex shell."""
    bm = bmesh.new()
    if shape == "worn":
        bmesh.ops.create_icosphere(bm, subdivisions=3, radius=0.5)
        for v in bm.verts:
            x, y, z = v.co
            v.co *= 1 + .065 * sin(7*x + 4*y) * cos(6*z - 2*y)
            v.co.x += .19*z
            v.co.z += .37
        cut(bm, (0, 0, .79), (-.24, .18, 1))
        cut(bm, (0, 0, -.07), (0, 0, -1))
    else:
        bmesh.ops.create_cube(bm, size=1)
        for v in bm.verts:
            v.co.z += .4
        rng = Random(457)
        for i in range(11):
            a = tau * i / 11 + .17
            u = Vector((cos(a), sin(a), 0))
            cut(bm, u * rng.uniform(.455, .54), u + Vector((0, 0, rng.uniform(-.09, .1))))
            cut(bm, u * rng.uniform(.29, .43) + Vector((0, 0, .86)),
                u + Vector((0, 0, rng.uniform(.32, .85))))
        if shape == "bed":
            cut(bm, (0, 0, .79), (-.047, .04, 1))
            cut(bm, (0, 0, .96), (-.66, -.14, 1))
        else:
            cut(bm, (0, 0, .83), (-.49, -.08, 1))
            cut(bm, (-.14, -.32, .64), (-.33, -.85, .65))
            cut(bm, (.18, 0, .84), (.6, .1, 1))
            side = 1 if shape == "scarp" else -1
            cut(bm, (.035, 0, .4), (side, -.25*side, -.34*side))
            if side < 0:
                cut(bm, (0, 0, .44), (-.26, .28, 1))
                cut(bm, (.39, -.22, .41), (.81, -.76, .72))
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=.026, segments=1,
                        affect="EDGES", clamp_overlap=True)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    assert all(e.is_manifold for e in bm.edges), shape
    return bm


class Strips:
    def __init__(self):
        self.bm = bmesh.new()

    def strip(self, rows, loop=False):
        last = None
        for row in rows:
            verts = [self.bm.verts.new(p) for p in row]
            if last:
                for i in range(0 if loop else 1, len(row)):
                    self.bm.faces.new([last[i-1], last[i], verts[i], verts[i-1]])
            last = verts


def bark():
    s = Strips()
    # Overlapping leaf scars. Top and bottom rims share an irregular spiral.
    for j in range(18):
        rows = []
        for t, bulge in [(-.19, .94), (.01, 1.12), (.24, 1.05), (1.04, .98)]:
            row = []
            for i in range(13):
                a = tau*i/13
                h = (j+t + .19*sin(3*a+j*.65) + .08*sin(7*a-j))/18
                r = bulge * (1 - .25*h + .65*max(0, 1-6*h)**2) * (1+.07*cos(5*a+.8*j))
                row.append((r*cos(a), r*sin(a), h))
            rows.append(row)
        s.strip(rows, True)
    return s.bm


def root():
    s = Strips()
    s.strip([[(t, .19*r*cos(i*tau/7) + .065*sin(t*6), h+.22*r*sin(i*tau/7))
              for i in range(7)] for t, h, r in
             [(0,.51,1.15),(.25,.24,1),(.47,.13,.82),(.73,.095,.55),(1,-.15,.17)]], True)
    return s.bm


def frond():
    s = Strips()
    rng = Random(32)
    def axis(t):
        return Vector((t, .045*sin(4*t), .31*sin(t*pi*.98)-.18*t*t))
    s.strip([[axis(i/14) + Vector((0, cos(a*tau/5), sin(a*tau/5)))*(.017-.015*i/14)
              for a in range(5)] for i in range(15)], True)
    # Alternating cuts between leaflets expose the sky in small groups.
    for side in (-1, 1):
        for i in range(16):
            t = .09+.055*i+rng.uniform(-.012,.012)
            span = (.12+.88*sin(pi*t)**.7)*rng.uniform(.91,1.12)
            rows = []
            for u, width in [(0,.021),(.32,.042),(.72,.032),(.94,.013),(1,.001)]:
                mid = axis(t+.15*u*(1-t)) + Vector((
                    .067*u, side*.17*u*span, -.155*u*u*span + .018*sin(u*pi)))
                rows.append([mid+Vector((v*width, -side*v*width*.4, -abs(v)*width*.29))
                             for v in (side,0,-side)])
            s.strip(rows)
    return s.bm


def blade():
    s = Strips()
    s.strip([[(t*t, v*w, h-abs(v)*.035*w) for v in (1,0,-1)]
             for t,h,w in [(0,0,.44),(.25,.48,.91),(.48,.82,1),(.70,1,.8),
                           (.86,.98,.42),(1,.86,.018)]])
    return s.bm


def export(scene):
    # Mesh parts only. Object transforms lay out the Blender contact sheet.
    parts = {}
    for obj in scene.objects:
        m = obj.data
        m.calc_loop_triangles()
        parts[obj.name.split(".")[0]] = dict(
            points=[[round(x, 6),round(z, 6),round(-y, 6)] for x,y,z in
                    (v.co for v in m.vertices)],
            indices=[i for tri in m.loop_triangles for i in reversed(tri.vertices)])
    (HERE/"beach_parts.json").write_text(json.dumps(parts, separators=(",", ":"))+"\n")
    bpy.data.libraries.write(str(HERE/"source"/"beach_parts.blend"), {scene}, compress=True)


def build():
    scene = bpy.data.scenes.new("Beach • parts")
    for i, (name, bm) in enumerate([
        *((k,rock(k)) for k in ("bed","scarp","shard","worn")),
        ("bark",bark()),("root",root()),("frond",frond()),("blade",blade())]):
        mesh = bpy.data.meshes.new(name)
        bm.to_mesh(mesh)
        bm.free()
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        scene.collection.objects.link(obj)
        obj.location = ((i%4)*1.45, -(i//4)*1.65, 0)
        obj.scale = {"bark": (.13,.13,1.5), "blade": (.36,.06,.62)}.get(name,(1,1,1))
        print(name, len(mesh.vertices), len(mesh.polygons))
    export(scene)
    return scene


if __name__ == "__main__":
    build()
