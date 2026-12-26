extends "res://scripts/gen/kingdom_parts.gd"

## Ground cover and stone meshes. Trees use the shared prop recipes.
const Assets := preload("res://scripts/environment/islet_assets.gd")
const STONES := ["rock", "scree", "crag"]


static func recipes() -> Dictionary:
	var result := {"hedge": new()._hedge()}
	var rng := RandomNumberGenerator.new()
	rng.seed = 9801
	for i in STONES.size():
		var outcrop := _outcrop(i, rng)
		result[STONES[i]] = {"mesh": outcrop, "solid": _shape(outcrop.get_faces()), "grass": false}
	result.fern = {"mesh": _fern(), "solid": null, "grass": true}
	result.grass = {"mesh": _meadow(false), "solid": null, "grass": true}
	result.bloom = {"mesh": _meadow(true), "solid": null, "grass": true}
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


## Broad tufts use a bent ribbon per blade, so a patch can span more
## ground than a single folded rosette at the same triangle budget.
static func _meadow(bloom: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4211 if bloom else 931
	var root := PINE.darkened(0.38).srgb_to_linear()
	var green := MOSS.lightened(0.22).srgb_to_linear()
	for i in (18 if bloom else 34):
		var axis := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU)
		var side := axis.cross(Vector3.UP) * rng.randf_range(0.009, 0.021)
		var foot := axis * rng.randf_range(0.02, 0.43)
		var h := rng.randf_range(0.19, 0.44) * (1.0 - foot.length())
		var tip := foot + axis * rng.randf_range(0.05, 0.19) + Vector3.RIGHT * (h * 0.23) + Vector3.UP * h
		var mid := foot.lerp(tip, 0.36) + Vector3.UP * h * 0.21
		var end := green.lerp(PARCHMENT.srgb_to_linear(), pow(rng.randf(), 5) * 0.65)
		Assets._face(st, foot - side, foot + side, mid + side, root, root, green)
		Assets._face(st, foot - side, mid + side, mid - side, root, green, green)
		Assets._face(st, mid - side, mid + side, tip, green, green, end)
	if bloom:
		for i in 4:
			var axis := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4)
			var foot := axis * sqrt(i * 0.018)
			var head := foot + Vector3.UP * rng.randf_range(0.28, 0.47) + axis * 0.08
			var side := axis.cross(Vector3.UP) * 0.005
			Assets._face(st, foot - side, foot + side, head + side, root, root, green)
			Assets._face(st, foot - side, head + side, head - side, root, green, green)
			var face := Basis(Vector3.UP, i * 2.4) * Basis(Vector3.FORWARD, 0.72)
			var petal := PARCHMENT.lightened(0.62).srgb_to_linear() if i % 3 else GOLD.srgb_to_linear()
			var heart := GOLD.darkened(0.22).srgb_to_linear()
			for j in 6:
				var ray := face * Vector3.RIGHT.rotated(Vector3.UP, TAU * j / 6)
				var wing := ray.cross(face.y) * 0.017
				var tip := head + ray * 0.055 + face.y * 0.017
				var mid := head + ray * 0.037 + face.y * 0.006
				Assets._face(st, head, mid - wing, mid + wing, heart, petal, petal)
				Assets._face(st, mid - wing, tip - wing * 0.58, mid + wing, petal, petal, petal)
				Assets._face(st, mid + wing, tip - wing * 0.58, tip + wing * 0.58, petal, petal, petal)
	st.index()
	return _tuft_lods(st, 3, 18 if bloom else 34)


## Keep complete blades, flowers and reed sprigs. Native mesh LOD picks
## the index buffer from projected error without rebuilding instances.
static func _tuft_lods(st: SurfaceTool, triangles: int, blades := 0) -> ArrayMesh:
	var arrays := st.commit_to_arrays()
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var lods := {}
	for stride in [2, 4]:
		var subset := PackedInt32Array()
		var offset := 0
		var part := 0
		while offset < indices.size():
			# A bloom has a two-triangle stalk and six three-triangle petals.
			var length := 3 * (20 if blades > 0 and part >= blades else triangles)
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


func _hedge() -> Dictionary:
	_random.seed = "hedge".hash()
	for i in 11:
		var dir := Vector2.from_angle(2.4 * i) * sqrt(i * 0.024)
		var p := Vector3(dir.x, 0, dir.y)
		var h := _random.randf_range(0.13, 0.36) * (1.1 - dir.length())
		_rock(p + Vector3.UP * h * 0.48, Vector3(0.33, 1.37 * h, 0.26), MOSS if i % 3 else PINE)
		if i % 3:
			_rock(p + Vector3.UP * (h + 0.015), Vector3(0.122, 0.12, 0.115), GOLD if i % 2 else PARCHMENT)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lods := {0.042: PackedInt32Array(), 0.105: PackedInt32Array()}
	var offset := 0
	for group: Dictionary in _groups.values():
		var faces: PackedVector3Array = group.mesh.get_faces()
		for i in group.poses.size():
			var transform: Transform3D = group.poses[i]
			var piece := transform * faces
			# Keep complete hedge clumps. Always retain the central clump.
			for step in [2, 4]:
				if i % step == 0:
					lods[0.042 if step == 2 else 0.105].append_array(PackedInt32Array(range(offset, offset + piece.size())))
			offset += piece.size()
			for j in range(0, piece.size(), 3):
				var normal := (piece[j + 2] - piece[j]).cross(piece[j + 1] - piece[j]).normalized()
				st.set_normal(normal)
				st.set_color(group.tints[i])
				for k in 3:
					var point := piece[j + k]
					st.set_uv(Vector2(minf(point.y * 0.064, 0.35), 0))
					st.add_vertex(point)
	# Small shoots break up the upper outline only at full detail.
	for i in 36:
		var axis := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4)
		var base := axis * sqrt(i * 0.007) + Vector3.UP * 0.13
		var end := base * 0.61 + axis * 0.21 + Vector3.UP * (0.32 - base.length() * 0.31)
		var green := MOSS.srgb_to_linear()
		var tip := MOSS.lightened(0.26).srgb_to_linear()
		st.set_uv(Vector2.ZERO)
		for j in 5:
			var bud := base.lerp(end, 0.2 * j)
			var ray := axis.rotated(Vector3.UP, j * 2.4)
			var side := ray.cross(Vector3.UP) * 0.045
			var point := bud + ray * 0.13 + Vector3.UP * 0.09
			var mid := bud.lerp(point, 0.5) + Vector3.UP * 0.024
			Assets._face(st, bud, mid + side, mid - side, green, green, tip)
			Assets._face(st, mid - side, mid + side, point, tip, green, tip)
	st.index()
	var arrays := st.commit_to_arrays()
	var full: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for subset: PackedInt32Array in lods.values():
		for i in subset.size():
			subset[i] = full[subset[i]]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods)
	return {"mesh": mesh, "solid": null, "grass": false}


static func _shape(faces: PackedVector3Array) -> ConcavePolygonShape3D:
	var solid := ConcavePolygonShape3D.new()
	solid.backface_collision = true
	solid.set_faces(faces)
	return solid
