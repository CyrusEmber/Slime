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
	result.grass = {"mesh": _meadow(false), "solid": null, "grass": true}
	result.bloom = {"mesh": _meadow(true), "solid": null, "grass": true}
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		Assets.dune_plumes(st, Vector3(i * 0.12 - 0.12, 0, (i % 2) * 0.12), rng)
	st.index()
	result.reed = {"mesh": st.commit(), "solid": null, "grass": true}
	return result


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
		var tip := foot + axis * rng.randf_range(0.05, 0.19) + Vector3.UP * h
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
	return st.commit()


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
	for group: Dictionary in _groups.values():
		var faces: PackedVector3Array = group.mesh.get_faces()
		for i in group.poses.size():
			var transform: Transform3D = group.poses[i]
			var piece := transform * faces
			for j in range(0, piece.size(), 3):
				var normal := (piece[j + 2] - piece[j]).cross(piece[j + 1] - piece[j]).normalized()
				st.set_normal(normal)
				st.set_color(group.tints[i])
				for k in 3:
					var point := piece[j + k]
					st.set_uv(Vector2(minf(point.y * 0.064, 0.35), 0))
					st.add_vertex(point)
	st.index()
	return {"mesh": st.commit(), "solid": null, "grass": false}


static func _shape(faces: PackedVector3Array) -> ConcavePolygonShape3D:
	var solid := ConcavePolygonShape3D.new()
	solid.backface_collision = true
	solid.set_faces(faces)
	return solid
