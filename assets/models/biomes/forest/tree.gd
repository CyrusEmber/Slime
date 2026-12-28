@tool
extends StaticBody3D

const Brush := preload("res://assets/models/biomes/forest/brush.gd")
const Nut := preload("res://scripts/biomes/forest/nut.gd")
var fruit: Array[Nut] = []
var supports := PackedVector3Array()
var species: String
var _wood := Brush.new()
var _leaves := Brush.new()


func build(id: String, variant: int, ravine: bool, cache: Dictionary) -> void:
	species = id
	var key := "%s/%s/%s" % [id, variant, ravine]
	_wood.cached = cache.has(key)
	_leaves.cached = cache.has(key + "/leaves")
	var oak := id == "ancient_oak"
	var beech := id == "beech"
	var bark := Brush.RIDGE.lerp(Color.GRAY, 0.85) if beech else Brush.BARK
	var lean: float = [0.04, -0.67, 0.36][variant]
	var base := Vector3.ZERO
	var radius := 0.39 if beech else 0.47
	if oak:
		base.y = 2.35
		radius = 0.83
		_arch(base, ravine)
	var collar := Vector3(lean * 0.3, 3.25 if oak else 2.05, 0)
	if id == "chestnut":
		var elbow := Vector3(-lean * 0.3, 1.15, 0.14)
		_wood.stroke(base - Vector3.UP * 0.2, elbow, radius, 0.4, bark, self)
		_wood.stroke(elbow, collar, 0.42, 0.36, bark.lightened(0.06), self)
	else:
		_wood.stroke(base - Vector3.UP * 0.2, collar, radius, radius * 0.84, bark, self)
	var top := Vector3(lean, (7.1 if oak else 6.55 if beech else 5.15) - variant * 0.36, 0.18)
	_wood.stroke(collar, top, radius * 0.87, 0.21, bark, self)
	var spread := (3.55 if oak else 2.5 if beech else 2.1) + 0.26 * variant
	for i in 6 + variant:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, i * 2.39996 + variant * 0.72)
		var fork := collar.lerp(top, (i + 0.3) / (7 + variant))
		var knee := fork + dir * spread * 0.48 + Vector3.UP * (0.35 if oak else 1.1)
		var end := knee + dir * spread * (0.44 + 0.09 * sin(i * 5.1)) + Vector3.UP * 0.42
		_wood.stroke(fork, knee, radius * 0.54, 0.18, bark, self)
		_wood.stroke(knee, end, 0.19, 0.085, bark, self)
		supports.append(knee + Vector3.UP * 0.18)
		_crown(end, spread * 0.57, i)
		if id == "chestnut" and i < 4:
			_husk(end, i != 0, cache)
	_crown(top + Vector3.UP * 0.68, spread * 0.72, variant)
	if beech:
		for i in 28:
			var at := Vector3(0.43 + (i % 6) * 0.21, 0.016, 0).rotated(Vector3.UP, i * 2.4)
			_wood.oval(at, Vector3(0.05, 0.012, 0.095), Brush.RIDGE.darkened(i % 4 * 0.1), 0.1, 5)
	_instance(self, _wood, key, cache)
	_instance(self, _leaves, key + "/leaves", cache, true)
	_wood = null
	_leaves = null


func _instance(host: Node3D, brush: Brush, key: String, cache: Dictionary, wind := false) -> void:
	if not cache.has(key):
		cache[key] = brush.finish(wind)
	var piece := MeshInstance3D.new()
	piece.mesh = cache[key]
	host.add_child(piece)


