extends RefCounted

## Review-only study of https://github.com/riverfjs/stylized-tree
## MTree exports sockets in farthest-first order. Use those as nested
## supports, keeping a small tuft even at the last, crowded sockets.
const GOLDEN_ANGLE := 2.399963
const CORNERS := [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]

var _vertices := 0
var trial := ""
var arms := PackedVector3Array()
var shadow: ArrayMesh
var _cards := SurfaceTool.new()
var _proxy := SurfaceTool.new()
var _rng := RandomNumberGenerator.new()


func build(tips: PackedVector3Array, axes: PackedVector3Array, seed_value: int) -> ArrayMesh:
	var visible := _build_native(tips, axes, seed_value)
	if visible != null and "X" in trial:
		# Replay the other layout's random draws in isolation, so even
		# the per-card colors and wind phases stay identical.
		var donor = get_script().new()
		donor.trial = "" if "C" in trial else "C"
		donor.arms = arms
		if donor.build(tips, axes, seed_value) == null:
			return null
		shadow = donor.shadow
	return visible


func _build_native(tips: PackedVector3Array, axes: PackedVector3Array, seed_value: int) -> ArrayMesh:
	_vertices = 0
	_rng.seed = seed_value
	_cards.begin(Mesh.PRIMITIVE_TRIANGLES)
	if "B" in trial or "D" in trial or "F" in trial:
		_cards.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	if "D" in trial:
		_cards.set_custom_format(1, SurfaceTool.CUSTOM_RGB_FLOAT)
	_proxy.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bounds := AABB(tips[0], Vector3.ZERO)
	for p in tips:
		bounds = bounds.expand(p)
	var heart := bounds.get_center() - Vector3.UP * 0.52
	if "C" in trial:
		if arms.is_empty():
			push_error("Missing MTree branch supports")
			return null
		var tiers := preload("res://tools/mtree_tiers.gd").new()
		tiers.plan(arms, tips, _rng)
		var emit := func(mid: Vector3, center: Vector3, size: Vector3, radial: Vector3):
			var length := _rng.randf_range(0.46, 0.67)
			var side := (mid - center) * Vector3(1, 0, 1)
			var along := (side.normalized() + radial * 0.36 + Vector3.DOWN * 0.24).normalized()
			var across := along.cross(Vector3.UP).normalized().rotated(along, _rng.randf_range(-1.3, 1.3))
			var shade := lerpf(0.60, 1.0, smoothstep(bounds.position.y, bounds.end.y, center.y))
			if trial.begins_with("BCDF"):
				mid += radial * 0.03
			_card(mid, along * length, across, length, center, size, heart, radial, shade, center.y * 3.0)
		var count := tiers.scatter(_rng, emit, 1668)
		print("MTree supports ", arms.size(), " stacks ", tiers.centers.size() / 5, " rejected ", tiers.hidden)
		if count != 1668:
			push_error("Incomplete tiered canopy")
			return null
		for base in range(0, tiers.centers.size(), 5):
			var size := tiers.radii[base]
			_shadow_mass(tiers.centers[base] + Vector3.UP * size.y * 1.7, size * Vector3(0.84, 2.7, 0.84))
		return _finish()
	for i in tips.size():
		var tier := 0 if i < 14 else (1 if i < 46 else 2)
		var radius := Vector3(0.84, 0.60, 0.39)[tier] * _rng.randf_range(0.88, 1.12)
		var size := Vector3(radius, radius * _rng.randf_range(0.49, 0.72), radius * 0.88)
		var center := tips[i] + axes[i].normalized() * 0.12
		var sky := smoothstep(bounds.position.y, bounds.end.y, center.y)
		var shade := lerpf(0.60, 1.0, sky) * _rng.randf_range(0.91, 1.06)
		_mass(center, size, heart, shade, [34, 21, 10][tier])
		_shadow_mass(center, size * 0.80)
	return _finish()


func _finish() -> ArrayMesh:
	var mesh := _cards.commit()
	shadow = mesh if "D" in trial else _proxy.commit()
	return mesh


