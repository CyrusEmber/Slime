extends Node3D

const Kit := preload("res://scripts/pcg/valley_kit.gd")
const Resources := preload("res://scripts/slime_forms/resources.gd")
const START := Vector3(-8.48, 0.48, 4.54)
const RADIUS := 0.46
const STROKE := 1.85
const STONE := Vector3(-4.25, 0.65, -9.1)
const FALLOW := 45.0
const GRIND := 2.4

var roller: Node3D
var miller: Node3D
var _mill_motion: Kit.Motion
var _worker: Node3D
var runner: Node3D
var bag: Resources
var travel := 0.0
var rest := 0.0
var grinding := 0.0
var _harvest: Resources.Pickup


func setup(library: RefCounted, inventory: Resources) -> void:
	bag = inventory
	set_physics_process(bag != null)
	if bag:
		bag.spat.connect(_feed)
		roller = AnimatableBody3D.new()
		roller.collision_layer = PhysicsLayers.SOLID_WORLD
		var shape := CylinderShape3D.new()
		shape.radius = RADIUS
		shape.height = 1.06
		var collider := CollisionShape3D.new()
		collider.shape = shape
		collider.rotation.z = PI / 2
		roller.add_child(collider)
	else:
		roller = Node3D.new()
	roller.position = START
	add_child(roller)
	var drum := Kit.new()
	drum._lot(0, 0)
	var axis := Basis(Vector3.BACK, PI / 2)
	drum._put("shaft", Vector3.ZERO, Vector3(0.92, 1.06, 0.92), Kit.GOLD, Kit.TIMBER, axis)
	for x in [-0.4, 0.4]:
		drum._put("shaft", Vector3(x, 0, 0), Vector3(0.95, 0.09, 0.95), Kit.BEAM, Kit.TIMBER, axis)
	for i in 8:
		var turn := Basis(Vector3.RIGHT, i * PI / 4)
		drum._wood(turn.y * 0.46, Vector3(0.74, 0.055, 0.07), Kit.OAK, turn)
	drum.finish(roller, library)
	miller = Node3D.new()
	miller.position = STONE + Vector3(1.0, -0.65, 0.85)
	add_child(miller)
	var porter := Kit.new()
	porter.playable = bag != null
	porter._lot(0, 0)
	porter._figure(Vector3.ZERO, 0, Kit.PINE, Kit.Pose.PORTER)
	porter.finish(miller, library)
	if bag:
		_mill_motion = porter.motion
		var village := get_parent().get_node_or_null("DailyLife")
		preload("res://scripts/ai/settlement_life.gd").install(miller, bag, porter.motion.workers, village)
		_worker = miller.get_node("DailyLife").workers[0]
	runner = Node3D.new()
	runner.position = STONE + Vector3.UP * 0.26
	add_child(runner)
	var wheel := Kit.new()
	wheel._lot(0, 0)
	wheel._round(Vector3.ZERO, 1.26, 0.2, Kit.COBBLE)
	wheel._wood(Vector3(0, 0.15, 0), Vector3(1.35, 0.13, 0.14), Kit.OAK)
	wheel.finish(runner, library)


func accepts_oats(at: Vector3, velocity: Vector3) -> bool:
	var target := STONE - to_local(at)
	return grinding <= 0 and target.length() <= 1.52 and velocity.dot(target) > 0


func _feed(item: Resources.Pickup) -> void:
	if item.kind != "oats" or item not in bag.loose or not accepts_oats(item.global_position, item.linear_velocity):
		return
	bag.loose.erase(item)
	item.queue_free()
	grinding = GRIND
	Resources.Sounds.play_at(self, "grind", to_global(STONE))


func _physics_process(delta: float) -> void:
	if not is_instance_valid(bag.player.body):
		return
	var pos := to_local(bag.player.body.body_center())
	_mill_motion.advance(delta, 0.0)
	var near := pos.distance_squared_to(STONE) < 16.0
	# Turn the worker, keeping the seat, report position and patrol in a fixed frame.
	if near or grinding > 0:
		var focus := STONE if grinding > 0 else pos
		var direction := focus - miller.position
		_worker.facing = atan2(direction.x, direction.z)
	else:
		_worker.facing = 0.0
	if grinding > 0:
		runner.rotate_y(delta * 5)
		grinding = maxf(0, grinding - delta)
		if grinding == 0:
			bag.add_item("oatcake", to_global(STONE + Vector3(-0.28, 0.06, 1.08)))
	_roll(pos, delta)


func _roll(pos: Vector3, delta: float) -> void:
	var offset := roller.position - pos
	if rest > 0:
		if pos.distance_squared_to(START) > 49 and (not is_instance_valid(_harvest) or _harvest not in bag.loose):
			rest = maxf(0, rest - delta)
			if rest == 0:
				travel = 0
				roller.transform = Transform3D(Basis.IDENTITY, START)
		return
	if absf(offset.x) > 0.7 or absf(offset.y) > 0.62 or offset.z <= 0 or offset.z > 2:
		return
	var reach: float = bag.player.body.body_extent(Vector3.BACK) + RADIUS
	if offset.z > reach + 0.06:
		return
	var camera := get_viewport().get_camera_3d()
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var push := camera.global_basis.x.z * input.x + camera.global_basis.z.normalized().z * input.y
	if push <= 0:
		return
	travel = minf(STROKE, travel + delta * push * 1.65)
	roller.transform = Transform3D(Basis(Vector3.RIGHT, travel / RADIUS), START + Vector3.BACK * travel)
	if travel >= STROKE:
		rest = FALLOW
		_harvest = bag.add_item("oats", to_global(roller.position + Vector3(0, 0.24, -0.93)))