func _arch(base: Vector3, ravine: bool) -> void:
	for side in [-1.0, 1.0]:
		var foot := Vector3(side * 1.29, -0.25, 0)
		var joint := Vector3(side * 1.04, 1.68, 0.1 * side)
		_wood.stroke(foot, joint, 0.66, 0.46, Brush.BARK, self)
		_wood.stroke(joint, base, 0.48, 0.77, Brush.BARK, self)
		_wood.oval(joint, Vector3(0.47, 0.52, 0.44), Brush.BARK)
		for i in 7:
			var arc := Vector3(side * sin(i * 0.49), 0, cos(i * 0.49))
			var start := foot + arc * 0.61
			var end := joint + arc * 0.42
			_wood.stroke(start, end, 0.105, 0.067, Brush.BARK.lightened(0.046), null, 5)
			_wood.stroke(end, base + arc * 0.76, 0.073, 0.046, Brush.BARK, null, 5)
		for z in [-1.0, 1.0]:
			var toe := Vector3(side * 1.5, -0.12, z * 1.34)
			_wood.stroke(toe, joint, 0.23, 0.36, Brush.BARK, self)
			_wood.oval(toe.lerp(joint, 0.37), Vector3(0.33, 0.23, 0.42), Brush.SHADE)
		for i in 4:
			_wood.oval(Vector3(side * 1.41, 0.78 + i * 0.17, 0.15 * sin(i * 2.1)),
					Vector3(0.24 - i * 0.02, 0.05, 0.2), Brush.RIDGE)
	if ravine:
		_wood.stroke(Vector3(1.92, 0.12, -0.94), Vector3(1.92, 0.22, 0.94),
				0.19, 0.15, Brush.BARK, self)


func _crown(at: Vector3, width: float, index: int) -> void:
	var flat := species == "beech"
	var tone := Brush.SHADE.lerp(Brush.MOSS, 0.26 + 0.16 * cos(index * 2.4))
	for i in 7:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4 + index)
		var center := at + dir * width * 0.53 + Vector3.UP * (0.54 + 0.22 * sin(i * 7.1))
		_leaves.stroke(at, center, 0.065, 0.018, Brush.BARK, null, 5)
		_leaves.oval(center, Vector3(0.68, 0.29 if flat else 0.48, 0.61) * width,
				tone.lightened(i * 0.014), sin(i) * 0.22, 8)
		if species != "chestnut":
			var edge := center + dir * width * 0.52 - Vector3.UP * width * 0.15
			_leaves.oval(edge, Vector3(0.32, 0.13 if flat else 0.23, 0.39) * width,
					tone.lightened(0.025), sin(i * 5.4) * 0.2, 7)
		if species == "chestnut":
			for j in 5:
				var tip := dir.rotated(Vector3.UP, (j - 2) * 0.42)
				_leaves.stroke(center + tip * 0.48, center + tip * 1.18 - Vector3.UP * 0.21,
						0.17, 0.0, tone, null, 5)


func _husk(at: Vector3, ripe: bool, cache: Dictionary) -> void:
	var center := at - Vector3.UP * 0.19
	var color := Brush.RIDGE if ripe else Brush.MOSS
	_wood.oval(center, Vector3(0.14, 0.1, 0.14), color)
	for i in 16:
		var dir := Vector3(1, sin(i * 1.5), 0).rotated(Vector3.UP, i * 2.4).normalized()
		_wood.stroke(center + dir * 0.09, center + dir * 0.2, 0.032, 0, color, null, 4)
	var item := Nut.new()
	item.position = center - Vector3.UP * 0.11
	item.ripe = ripe
	add_child(item)
	var shell := Brush.new()
	shell.cached = cache.has("nut")
	shell.oval(Vector3.ZERO, Vector3(0.09, 0.085, 0.09), Brush.BARK)
	shell.oval(Vector3.DOWN * 0.056, Vector3(0.07, 0.034, 0.07), Brush.RIDGE)
	_instance(item, shell, "nut", cache)
	fruit.append(item)


func impact() -> Array[Nut]:
	var released: Array[Nut] = []
	for item in fruit:
		if is_instance_valid(item) and item.detach():
			if is_inside_tree():
				item.reparent(get_parent())
			released.append(item)
	return released
