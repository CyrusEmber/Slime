import bpy
import sys

if len(sys.argv) < 2 or sys.argv[-1] in ("-h", "--help"):
	print("Usage: blender --background --python make_slime.py -- [subdivisions] output.glb")
	print("  subdivisions: 1-6, default 5 (2562 verts). 1->12, 2->42, 3->162, 4->642, 5->2562, 6->10242")
	sys.exit(0)

subdiv = 5
out = sys.argv[-1]
if len(sys.argv) >= 3 and sys.argv[-2].isdigit():
	subdiv = int(sys.argv[-2])
	if not 1 <= subdiv <= 6:
		print("subdivisions must be 1-6")
		sys.exit(1)

bpy.ops.wm.read_factory_settings(use_empty=True)

bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=subdiv, radius=0.5)
obj = bpy.context.active_object
obj.name = "SlimeBall"
bpy.ops.object.shade_smooth()

bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=True)
bpy.ops.wm.obj_export(filepath=out.rsplit('.', 1)[0] + '.obj', export_selected_objects=True)
print("verts:", len(obj.data.vertices))
