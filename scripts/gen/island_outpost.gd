extends Node3D

## The gate faces the existing berry terrace. All paths are relative to the gate.
const WOOD := Color("503832")
const TRIM := Color("302930")
const SLATE := Color("373645")
const STONE := Color("72665d")
const LIGHT := Color("ffb761")
const DECK_CENTER := Vector3(0, -0.18, -2.4)
const DECK_SIZE := Vector3(8, 0.36, 6.4)
const Brain := preload("res://scripts/ai/island_brain.gd")
const RESIDENT_TREE := preload("res://scripts/ai/resident.tres")

class Resident extends Area3D:
	signal staggered
	var health := 3
	var rest := 0.0
	var brain: BTPlayer

	func water_hit(amount: int, _direction: Vector3) -> void:
		if rest > 0 or collision_layer == 0:
			return
		health = maxi(0, health - amount)
		if health == 0:
			rest = 9.0
			collision_layer = 0
			staggered.emit()


var plans_available := false

var people: Array[Dictionary] = []
var _player: Node3D
var _settings: Dictionary
var _flame: Node3D
var _time := 0.0
var _materials := {}
var _resources: Node3D
var _ring := MeshInstance3D.new()
var _caster: Dictionary = {}
var _remaining := 0.0
var _cooldown := 0.0
var _body_frame := -1
var _center: Vector3
var _inside := false


static func footprint(origin: Vector3, gate_z: float) -> Rect2:
	var corner := origin + Vector3.BACK * gate_z + DECK_CENTER - DECK_SIZE * 0.5
	return Rect2(corner.x, corner.z, DECK_SIZE.x, DECK_SIZE.z)


func setup(player: Node3D, settings: Dictionary, origin: Vector3, resources: Node3D) -> void:
	_player = player
	player.form_changed.connect(func(_id, _body): _body_frame = Engine.get_physics_frames())
	_resources = resources
	_settings = settings
	global_position = origin + Vector3.BACK * float(settings.gate_z)
	_build_camp()
	var circle := TorusMesh.new()
	circle.outer_radius = settings.pulse_radius_m
	circle.inner_radius = circle.outer_radius - 0.07
	_ring.mesh = circle
	_ring.material_override = _materials[LIGHT]
	_ring.hide()
	add_child(_ring)
	_person(Color("74343b"), [Vector3(0, 0, -1.1), Vector3(0, 0, 1.35),
			Vector3(1.75, 0, 2.55), Vector3(-1.7, 0, 2.55), Vector3(0, 0, 1.35)])
	for side in [-1.0, 1.0]:
		_person(Color("605457") if side < 0 else Color("454659"), [
				Vector3(side * 1.5, 0, -3.8), Vector3(side * 0.85, 0, -2.6),
				Vector3(side * 1.65, 0, -1.35)])


func _part(host: Node3D, at: Vector3, size: Vector3, tint: Color, cone := 0) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	if cone:
		var roof := CylinderMesh.new()
		roof.radial_segments = cone
		roof.top_radius = 0.04
		roof.bottom_radius = size.x
		roof.height = size.y
		part.mesh = roof
	else:
		var block := BoxMesh.new()
		block.size = size
		part.mesh = block
	if not _materials.has(tint):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = tint
		if tint == LIGHT:
			mat.emission_enabled = true
			mat.emission = tint
			mat.emission_energy_multiplier = 2.2
		_materials[tint] = mat
	part.material_override = _materials[tint]
	part.position = at
	host.add_child(part)
	return part


func _solid(at: Vector3, size: Vector3, tint: Color) -> void:
	var body := StaticBody3D.new()
	body.position = at
	add_child(body)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	_part(body, Vector3.ZERO, size, tint)


