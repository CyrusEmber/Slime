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
var _production: RefCounted
var _site: int
var _job: RefCounted
var grinding := 0.0:
	get:
		return _job.left if _job else grinding
	set(value):
		if _job:
			_production.cancel(_job, self)
			_job = null
		if _production and (grinding > 0) != (value > 0):
			_production.working(_site, self, value > 0)
		grinding = value
var _harvest: Resources.Pickup


func bind_production(service: RefCounted, site: int) -> void:
	_production = service
	_site = site
	_job = service.bind_worker(site, "mill", self)
	if _job and not _job.state.is_empty():
		travel = _job.state.travel
		rest = _job.state.rest
		_harvest = _job.state.harvest if is_instance_valid(_job.state.harvest) else null
		roller.transform = Transform3D(Basis(Vector3.RIGHT, travel / RADIUS), START + Vector3.BACK * travel)
		var croft := get_parent().get_node_or_null("Croft")
		if croft:
			for kind in _job.state.stock:
				var pair: Array = _job.state.stock[kind]
				croft.supplies[kind] = pair[0] if is_instance_valid(pair[0]) else null
				croft._restock[kind] = pair[1]
		_job.state = {}
	if not _job and grinding > 0:
		service.working(_site, self, true)


func _exit_tree() -> void:
	if grinding > 0 and not _job and _production and _production.active():
		_job = _production.transfer(_site, "mill", self, "oatcake",
				to_global(STONE + Vector3(-0.28, 0.06, 1.08)), grinding, Vector3.INF, true)
	if _job:
		var state := {"travel": travel, "rest": rest, "harvest": _harvest, "stock": {}}
		var croft := get_parent().get_node_or_null("Croft")
		if croft:
			for kind in croft.supplies:
				state.stock[kind] = [croft.supplies[kind], croft._restock[kind]]
		_production.detach(_job, self, state)


func resume_production(job: RefCounted) -> void:
	if job != _job:
		return
	_job = null
	grinding = job.left
	runner.rotate_y(job.elapsed * 5.0)
	_mill_motion.advance(job.elapsed, 0.0)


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
	if not is_inside_tree():
		return false
	var target := STONE - to_local(at)
	return grinding <= 0 and target.length() <= 1.52 and velocity.dot(target) > 0


func _feed(item: Resources.Pickup) -> void:
	if item.kind != "oats" or not accepts_oats(item.global_position, item.linear_velocity):
		return
	if not bag.settings.types.has("oatcake") or not bag.consume_loose(item):
		return
	grinding = GRIND
	Resources.Sounds.play_at(self, "grind", to_global(STONE))


func _physics_process(delta: float) -> void:
	if not is_instance_valid(bag.player.body):
		return
	if _job:
		# Keep the fallow/contact rule in its original phase. An unloaded
		# worker beyond both ranges cannot be pushed or present a new pose.
		if rest > 0.0:
			_roll(to_local(bag.player.body.body_center()), delta)
		return
	var center: Vector3 = bag.player.body.body_center()
	var pos := to_local(center)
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
		var output := to_global(STONE + Vector3(-0.28, 0.06, 1.08))
		if grinding > delta:
			runner.rotate_y(delta * 5)
			grinding -= delta
			if _production and _production.batching and not near:
				_job = _production.transfer(_site, "mill", self, "oatcake", output, grinding, center)
		elif bag.add_item("oatcake", output):
			runner.rotate_y(delta * 5)
			grinding = 0.0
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
