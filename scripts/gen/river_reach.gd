extends Node3D
## A procedural extension of the split-channel fixture. One bed for rendering,
## collision and the 1.4.7 River preset, at its native 6.25 cm spacing.
const WIDTH := 32.0
const SIDE := 512
const PITCH := WIDTH / SIDE
const CENTER := Vector2(64.0, 0.0)
var pixels := PackedVector4Array()
var levels := PackedFloat32Array()
var terrain_mesh := MeshInstance3D.new()


func build(level: float) -> void:
	position = Vector3(CENTER.x, level, CENTER.y)
	pixels.resize(SIDE * SIDE)
	levels.resize(SIDE * SIDE)
	var heights := PackedFloat32Array()
	heights.resize(SIDE * SIDE)
	for z in SIDE:
		var v := (z + 0.5) * PITCH - WIDTH * 0.5
		for x in SIDE:
			var u := (x + 0.5) * PITCH - WIDTH * 0.5
			var cross_section := absf(v - 1.4 * sin(u * 0.35))
			var width := 2.2 - 0.8 * smoothstep(2.0, 0.0, absf(u + 3.0))
			var bank := smoothstep(width, width + 2.2, cross_section)
			var rock := smoothstep(1.45, 0.55, Vector2(u - 1.5, cross_section).length())
			var terrain := 0.38 - 0.045 * u + 1.35 * maxf(bank, rock)
			terrain += 1.4 * smoothstep(11.0, 13.0, -u)
			var edge := maxf(absf(u), absf(v))
			terrain = lerpf(terrain, -1.0, smoothstep(13.0, 15.9, edge))
			var i := z * SIDE + x
			heights[i] = terrain / PITCH
			pixels[i] = Vector4(terrain + level, 0, 0, 0)
			if u < -8.0 and u > -11.0 and cross_section < width:
				levels[i] = 1.45
	var shape := HeightMapShape3D.new()
	shape.map_width = SIDE
	shape.map_depth = SIDE
	shape.map_data = heights
	var collider := CollisionShape3D.new()
	collider.shape = shape
	var body := StaticBody3D.new()
	body.collision_layer = PhysicsLayers.SOLID_WORLD
	add_child(body)
	body.add_child(collider)
	body.scale = Vector3.ONE * PITCH
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * (WIDTH - PITCH)
	plane.subdivide_width = SIDE - 2
	plane.subdivide_depth = SIDE - 2
	var arrays := plane.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors := PackedColorArray()
	colors.resize(vertices.size())
	for i in vertices.size():
		var x := clampi(roundi(vertices[i].x / PITCH + (SIDE - 1) * 0.5), 1, SIDE - 2)
		var z := clampi(roundi(vertices[i].z / PITCH + (SIDE - 1) * 0.5), 1, SIDE - 2)
		var j := z * SIDE + x
		var h := heights[j] * PITCH
		vertices[i].y = h
		normals[i] = Vector3(heights[j-1] - heights[j+1], 2.0, heights[j-SIDE] - heights[j+SIDE]).normalized()
		colors[i] = Color("cda777").lerp(Color("799444"), smoothstep(0.6, 1.5, h) * normals[i].y)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	terrain_mesh.mesh = mesh
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	terrain_mesh.material_override = material
	add_child(terrain_mesh)