func _build_camp() -> void:
	_solid(DECK_CENTER, DECK_SIZE, WOOD)
	_solid(Vector3(0, -0.12, 1.05), Vector3(2.3, 0.22, 1.3), WOOD)
	_solid(Vector3(0, 0.58, -5.5), Vector3(8, 1.16, 0.2), TRIM)
	for side in [-1.0, 1.0]:
		_solid(Vector3(side * 3.91, 0.58, -2.5), Vector3(0.18, 1.16, 6), TRIM)
		for z in range(-5, 2, 2):
			_solid(Vector3(side * 3.7, -1.15, z), Vector3(0.28, 2.2, 0.28), TRIM)
		_solid(Vector3(side * 2.5, 0.63, 0), Vector3(3, 1.26, 0.22), WOOD)
		for i in 11:
			var x: float = side * (1.1 + i * 0.27)
			_part(self, Vector3(x, 0.82, 0.11), Vector3(0.235, 1.64, 0.19), TRIM if i % 3 == 0 else WOOD)
			_part(self, Vector3(x, 1.8, 0.11), Vector3(0.16, 0.32, 0), WOOD, 4)
		var post := Vector3(side, 1.15, 0)
		_solid(post, Vector3(0.32, 2.3, 0.45), STONE)
		_part(self, post + Vector3(0, 0.5, 0.3), Vector3(0.16, 0.33, 0.15), LIGHT)
		var arch := _part(self, Vector3(side * 0.5, 2.73, 0), Vector3(0.26, 1.55, 0.44), TRIM)
		arch.rotation.z = side * 0.82
		var house := Vector3(side * 2.75, 0, -3.4)
		var h := 3.6 if side < 0 else 2.25
		_solid(house + Vector3.UP * h * 0.5, Vector3(1.92, h, 2.3), STONE)
		var roof := _part(self, house + Vector3.UP * (h + 1.24), Vector3(1.9, 2.65, 0), SLATE, 4)
		roof.rotation.y = PI / 4
		_part(self, house + Vector3.UP * (h + 2.7), Vector3(0.08, 0.85, 0.08), TRIM)
		for edge in [-0.8, 0.8]:
			_part(self, house + Vector3(edge, h * 0.5, 1.16), Vector3(0.15, h, 0.13), TRIM)
		for level in range(1, int(h) + 1):
			for offset in [-0.31, 0.31]:
				_part(self, house + Vector3(offset, level - 0.17, 1.16), Vector3(0.18, 0.52, 0.04), LIGHT)
			_part(self, house + Vector3(0, level - 0.54, 1.16), Vector3(2, 0.1, 0.12), WOOD)
	var hearth := Vector3(0, 0, -2.9)
	_solid(hearth + Vector3.UP * 0.1, Vector3(0.72, 0.2, 0.72), STONE)
	_flame = _part(self, hearth + Vector3.UP * 0.46, Vector3(0.29, 0.68, 0), LIGHT, 7)
	var glow := OmniLight3D.new()
	glow.light_color = LIGHT
	glow.omni_range = 3.8
	glow.position = hearth + Vector3.UP * 0.75
	add_child(glow)


func _person(tint: Color, path: Array) -> void:
	var body := Resident.new()
	body.collision_layer = 0
	body.collision_mask = 0
	body.monitoring = false
	var hitbox := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.37
	capsule.height = 1.5
	hitbox.shape = capsule
	hitbox.position.y = 0.75
	body.add_child(hitbox)
	body.staggered.connect(func(): plans_available = true)
	add_child(body)
	body.position = path[0]
	_part(body, Vector3.UP * 0.77, Vector3(0.44, 0.59, 0.33), tint)
	_part(body, Vector3.UP * 0.72, Vector3(0.47, 0.1, 0.35), TRIM)
	_part(body, Vector3.UP * 1.22, Vector3(0.36, 0.4, 0.36), TRIM)
	_part(body, Vector3.UP * 1.41, Vector3(0.29, 0.23, 0), tint, 8)
	_part(body, Vector3(0, 1.21, 0.18), Vector3(0.23, 0.19, 0.05), Color("be8966"))
	var limbs := []
	for side in [-1, 1]:
		for arm in [false, true]:
			var joint := Node3D.new()
			body.add_child(joint)
			joint.position = Vector3(side * (0.28 if arm else 0.12), 1.02 if arm else 0.52, 0)
			_part(joint, Vector3.DOWN * 0.25, Vector3(0.13, 0.49, 0.16), tint if arm else TRIM)
			limbs.append(joint)
	var sign := Label3D.new()
	body.add_child(sign)
	sign.position.y = 1.86
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.font_size = 64
	sign.pixel_size = 0.005
	sign.modulate = LIGHT
	sign.text = "!"
	sign.hide()
	body.brain = Brain.attach(body, RESIDENT_TREE, self)
	var person := {"body": body, "limbs": limbs, "path": path, "index": 1, "sign": sign,
			"shown_health": 0,
			"state": "patrol", "wait": people.size() * 0.8, "stride": 0.0, "laps": 0}
	body.brain.blackboard.set_var(&"person", person)
	people.append(person)


