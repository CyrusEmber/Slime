extends "res://scripts/gen/kingdom_parts.gd"

## Bake the kingdom's timber, branches and foliage once per species. The
## wood triangles are also the collision mesh, leaves move with the wind.
const Assets := preload("res://scripts/environment/islet_assets.gd")
const STONES := ["rock", "scree", "crag"]


static func recipes() -> Dictionary:
	var result := {}
	for species in ["oak", "pine", "hedge"]:
		var kit := new()
		result[species] = kit._plant(species)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9801
	for i in STONES.size():
		var outcrop := _outcrop(i, rng)
		result[STONES[i]] = {"mesh": outcrop, "solid": _shape(outcrop.get_faces()), "grass": false}
	result.grass = {"mesh": Assets.grass_tuft(12), "solid": null, "grass": true}
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		Assets.dune_plumes(st, Vector3(i * 0.12 - 0.12, 0, (i % 2) * 0.12), rng)
	st.index()
	result.reed = {"mesh": st.commit(), "solid": null, "grass": true}
	return result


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


func _plant(species: String) -> Dictionary:
	_random.seed = species.hash()
	match species:
		"pine":
			_pine()
		"oak":
			_oak()
		"hedge":
			for i in 11:
				var dir := Vector2.from_angle(2.4 * i) * sqrt(i * 0.024)
				var p := Vector3(dir.x, 0, dir.y)
				var h := _random.randf_range(0.13, 0.36) * (1.1 - dir.length())
				_rock(p + Vector3.UP * h * 0.48, Vector3(0.33, 1.37 * h, 0.26), MOSS if i % 3 else PINE)
				if i % 3:
					_rock(p + Vector3.UP * (h + 0.015), Vector3(0.122, 0.12, 0.115), GOLD if i % 2 else PARCHMENT)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var timber := PackedVector3Array()
	for key: String in _groups:
		var group: Dictionary = _groups[key]
		var hard := key.ends_with("_cap")
		var faces: PackedVector3Array = group.mesh.get_faces()
		for i in group.poses.size():
			var transform: Transform3D = group.poses[i]
			var piece := transform * faces
			if hard:
				timber.append_array(piece)
			for j in range(0, piece.size(), 3):
				var normal := (piece[j + 2] - piece[j]).cross(piece[j + 1] - piece[j]).normalized()
				st.set_normal(normal)
				st.set_color(group.tints[i])
				for k in 3:
					var point := piece[j + k]
					st.set_uv(Vector2(0.0 if hard else minf(point.y * 0.064, 0.35), 0))
					st.add_vertex(point)
	st.index()
	return {"mesh": st.commit(), "solid": _shape(timber) if not timber.is_empty() else null, "grass": false}


static func _shape(faces: PackedVector3Array) -> ConcavePolygonShape3D:
	var solid := ConcavePolygonShape3D.new()
	solid.backface_collision = true
	solid.set_faces(faces)
	return solid


func _oak() -> void:
	var fork := Vector3(0.12, 1.96, -0.13)
	_taper(Vector3.DOWN * 0.53, fork, 0.61, OAK)
	_taper(fork, Vector3(-0.18, 4.17, 0.11), 0.38, OAK)
	for i in 7:
		var turn := Basis(Vector3.UP, i * 2.4)
		var radius := 0.58 + (i % 3) * 0.44
		var crown := turn.z * radius + Vector3.UP * (4.54 - radius * 0.77)
		var branch := fork.lerp(crown, 0.74) + turn.z * 0.26
		_taper(fork, branch, 0.21, OAK)
		_rock(crown, Vector3(2.03, 1.51, 1.98), PINE)
		_rock(crown + turn * Vector3(-0.32, 0.53, 0.42), Vector3(1.37, 1.13, 1.44), MOSS)
		_rock(crown + turn * Vector3(0.61, 0.14, 0.64), Vector3(1.06, 0.75, 1.12), MOSS.lerp(PINE, 0.61))
	_rock(Vector3.UP * 4.87, Vector3(1.94, 1.17, 1.85), MOSS)


func _pine() -> void:
	_taper(Vector3.DOWN * 0.65, Vector3.UP * 5.13, 0.53, OAK)
	for i in 4:
		var p := Vector3.UP * (2.58 + i * 1.04)
		var r := 1.48 - i * 0.23
		_put("spire", p + Vector3.UP * 0.21, Vector3(2 * r, 2.94, 2 * r), _tone(PINE))
		for j in 6:
			var turn := Basis(Vector3.UP, j * PI / 3 + i * 2.4)
			var end := turn.z * r * 0.68
			_put("rock", p + end - Vector3.UP * 0.72, Vector3(0.71 * r, 0.59, 1.13 * r),
					_tone(PINE.lerp(MOSS, 0.16 + i * 0.07)), MASONRY, turn * Basis(Vector3.RIGHT, 0.38))
