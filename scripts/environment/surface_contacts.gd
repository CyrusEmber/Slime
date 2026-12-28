extends Node

## Two halves of one camera-local atlas. A lifted foot above a planted one
## must not prevent the lower contact from reaching short blades.
const SIDE := 256
const PITCH := 0.1
const WIDTH := SIDE * PITCH
const GROUP := &"surface_walkers"
const Ripples := preload("res://scripts/render/street_ripples.gd")
const Shape := Ripples.Impacts.Shape

var field := Image.create(SIDE, SIDE * 2, false, Image.FORMAT_RGBAH)
var corner := Vector2.ZERO
var _texture: ImageTexture
var _materials: Array[ShaderMaterial] = []
var _active := false
var _ripples: Ripples
var _source := 0
var _ground := 0.0


func bind(library: RefCounted, ripples: Ripples) -> void:
	_ripples = ripples
	process_priority = 100
	_texture = ImageTexture.create_from_image(field)
	for id in ["beach_sedge", "valley_meadow"]:
		if library.has_material(id):
			var material: ShaderMaterial = library.get_material(id)
			material.set_shader_parameter("grass_feet", _texture)
			_materials.append(material)


func prepare_presentation() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera:
		var was_active := _active
		collect(camera.global_position)
		_publish_grass(was_active)


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var was_active := _active
	_ripples.advance(delta)
	collect(camera.global_position)
	_ripples.publish(self, camera.global_position)
	_publish_grass(was_active)


func _publish_grass(was_active: bool) -> void:
	if _active:
		_texture.update(field)
	if _active or was_active:
		var area := Vector3(corner.x, corner.y, 1.0 / WIDTH if _active else 0.0)
		for material in _materials:
			material.set_shader_parameter("grass_feet_area", area)


func collect(eye: Vector3) -> void:
	if _active:
		field.fill(Color.TRANSPARENT)
	_active = false
	corner = Vector2(eye.x, eye.z).snappedf(PITCH) - Vector2.ONE * WIDTH * 0.5
	var world := get_viewport().find_world_3d()
	for actor: Node3D in get_tree().get_nodes_in_group(GROUP):
		if not actor.is_visible_in_tree() or actor.get_world_3d() != world:
			continue
		var offset := actor.global_position - eye
		if absf(offset.x) < WIDTH * 0.5 + 2.0 and absf(offset.z) < WIDTH * 0.5 + 2.0:
			# Sole order is stable within each rig, including lifted feet.
			_source = actor.get_instance_id() * 16
			_ground = actor.global_position.y
			actor.surface_contacts(self)


func boot(pose: Transform3D) -> void:
	stamp(pose * Vector3(0, -0.08, 0.055), 0.34 * pose.basis.x.length())


func stamp(sole: Vector3, reach: float, support := 1.0, shape := Shape.BOOT) -> void:
	var planted := support > 0.65 and sole.y <= _ground + 0.065
	if _ripples and _ripples.enabled:
		_ripples.impacts.foot(_source, sole, reach * 0.52, planted, shape)
		_source += 1
	# The shader tests each vertex against the sole height in both layers.
	var row := 0 if planted else SIDE
	if reach <= 0.0:
		return
	var center := Vector2(sole.x, sole.z) - corner
	var data := Color(center.x, sole.y, center.y, reach)
	var lo := Vector2i(((center - Vector2.ONE * reach) / PITCH).floor()).maxi(0)
	var hi := Vector2i(((center + Vector2.ONE * reach) / PITCH).ceil()).mini(SIDE)
	for y in range(lo.y, hi.y):
		for x in range(lo.x, hi.x):
			var cell := (Vector2(x, y) + Vector2.ONE * 0.5) * PITCH
			var d := cell.distance_squared_to(center)
			if d > (reach + PITCH * 0.71) ** 2:
				continue
			var other := field.get_pixel(x, y + row)
			if other.a > 0.0 and d * other.a * other.a >= cell.distance_squared_to(
					Vector2(other.r, other.b)) * reach * reach:
				continue
			field.set_pixel(x, y + row, data)
			_active = true
