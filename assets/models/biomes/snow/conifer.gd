@tool
extends StaticBody3D

const Brush := preload("res://assets/models/biomes/snow/brush.gd")
const BARK := Color("725042")
const GREEN := Color("376552")
const SNOW := Color("d0e4ed")
var species: String
var variant_name: String
var loaded := false
var shelter := Vector3.ZERO
var crown := Node3D.new()
var coating := MeshInstance3D.new()
var _fall := 0.0
var _clock := 0.0


func _init(id: String, variant: int, cache: Dictionary) -> void:
	species = id
	variant_name = "%s_%d" % [id, variant]
	var key := "%s%d" % [id, variant]
	if not cache.has(key):
		cache[key] = _build(variant)
	var model: Dictionary = cache[key]
	var trunk := MeshInstance3D.new()
	trunk.mesh = model.wood
	add_child(trunk)
	add_child(crown)
	var leaves := MeshInstance3D.new()
	leaves.mesh = model.leaves
	crown.add_child(leaves)
	coating.mesh = model.snow
	crown.add_child(coating)
	loaded = id == "spruce"
	shelter = model.shelter
	for beam in model.beams:
		var node := CollisionShape3D.new()
		var shape := CapsuleShape3D.new()
		var delta: Vector3 = beam.b - beam.a
		shape.radius = beam.r
		shape.height = delta.length() + 2 * shape.radius
		node.shape = shape
		node.position = (beam.a + beam.b) * 0.5
		node.quaternion = Quaternion(Vector3.UP, delta.normalized())
		add_child(node)


func _wood(brush: Brush, beams: Array, a: Vector3, b: Vector3, r: float, tip: float) -> void:
	brush.tube(a, b, r, tip, BARK)
	beams.append({"a": a, "b": b, "r": (r + tip) * 0.5})


func _build(v: int) -> Dictionary:
	var scrub := species == "dwarf_pine"
	var fir := species == "fir"
	var wood := Brush.new()
	var needles := Brush.new()
	var snow := Brush.new()
	var beams := []
	var h: float = (1.65 if scrub else (7.2 if fir else 6.2)) * [0.92, 1.05, 1.0][v]
	var tiers := 4 if scrub else (8 if fir else 7)
	var radius := 0.105 if scrub else 0.21
	var last := Vector3.DOWN * 0.15
	for i in 5:
		var angle := TAU * i / 5 + v
		_wood(wood, beams, Vector3.UP * radius, Vector3(cos(angle), -0.04, sin(angle)) * radius * 3,
				radius * 0.56, 0.032)
	for i in tiers:
		var t := float(i) / tiers
		var base := 0.36 if fir else (0.29 if scrub else 0.25)
		var joint := Vector3.UP * h * lerpf(base, 1.0, t)
		joint.x = (0.95 * (t + 0.3) + 0.19 * sin(8 * t + v)) if scrub else (v - 1) * t * 0.29
		joint.z = sin(5 * t + v) * (0.25 if scrub else 0.06)
		var thick := radius * (1 - 0.8 * t)
		_wood(wood, beams, last, joint, thick, thick * 0.85)
		last = joint
		var count := (4 if scrub else 8) - int(3 * t) + v % 2
		for j in count:
			var angle := TAU * j / count + i * 2.4 + v * 0.63
			var dir := Vector3(cos(angle), 0, sin(angle))
			var reach := (0.77 if scrub else 1.56) * (1 - t * 0.78) * (0.93 + 0.12 * sin(j * 6.7 + v))
			var tip := joint + dir * reach
			tip.y += reach * (0.42 if scrub else (0.06 if fir else -0.29))
			if scrub:
				tip.x += 0.32
			var end := joint.lerp(tip, 0.8)
			_wood(wood, beams, joint, end, thick * 0.42, thick * 0.16)
			var width := reach * (0.29 if fir else 0.36)
			var tone := GREEN.lightened(t * 0.13 + 0.038 * (j % 3))
			for side: int in [-1, 0, 1]:
				var fan := tip + dir.cross(Vector3.UP) * width * side * 0.79
				fan.y -= 0.16 * reach if not fir else 0.03
				needles.tube(joint.lerp(tip, 0.35), fan, width * 0.76, 0, tone, 6)
			var cap := joint.lerp(tip, 0.48) + Vector3.UP * width * 0.48
			snow.oval(cap, Vector3(width, width * 0.49, width), SNOW, 0, 7, 4)
	var top := last + Vector3.UP * (h - last.y)
	_wood(wood, beams, last, top, radius * 0.2, 0.01)
	needles.tube(last - Vector3.UP * 0.2, top, 0.34, 0, GREEN.lightened(0.19))
	snow.tube(last.lerp(top, 0.4), top + Vector3.UP * 0.06, 0.19, 0, SNOW)
	return {"wood": wood.bake(), "leaves": needles.bake(), "snow": snow.bake(),
			"beams": beams, "shelter": Vector3(-0.95 if scrub else 1.1, 0, 0)}


func strike() -> bool:
	if not loaded:
		return false
	loaded = false
	_fall = 0.01
	return true


func replenish() -> void:
	if species == "spruce":
		loaded = true
		_fall = 0.0
		coating.position.y = 0
		coating.visible = true


func advance(delta: float) -> void:
	_clock += delta
	crown.rotation.z = 0.009 * sin(1.7 * _clock + position.x)
	if _fall > 0:
		_fall += delta
		coating.position.y = -4.9 * _fall * _fall
		if _fall > 0.45:
			coating.visible = false
			_fall = 0