func _mass(center: Vector3, size: Vector3, heart: Vector3, shade: float, count: int) -> void:
	var phase := _rng.randf_range(0, TAU)
	for j in count:
		var yaw := phase + j * GOLDEN_ANGLE
		var side := Vector3(cos(yaw), 0, sin(yaw))
		var h := 1.0 - 1.78 * (j + 0.5) / count
		var radial := side * sqrt(1.0 - h * h) + Vector3.UP * h
		var mid := center + radial * size * _rng.randf_range(0.59, 0.94)
		var length := _rng.randf_range(0.49, 0.75) * (0.62 + 0.44 * size.x)
		var along := (radial + Vector3.DOWN * 0.24).normalized() * length
		var across := side.cross(Vector3.UP).rotated(along.normalized(), _rng.randf_range(-1.3, 1.3))
		_card(mid, along, across, length, center, size, heart, radial, shade, phase)


func _card(mid: Vector3, along: Vector3, across: Vector3, length: float, center: Vector3,
		size: Vector3, heart: Vector3, radial: Vector3, shade: float, phase: float) -> void:
	var tile := _rng.randi_range(0, 1)
	var light := shade * _rng.randf_range(0.93, 1.07)
	var first := _vertices
	_vertices += 4
	for uv: Vector2 in CORNERS:
		if "B" in trial or "D" in trial or "F" in trial:
			_cards.set_custom(0, Color(mid.x, mid.y, mid.z, length))
		if "D" in trial:
			_cards.set_custom(1, Color(radial.x, radial.y, radial.z))
		var p := mid + along * (uv.x - 0.5) + across * length * (uv.y - 0.5)
		var crown := ((p - heart) * Vector3(0.62, 1.0, 0.62)).normalized()
		var local := ((p - center) / (size * size)).normalized()
		var normal := crown * 0.40 + local * 0.46 + radial * 0.14 + Vector3.UP * 0.34
		_cards.set_normal(radial if trial.begins_with("BCDF") else normal.normalized())
		_cards.set_uv(uv)
		_cards.set_uv2(Vector2(tile, phase))
		var exposure := light * lerpf(0.34, 1.0, smoothstep(-0.8, 0.85, local.y))
		_cards.set_color(Color(exposure, 0.0, 0.0))
		_cards.add_vertex(p)
	for index in [0, 1, 2, 0, 2, 3]:
		_cards.add_index(first + index)


func _shadow_mass(center: Vector3, size: Vector3) -> void:
	for i in 6:
		var a := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 6)
		var b := Vector3.RIGHT.rotated(Vector3.UP, (i + 1) * TAU / 6)
		for p: Vector3 in [a, Vector3.UP, b, b, Vector3.DOWN, a]:
			_proxy.add_vertex(center + size * p)


func bind(batch: MultiMeshInstance3D) -> void:
	var material := ShaderMaterial.new()
	material.shader = preload("res://tools/mtree_crown.gdshader")
	if trial.begins_with("BCDF"):
		material.shader = preload("res://tools/mtree_reference.gdshader")
		material.set_shader_parameter("local_exposure", trial.ends_with("H"))
		batch.extra_cull_margin += 0.8
	elif "A" in trial or "B" in trial:
		var toon := Shader.new()
		toon.code = material.shader.code + "\n#include \"res://tools/mtree_toon.gdshaderinc\"\n"
		material.shader = toon
		material.set_shader_parameter("card_center", "B" in trial)
	if not trial.begins_with("BCDF"):
		material.set_shader_parameter("face_camera", "F" in trial)
	material.set_shader_parameter("sprays", preload("res://assets/textures/oak_sprays.png"))
	batch.material_override = material
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var proxy := MeshInstance3D.new()
	proxy.mesh = shadow
	var shadow_material := ShaderMaterial.new()
	shadow_material.shader = preload("res://tools/mtree_shadow.gdshader")
	if "D" in trial:
		shadow_material.shader = preload("res://tools/mtree_card_shadow.gdshader")
		shadow_material.set_shader_parameter("reference_bias", trial.begins_with("BCDF"))
		proxy.extra_cull_margin = 1.5
	shadow_material.set_shader_parameter("sprays", preload("res://assets/textures/oak_sprays.png"))
	proxy.material_override = shadow_material
	proxy.layers = batch.layers
	proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	proxy.transform = batch.multimesh.get_instance_transform(0)
	batch.add_child(proxy)

