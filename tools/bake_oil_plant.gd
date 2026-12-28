extends SceneTree

## Paired golden flowers above the two existing collection anchors.
const Plant := preload("res://scripts/environment/harvest_lod.gd")
const BUDGET := [12000, 5000, 1800, 450]
var surface: SurfaceTool
var lod: int


func _initialize() -> void:
	var model := Plant.Model.new()
	var material := ShaderMaterial.new()
	material.shader = Plant.SURFACE
	for level in 4:
		lod = level
		surface = SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_material(material)
		_build()
		surface.generate_normals()
		surface.index()
		var mesh := surface.commit()
		var faces := mesh.get_faces().size() / 3
		print("Oil plant ", level, " triangles ", faces, " bounds ", mesh.get_aabb())
		if faces <= 0 or faces > BUDGET[level]:
			quit(1)
			return
		model.bases.append(mesh)
	var source := Plant.Model.new()
	source.bases.append(model.bases[0])
	for pair in [[source, Plant.HIGH], [model, Plant.DATA]]:
		var path: String = pair[1] % "plant_oil_fruit"
		if ResourceSaver.save(pair[0], path, ResourceSaver.FLAG_COMPRESS) != OK:
			quit(1)
			return
		var saved := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as Plant.Model
		if not saved or saved.bases.size() != pair[0].bases.size():
			quit(1)
			return
	quit()


func _strip(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color, slot: int) -> void:
	var pigment := tint.srgb_to_linear()
	pigment.a = slot / 255.0
	surface.set_color(pigment)
	for v: Vector3 in [a, b, c, c, b, d]:
		surface.add_vertex(v)


func _stem(a: Vector3, b: Vector3, width: float) -> void:
	var axis := (b - a).normalized()
	var u := axis.cross(Vector3.FORWARD).normalized()
	var sides: int = [7, 5, 4, 3][lod]
	for j in sides:
		var p := u.rotated(axis, j * TAU / sides) * width
		var q := u.rotated(axis, (j + 1) * TAU / sides) * width
		_strip(a + p, a + q, b + p * 0.76, b + q * 0.76, Color("797038"), 6)


func _leaf(start: Vector3, axis: Vector3, size: float, rise: float) -> void:
	var steps: int = [10, 6, 4, 2][lod]
	var side := axis.cross(Vector3.UP)
	var prev := start
	var span := 0.012
	for j in steps:
		var t := float(j + 1) / steps
		var lift := t * rise + sin(t * PI) * 0.24
		var tip := start + (axis * t + Vector3.UP * lift) * size
		var width := size * (0.008 + 0.24 * pow(maxf(0.0, sin(t * PI)), 0.78) * (1.16 - t * 0.38))
		var tint := Color("375731").lerp(Color("90a544"), t)
		for sign_value: float in [-1.0, 1.0]:
			var edge := side * sign_value + Vector3.DOWN * 0.36
			_strip(prev, prev + edge * span, tip, tip + edge * width, tint, 0)
		prev = tip
		span = width


func _flower(top: Vector3, size: float, lean: float) -> void:
	var steps: int = [9, 5, 3, 2][lod]
	var normal := Vector3(lean * 0.55, 0.74, 0.54).normalized()
	var across := normal.cross(Vector3.FORWARD).normalized()
	var petals := 7 if lod == 3 else 12
	for i in petals:
		var dir := across.rotated(normal, TAU * i / 7.0 + (0.38 if i >= 7 else 0.0))
		var side := normal.cross(dir)
		var length := size * (0.67 if i < 7 else 0.45)
		var prev := top
		var span := 0.022
		for j in steps:
			var t := float(j + 1) / steps
			var cup := (0.50 if i < 7 else 0.83) * t - 0.38 * t * t
			var tip := top + (dir * t + normal * cup) * length
			var width := length * (0.046 + 0.30 * pow(maxf(0, sin(t * PI)), 0.58))
			var tint := Color("ba5420").lerp(Color("ffdb64"), smoothstep(0.12, 0.84, t))
			for s: float in [-1.0, 1.0]:
				var edge := side * s + normal * 0.24
				_strip(prev, prev + edge * span, tip, tip + edge * width, tint, 2)
			span = width
			prev = tip
	_stem(top, top + normal * 0.11, 0.12)


func _build() -> void:
	var fork := Vector3(0.02, 0.86, 0.0)
	_stem(Vector3.DOWN * 0.1, fork, 0.072)
	for j in (6 if lod == 3 else 11):
		var dir := Vector3.RIGHT.rotated(Vector3.UP, j * 2.4)
		_leaf(Vector3.UP * (0.13 + j * 0.065), dir, 1.04 - j * 0.044, 0.17 + 0.07 * j)
	for s: float in [-1.0, 1.0]:
		var arm := Vector3(0.29 * s, 1.73 + s * 0.16, 0.05)
		var arch := arm + Vector3(0.22 * s, 0.28, 0.12)
		var end := arch + Vector3(0.16 * s, 0.10, 0.15)
		_stem(fork, arm, 0.048)
		_stem(arm, arch, 0.034)
		_stem(arch, end, 0.028)
		_leaf(arm, Vector3(-0.7 * s, 0, -0.7), 0.53, 0.8)
		_leaf(arch, Vector3(s, 0, -0.2), 0.48, 0.35)
		_flower(end, 0.69 - 0.07 * s, s)
