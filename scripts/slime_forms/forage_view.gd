extends Node3D

const FUR := Color("fff4da")
const LEAF := Color("70a950")

var _rabbit := Node3D.new()
var _head := Node3D.new()
var _cache := Node3D.new()
var _burrow: Vector3
var _phase := 0.0


func setup(burrow: Vector3, leaf: Vector3) -> void:
	_oval(self, burrow, Vector3(0.55, 0.11, 0.48), Color("93664b"))
	_oval(self, burrow + Vector3.UP * 0.06, Vector3(0.39, 0.08, 0.32), Color("49372c"))
	_burrow = burrow
	add_child(_cache)
	_cache.position = leaf
	for side in [-1, 1]:
		var blade := _oval(_cache, Vector3(0.14 * side, 0.055, 0), Vector3(0.32, 0.05, 0.26), LEAF)
		blade.rotation.z = 0.24 * side
	_cache.hide()
	add_child(_rabbit)
	_rabbit.position = burrow
	_rabbit.hide()
	_oval(_rabbit, Vector3(0, 0.24, -0.05), Vector3(0.2, 0.21, 0.29), FUR)
	_oval(_rabbit, Vector3(0, 0.3, -0.34), Vector3.ONE * 0.09, Color.WHITE)
	_rabbit.add_child(_head)
	_head.position = Vector3(0, 0.42, 0.16)
	_oval(_head, Vector3.ZERO, Vector3.ONE * 0.19, FUR)
	_oval(_head, Vector3(0, -0.04, 0.18), Vector3.ONE * 0.032, Color("b66d5a"))
	for side in [-1, 1]:
		_oval(_rabbit, Vector3(0.13 * side, 0.08, 0), Vector3(0.095, 0.08, 0.19), FUR)
		_oval(_head, Vector3(0.115 * side, 0.015, 0.145), Vector3.ONE * 0.032, Color("302d36"))
		var ear := _oval(_head, Vector3(0.09 * side, 0.26, -0.03), Vector3(0.067, 0.21, 0.05), FUR)
		ear.rotation = Vector3(-0.35, 0, -0.18 * side)
		_oval(ear, Vector3(0, 0.05, 0.76), Vector3(0.56, 0.75, 0.27), Color("ebae92"))


func refresh(at: Vector3, eating: bool, adult: bool) -> void:
	_cache.visible = adult
	var motion := at - _rabbit.position
	motion.y = 0.0
	_phase += motion.length() * 5.0
	_rabbit.visible = at != _burrow
	_rabbit.position = at
	if not motion.is_zero_approx():
		_rabbit.rotation.y = atan2(motion.x, motion.z)
		_rabbit.position.y += 0.13 * absf(sin(_phase))
	_head.rotation.x = 0.55 if eating else 0.0


func _oval(host: Node3D, at: Vector3, radii: Vector3, tint: Color) -> MeshInstance3D:
	var shape := SphereMesh.new()
	shape.radial_segments = 12
	shape.rings = 6
	var surface := StandardMaterial3D.new()
	surface.albedo_color = tint
	var part := MeshInstance3D.new()
	part.mesh = shape
	part.material_override = surface
	part.scale = radii * 2.0
	part.position = at
	host.add_child(part)
	return part
