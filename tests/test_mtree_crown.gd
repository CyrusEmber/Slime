extends "res://tests/batch_case.gd"

const Crown = preload("res://tools/mtree_crown.gd")


func _initialize() -> void:
	var tips := PackedVector3Array()
	var axes := PackedVector3Array()
	for i in 98:
		var axis := Vector3.RIGHT.rotated(Vector3.UP, 2.4 * i)
		axes.append(axis)
		tips.append(axis * 2.0 + Vector3.UP * (6.0 - i * 0.025))
	var crown := Crown.new()
	var leaves := crown.build(tips, axes, 6119)
	var data := leaves.surface_get_arrays(0)
	var repeat := crown.build(tips, axes, 6119)
	if leaves.get_faces() != repeat.get_faces() or leaves.get_faces().size() != 3336 * 3:
		_fail("Non-deterministic crown or unexpected card count")
		return
	if crown.shadow.get_faces().size() != 1176 * 3:
		_fail("Expected one low-poly shadow per socket")
		return
	var darkest := 1.0
	var brightest := 0.0
	for color: Color in data[Mesh.ARRAY_COLOR]:
		if color.g != 0.0:
			_fail("Unexpected baked socket occlusion")
			return
		darkest = minf(darkest, color.r)
		brightest = maxf(brightest, color.r)
	if darkest <= 0.0 or darkest >= 0.5 or brightest < 0.99:
		_fail("Expected local tuft exposure variation")
		return
	for normal: Vector3 in data[Mesh.ARRAY_NORMAL]:
		if not normal.is_finite() or absf(normal.length() - 1.0) > 0.001:
			_fail("Invalid layered normal")
			return
	for uv: Vector2 in data[Mesh.ARRAY_TEX_UV2]:
		if uv.x not in [0.0, 1.0]:
			_fail("Card samples outside the two wide tiles")
			return
	var shader := preload("res://tools/mtree_crown.gdshader").code
	for line in shader.split("\n"):
		if line.strip_edges().begins_with("BACKLIGHT") and ("base" in line or "cloud" in line or "ALBEDO" in line):
			_fail("Forward+ already applies pigment and cloud shadow to backlight")
			return
	var native_shadow := crown.shadow.get_faces()
	var tier_shadow := PackedVector3Array()
	var tier_data := []
	var reference := []
	for trial in ["A", "B", "D", "C", "AC", "X", "CX", "CXF", "BCDF", "BCDFH"]:
		crown.trial = trial
		crown.arms = tips.slice(0, 6)
		var variant := crown.build(tips, axes, 6119)
		if variant == null or variant.get_faces().size() != leaves.get_faces().size():
			_fail(trial + " changed the card budget")
			return
		if ("C" in trial) == (variant.get_faces() == leaves.get_faces()):
			_fail(trial + " unexpected geometry")
			return
		if ("D" in trial) != (crown.shadow == variant):
			_fail(trial + " incorrect shadow mesh")
			return
		if trial == "C":
			tier_shadow = crown.shadow.get_faces()
			tier_data = variant.surface_get_arrays(0)
		if "X" in trial:
			var expected := tier_shadow if trial == "X" else native_shadow
			var visible := data if trial == "X" else tier_data
			if tier_shadow == native_shadow or crown.shadow.get_faces() != expected:
				_fail(trial + " did not exchange proxies")
				return
			var actual := variant.surface_get_arrays(0)
			if "F" in trial:
				actual[Mesh.ARRAY_CUSTOM0] = null
			if actual != visible:
				_fail(trial + " changed visible card attributes")
				return
		if trial == "BCDF":
			reference = variant.surface_get_arrays(0)
			var normals: PackedVector3Array = reference[Mesh.ARRAY_NORMAL]
			for i in normals.size():
				if normals[i] != normals[i - i % 4] or not normals[i].is_normalized():
					_fail("Reference card must have a single unit surface normal")
					return
		if trial == "BCDFH" and reference != variant.surface_get_arrays(0):
			_fail("Exposure comparison changed the reference mesh")
			return
		if trial in ["B", "D", "CXF", "BCDF", "BCDFH"]:
			var arrays := variant.surface_get_arrays(0)
			var centers: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM0]
			if centers.size() != 1668 * 4 * 4:
				_fail(trial + " missing card centers")
				return
	print("MTree crown OK")
	_case_done()


func _fail(message: String) -> void:
	push_error(message)
	_case_done(1)
