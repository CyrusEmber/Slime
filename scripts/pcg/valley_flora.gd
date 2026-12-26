extends "res://scripts/gen/kingdom_parts.gd"

## Ground cover and stone meshes. Trees use the shared prop recipes.
const Wildflower := preload("res://scripts/pcg/wildflower.gd")
const Shrub := preload("res://scripts/pcg/valley_shrub.gd")
const Assets := preload("res://scripts/environment/islet_assets.gd")
const STONES := ["rock", "scree", "crag"]


static func recipes() -> Dictionary:
	var result := {"hedge": Shrub.new().build(false), "thicket": Shrub.new().build(true)}
	var rng := RandomNumberGenerator.new()
	rng.seed = 9801
	for i in STONES.size():
		var outcrop := _outcrop(i, rng)
		result[STONES[i]] = {"mesh": outcrop, "solid": _shape(outcrop.get_faces()), "grass": false}
	result.fern = {"mesh": _fern(), "solid": null, "grass": true}
	result.bloom = {"mesh": Wildflower.patch(), "solid": null, "grass": true}
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		Assets.dune_plumes(st, Vector3(i * 0.12 - 0.12, 0, (i % 2) * 0.12), rng)
	st.index()
	# One sprig has a stem and seven spikes, each made of six triangles.
	result.reed = {"mesh": _tuft_lods(st, 8 * 6), "solid": null, "grass": true}
	return result


## GodotGrass 3785bec8 grass_high.obj, with Godot's UV orientation.
## Copyright (c) 2024 Ethan Truong. See assets/shaders/environment/GodotGrass.LICENSE.txt.
static func meadow_floor(shadow_only := false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.BACK)
	var widths := [0.05, 0.0475, 0.0425, 0.034167, 0.023333]
	# Retain the last bend near the tip where wind curvature is strongest.
	# Filtered shadows need only the planted base and wind-driven tip.
	var rows := [0] if shadow_only else [0, 2, 4]
	for ring in rows.size():
		var row: int = rows[ring]
		for side in 2:
			st.set_uv(Vector2(side, 1.0 - row * 0.2))
			st.add_vertex(Vector3((side * 2 - 1) * widths[row], row * 0.15, 0))
		if ring > 0:
			for index in [0, 3, 1, 0, 2, 3]:
				st.add_index((ring - 1) * 2 + index)
	st.set_uv(Vector2.ZERO)
	st.add_vertex(Vector3.UP * 0.75)
	for index in [0, 2, 1]:
		st.add_index((rows.size() - 1) * 2 + index)
	return st.commit()


## Four segments with paired pinnae. Keep the entire arch at reduced LOD.
static func _fern() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var root := PINE.darkened(0.29).srgb_to_linear()
	var tip := MOSS.lightened(0.23).srgb_to_linear()
	for i in 9:
		var axis := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4)
		var side := axis.cross(Vector3.UP)
		var reach := axis * (0.49 - i * 0.038)
		var start := Vector3.ZERO
		for j in 4:
			var t := (j + 1) * 0.25
			var end := reach * t + Vector3.UP * (sin(t * 2.57) * 0.31 + i * t * 0.032)
			var mid := start.lerp(end, 0.5)
			var green := root.lerp(tip, t * 0.85)
			for sign_value: int in [-1, 1]:
				var wing := side * sign_value
				var rib := wing * 0.009
				Assets._face(st, start, end, mid + rib, root, green, green)
				for k in 2:
					var base := start.lerp(end, k * 0.5)
					var point := base + wing * (0.108 - 0.054 * t) + (end - start) * 0.65
					Assets._face(st, base, base + (end - start) * 0.52, point, green, green, tip)
			start = end
	st.index()
	return _tuft_lods(st, 24)


## Keep complete blades and reed sprigs. Native mesh LOD picks
## the index buffer from projected error without rebuilding instances.
static func _tuft_lods(st: SurfaceTool, triangles: int) -> ArrayMesh:
	var arrays := st.commit_to_arrays()
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var lods := {}
	for stride in [2, 4]:
		var subset := PackedInt32Array()
		var offset := 0
		var part := 0
		while offset < indices.size():
			var length := 3 * triangles
			if part % stride == 0:
				subset.append_array(indices.slice(offset, offset + length))
			offset += length
			part += 1
		lods[0.018 if stride == 2 else 0.044] = subset
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods)
	return mesh


## Broken bedrock follows the strike of the slope. Each group shares a buried
## base. Adjacent flakes split along the same tilted plane at different heights.
static func _outcrop(index: int, rng: RandomNumberGenerator) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_uv(Vector2(0, 1))
	var tint := STONE.lerp(COOL, 0.27 + 0.14 * index).lerp(ASH, 0.24)
	var height: float = [0.58, 0.84, 1.32][index]
	var lean := Vector3(0.18 * (1 - index), 0, -0.24)
	_flake(st, Vector3.ZERO, Vector3(1.03, height, 0.61), lean, tint, rng)
	for side: int in [-1, 1]:
		var foot := Vector3(side * rng.randf_range(0.39, 0.66), -0.08, rng.randf_range(0.28, 0.44))
		var span := Vector3(0.58, height * rng.randf_range(0.44, 0.88), 0.43)
		_flake(st, foot, span, lean, tint.lerp(COOL, rng.randf_range(0.0, 0.32)), rng)
	st.index()
	return st.commit()


static func _flake(st: SurfaceTool, origin: Vector3, span: Vector3, lean: Vector3, tint: Color,
		rng: RandomNumberGenerator) -> void:
	var n := rng.randi_range(6, 9)
	var foot := PackedVector3Array()
	var shoulder := PackedVector3Array()
	var ridge := PackedVector3Array()
	var top := origin + lean + Vector3.UP * span.y
	for j in n:
		var angle := (j + rng.randf_range(-0.21, 0.21)) * TAU / n
		var arm := Vector3(cos(angle), 0, sin(angle)) * span * rng.randf_range(0.76, 1.06)
		foot.append(origin + arm + Vector3.DOWN * 0.76)
		shoulder.append(origin + arm + lean * 0.32 + Vector3.UP * span.y * rng.randf_range(0.08, 0.39))
		var edge := arm * rng.randf_range(0.37, 0.73)
		edge.y = (edge.x * 0.23 - edge.z * 0.31 - rng.randf_range(0.12, 0.22)) * span.y
		ridge.append(top + edge)
	var face := tint.srgb_to_linear()
	var cap := tint.lerp(ASH, 0.44).srgb_to_linear()
	var dark := tint.darkened(0.19).srgb_to_linear()
	for j in n:
		var k := (j + 1) % n
		_facet(st, foot[j], foot[k], shoulder[k], dark)
		_facet(st, foot[j], shoulder[k], shoulder[j], dark)
		_facet(st, shoulder[j], shoulder[k], ridge[k], face)
		_facet(st, shoulder[j], ridge[k], ridge[j], face)
		_facet(st, ridge[j], ridge[k], top, cap)
		_facet(st, foot[k], foot[j], origin + Vector3.DOWN * 0.76, dark)


static func _facet(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	st.set_normal((c - a).cross(b - a).normalized())
	st.set_color(color)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


static func _shape(faces: PackedVector3Array) -> ConcavePolygonShape3D:
	var solid := ConcavePolygonShape3D.new()
	solid.backface_collision = true
	solid.set_faces(faces)
	return solid