func _physics_process(delta: float) -> void:
	if _body_frame == Engine.get_physics_frames():
		return
	_time += delta
	_flame.scale.y = 1.0 + 0.16 * sin(11.0 * _time)
	_center = _player.body.body_center()
	var local := to_local(_center)
	_inside = absf(local.x) < 3.82 and local.z < 0.0 and local.z > -5.4 and local.y > 0.0
	_cooldown = maxf(0, _cooldown - delta)
	for person in people:
		var body: Resident = person.body
		body.collision_layer = 512 if body.rest <= 0 and _inside and body.position.z < 0 else 0
		body.brain.update(delta)
	if not _caster.is_empty():
		_pulse(local, delta)


func _pulse(local: Vector3, delta: float) -> void:
	_remaining -= delta
	var progress := 1.0 - maxf(0, _remaining) / float(_settings.warning_s)
	_ring.position.y = 0.055 + 0.035 * sin(progress * TAU * 3)
	if _caster.state == "alert":
		if _remaining > 0:
			_caster.limbs[1].rotation.x = -progress * 1.8
			_caster.limbs[3].rotation.x = -progress * 1.8
			return
		var offset := local - _ring.position
		if Vector2(offset.x, offset.z).length() <= _settings.pulse_radius_m:
			_resources.take_damage(_settings.pulse_damage)
		_cooldown = _settings.recovery_s
	_ring.hide()
	_caster = {}


func recover(person: Dictionary, delta: float) -> void:
	var body: Resident = person.body
	if person.state != "rest":
		person.state = "rest"
		body.scale = Vector3.ONE * 0.65
		person.sign.show()
		person.sign.text = "..."
	body.rest = maxf(0, body.rest - delta)
	if body.rest == 0:
		body.health = 3
		body.scale = Vector3.ONE
		person.state = "return"


func sees_player(person: Dictionary) -> bool:
	var body: Resident = person.body
	var eye := body.global_position + Vector3.UP * 1.22
	var radius := float(_settings.leave_m if person.state == "alert" else _settings.notice_m)
	if not _inside or body.position.z >= 0 or eye.distance_squared_to(_center) > radius * radius:
		return false
	var query := PhysicsRayQueryParameters3D.create(eye, _center, 1)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func alert(person: Dictionary, delta: float) -> void:
	if person.state != "alert" or person.shown_health != person.body.health:
		person.state = "alert"
		person.shown_health = person.body.health
		person.sign.show()
		person.sign.text = "!  " + "●".repeat(person.shown_health)
	if _caster.is_empty() and _cooldown <= 0:
		_caster = person
		_remaining = _settings.warning_s
		_ring.position = to_local(_center)
		_ring.show()
	_pose(person, _center - person.body.global_position, 0.0, delta)


func rejoin(person: Dictionary, delta: float) -> void:
	if person.state == "alert":
		person.state = "return"
		person.wait = _settings.calm_s if _inside else 0.0
	walk_route(person, delta)


func walk_route(person: Dictionary, delta: float) -> void:
	var body: Resident = person.body
	person.sign.hide()
	var swing := 0.0
	if person.wait > 0:
		person.wait -= delta
		for limb in person.limbs:
			limb.rotation.x = 0
		return
	var goal: Vector3 = person.path[person.index]
	var direction := goal - body.position
	var speed := 1.2 if person.state == "return" else 0.85
	body.position = body.position.move_toward(goal, speed * delta)
	person.stride += speed * delta * 8.0
	swing = sin(person.stride) * 0.48
	if body.position.is_equal_approx(goal):
		person.index = (person.index + 1) % person.path.size()
		person.wait = 0.6
		swing = 0.0
		if person.index == 1:
			person.state = "patrol"
			person.laps += 1
			person.wait = 2.5
	_pose(person, direction, swing, delta)


func _pose(person: Dictionary, direction: Vector3, swing: float, delta: float) -> void:
	var body: Resident = person.body
	if direction.length_squared() > 0.001:
		body.rotation.y = lerp_angle(body.rotation.y, atan2(direction.x, direction.z), minf(1.0, delta * 9))
	for i in 4:
		person.limbs[i].rotation.x = swing if i == 0 or i == 3 else -swing
