extends Node3D

const Kit := preload("res://scripts/pcg/valley_village.gd")
const Resources := preload("res://scripts/slime_forms/resources.gd")
const LOG_START := Vector3(0, 0.4, 0)
const STROKE := 1.18

var kind: String
var bag: Resources
var moving := Node3D.new()
var blade: Node3D
var rope: Node3D

var progress := 0.0
var _production: RefCounted
var _site: int
var _job: RefCounted
var remaining := 0.0:
	get:
		return _job.left if _job else remaining
	set(value):
		if _job:
			_production.cancel(_job, self)
			_job = null
		if _production and (remaining > 0) != (value > 0):
			_production.working(_site, self, value > 0)
		remaining = value
var reward: Resources.Pickup
var spent := false
var away := 0.0


func bind_production(service: RefCounted, site: int) -> void:
	_production = service
	_site = site
	_job = service.bind_worker(site, kind, self)
	if _job and not _job.state.is_empty():
		progress = _job.state.progress
		away = _job.state.away
		spent = _job.state.spent
		reward = _job.item if is_instance_valid(_job.item) else null
		if kind == "timber":
			moving.get_parent_node_3d().position = LOG_START + Vector3.FORWARD * progress
			moving.rotation.x = -progress / 0.32
			_blade()
		else:
			_door()
		_job.state = {}
	if not _job and remaining > 0:
		service.working(_site, self, true)


func _exit_tree() -> void:
	# A detached work site must still account for a consumed input even
	# when only one job exists. Do not require a warm batch for this case.
	if remaining > 0 and not _job and _production and _production.active():
		_transfer(Vector3.INF, true)
	if _job:
		_production.detach(_job, self, {"progress": progress, "away": away, "spent": spent})


func _transfer(center: Vector3, unloading := false) -> void:
	var pot := kind == "pottery"
	var at := Vector3(0, 0.41, 0.72) if pot else Vector3(0.26, 0.5, -0.34)
	_job = _production.transfer(_site, kind, self, "glazed_ring" if pot else "pine_resin",
			to_global(at), remaining, center, unloading)


func resume_production(job: RefCounted) -> void:
	if job != _job:
		return
	_job = null
	remaining = job.left
	if job.finished:
		reward = job.item if is_instance_valid(job.item) else null
		spent = true
	if kind == "pottery":
		_door()
	elif kind == "timber":
		_blade()


func setup(site: String, library: RefCounted, inventory: Resources) -> void:
	kind = site
	bag = inventory
	set_physics_process(bag != null)
	var fixed := Kit.new()
	var part := Kit.new()
	fixed._lot(0, 0)
	part._lot(0, 0)
	add_child(moving)
	match kind:
		"timber":
			_saw(fixed, part, library)
		"pottery":
			_kiln(fixed, part)
		"mine":
			_seam(fixed, part)
		"harbour":
			_trap(fixed, part, library)
		"ruins":
			_seals(fixed, part)
	fixed.finish(self, library)
	part.finish(moving, library)



func _saw(fixed: Kit, part: Kit, library: RefCounted) -> void:
	for side in [-1, 1]:
		fixed._wood(Vector3(side * 0.58, 0.048, -0.58), Vector3(0.14, 0.1, 1.97), Kit.EDGE)
		fixed._wood(Vector3(side * 0.96, 0.63, -1.51), Vector3(0.14, 1.26, 0.16), Kit.OAK)
	part._sawlog(Vector3.ZERO, 1.63, 0.64)
	moving.position = LOG_START
	if bag:
		var body := AnimatableBody3D.new()
		body.collision_layer = PhysicsLayers.SOLID_WORLD
		var collider := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.height = 1.63
		shape.radius = 0.32
		# Reserve the whole stroke, independent of the log's current position.
		var host := get_parent()
		if host.has_meta(&"resident_floor"):
			var size := Vector3(shape.height, shape.radius * 2, STROKE + shape.radius * 2)
			var box := transform * AABB(LOG_START + Vector3.FORWARD * STROKE * 0.5 - size * 0.5, size)
			host.get_meta(&"resident_floor").holes.append(Rect2(
					Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z)))
		collider.shape = shape
		collider.rotation.z = PI / 2
		body.add_child(collider)
		add_child(body)
		body.position = LOG_START
		moving.reparent(body, false)
		moving.position = Vector3.ZERO
	blade = Node3D.new()
	add_child(blade)
	blade.position = Vector3(0, 1.03, -1.43)
	var saw := Kit.new()
	saw._lot(0, 0)
	saw._box(Vector3.ZERO, Vector3(1.89, 0.18, 0.06), Kit.ASH)
	saw._wood(Vector3.UP * 0.14, Vector3(2.12, 0.11, 0.13), Kit.BEAM)
	for i in 12:
		saw._box(Vector3((i - 5.5) * 0.14, -0.08, 0), Vector3(0.1, 0.12, 0.05),
				Kit.IRON, Basis(Vector3.BACK, PI / 4))
	saw.finish(blade, library)


func _blade() -> void:
	blade.position.y = 1.03 - 0.59 * sin(PI * remaining)
	blade.position.x = 0.16 * sin(TAU * 4 * remaining)


func _push(p: Vector3, delta: float) -> void:
	if remaining > 0:
		if remaining <= delta and not _drop("pine_resin", Vector3(0.26, 0.5, -0.34)):
			return
		remaining = maxf(0.0, remaining - delta)
		_blade()
		return
	var distance := p.z + progress
	var camera := get_viewport().get_camera_3d()
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var force := -(camera.global_basis * Vector3(input.x, 0, input.y)).z
	if absf(p.x) > 0.82 or absf(p.y - 0.4) > 0.53 or distance <= 0 or force <= 0:
		return
	if distance > bag.player.body.body_extent(Vector3.FORWARD) + 0.39:
		return
	progress = minf(STROKE, progress + force * delta * 1.42)
	moving.get_parent_node_3d().position = LOG_START + Vector3.FORWARD * progress
	moving.rotation.x = -progress / 0.32
	if progress == STROKE:
		remaining = 1.0
		Resources.Sounds.play_at(self, "grind", global_position)


func _kiln(fixed: Kit, part: Kit) -> void:
	for side in [-1, 1]:
		fixed._box(Vector3(side * 0.63, 0.31, 0.08), Vector3(0.16, 0.63, 0.37), Kit.COBBLE)
	part._box(Vector3.ZERO, Vector3(1.1, 0.78, 0.09), Kit.LEAD)
	for i in 5:
		part._box(Vector3(0.2 * (i - 2), 0, 0.05), Vector3(0.06, 0.45, 0.04), Kit.GOLD)
	moving.position = Vector3(0, 1.29, 0.15)
	if bag:
		bag.spat.connect(_fire_clay)


func accepts_clay(at: Vector3, velocity: Vector3) -> bool:
	if not is_inside_tree():
		return false
	var p := to_local(at)
	return not spent and remaining <= 0 and p.z >= 0 and p.z <= 1.35 and absf(p.x) <= 0.64 \
			and p.y <= 1.2 and p.y >= 0 and global_basis.z.dot(velocity) < 0


func _fire_clay(item: Resources.Pickup) -> void:
	if item.kind != "clay" or not accepts_clay(item.global_position, item.linear_velocity):
		return
	if not bag.settings.types.has("glazed_ring") or not bag.consume_loose(item):
		return
	remaining = 2.5


func _door() -> void:
	moving.position.y = 1.29 - 0.86 * clampf(minf(remaining, 2.5 - remaining) * 3, 0, 1)


func _fire_pot(delta: float) -> void:
	if remaining <= 0:
		return
	if remaining <= delta and not _drop("glazed_ring", Vector3(0, 0.41, 0.72)):
		return
	remaining = maxf(0, remaining - delta)
	_door()


func _seam(fixed: Kit, part: Kit) -> void:
	for i in 7:
		var angle := TAU * i / 7
		var turn := Basis(Vector3.UP, angle)
		fixed._box(turn.z * 0.34 + Vector3.UP * 0.04, Vector3(0.21, 0.055, 0.095), Kit.BRONZE, turn)
		part._rock(turn.z * 0.16 + Vector3.UP * 0.07, Vector3(0.26, 0.15, 0.31),
				Kit.GOLD if i % 2 else Kit.BRONZE)


func _strike(p: Vector3) -> void:
	if Vector2(p.x, p.z).length() > 0.73:
		progress = 0
		return
	if Input.is_action_just_pressed("jump"):
		progress = 1
	if progress == 1 and bag.player.body.body_velocity().y > 0.8:
		progress = 2
	if progress == 2 and not bag.player.body.body_is_grounded():
		progress = 3
	if progress == 3 and bag.player.body.body_is_grounded() and _drop("native_copper", Vector3(0.31, 0.37, 0.06)):
		moving.hide()


func _trap(fixed: Kit, part: Kit, library: RefCounted) -> void:
	for x in [-0.4, 0.4]:
		fixed._wood(Vector3(x, 0.69, 1.23), Vector3(0.13, 1.38, 0.15), Kit.OAK)
		fixed._rod(Vector3(x, 0.84, 1.22), Vector3(x, 1.44, 1.92), 0.09, Kit.EDGE)
	fixed._wood(Vector3(0, 1.42, 1.92), Vector3(1.04, 0.15, 0.15), Kit.BEAM)
	fixed._wood(Vector3(0, 0.09, 0.08), Vector3(0.91, 0.07, 0.11), Kit.GOLD)
	for i in 10:
		var point := Basis(Vector3.UP, i * TAU / 10).z * 0.36
		part._rod(point, point + Vector3.UP * 0.46, 0.075, Kit.OAK)
		if i % 2 == 0:
			part._rod(point + Vector3.UP * 0.46, Vector3.UP * 0.86, 0.035, Kit.LIME)
	part._round(Vector3.ZERO, 0.79, 0.09, Kit.BEAM)
	part._round(Vector3.UP * 0.38, 0.79, 0.08, Kit.BRONZE)
	rope = Node3D.new()
	add_child(rope)
	rope.position = Vector3(0, 1.42, 1.94)
	var line := Kit.new()
	line._lot(0, 0)
	line._rod(Vector3.ZERO, Vector3.DOWN, 0.04, Kit.LIME)
	line.finish(rope, library)
	rope.scale.y = 2.21
	moving.position = Vector3(0, -1.65, 1.94)


func _haul(p: Vector3) -> void:
	if absf(p.z) > 0.91 or p.y < 0.1 or p.y > 1.1 or p.x > 0.69:
		progress = 0
	elif progress == 0 and absf(p.x) < 0.35:
		progress = 0.01
	elif progress > 0 and Input.is_action_pressed("move_back"):
		progress = clampf(-p.x / 1.42, 0.01, 1.0)
	moving.position.y = -1.65 + progress * 1.92
	rope.scale.y = 0.56 - moving.position.y
	if progress == 1:
		_drop("river_pearl", Vector3(-1.42, 0.37, 0.36))


func _seals(fixed: Kit, part: Kit) -> void:
	for i in 2:
		var p := Vector3.BACK * 1.75 * i
		fixed._round(p + Vector3.UP * 0.025, 0.93, 0.05, Kit.COOL)
		for j in i + 1:
			var at := p + Vector3((j - i * 0.5) * 0.29, 0.063, 0)
			fixed._box(at, Vector3(0.19, 0.04, 0.19), Kit.GOLD, Basis(Vector3.UP, PI / 4))
	for i in 4:
		part._box(Basis(Vector3.UP, i * PI / 2).z * 0.39, Vector3(0.11, 0.13, 0.11), Kit.BRONZE)
	moving.position.y = 0.09


func _unlock(p: Vector3) -> void:
	if absf(p.x) > 0.78 or p.y < 0.1 or p.y > 1.1 or p.z < -0.72 or p.z > 2.35:
		progress = 0
	elif absf(p.z) < 0.44:
		progress = 1
	elif progress == 1 and absf(p.z - 1.75) < 0.44:
		_drop("lock_token", Vector3(0.18, 0.34, 1.75))
	moving.position.z = progress * 1.75
	moving.rotation.y = progress * PI / 4


func _drop(id: String, at: Vector3) -> bool:
	reward = bag.add_item(id, to_global(at))
	spent = reward != null
	return spent



func _physics_process(delta: float) -> void:
	if _job or not is_instance_valid(bag.player.body):
		return
	var center: Vector3 = bag.player.body.body_center()
	var p := to_local(center)
	var far := p.length_squared() > 36
	if spent:
		var waiting := is_instance_valid(reward) and reward in bag.loose
		if waiting:
			return
		# A later drop of the collected treasure is no longer workshop stock.
		reward = null
		if kind != "pottery":
			if far:
				away += delta
			if away < 45:
				return
		away = 0
		spent = false
		progress = 0
		moving.show()
		if kind == "timber":
			moving.get_parent_node_3d().position = LOG_START
			moving.rotation.x = 0
		elif kind == "harbour":
			_haul(p)
		elif kind == "ruins":
			_unlock(p)
	if far and remaining == 0:
		progress = 0 if kind in ["mine", "ruins", "harbour"] else progress
		return
	match kind:
		"timber":
			_push(p, delta)
		"pottery":
			_fire_pot(delta)
		"mine":
			_strike(p)
		"harbour":
			_haul(p)
		"ruins":
			_unlock(p)
	# A single attached station is cheaper in place. Actual unload always transfers.
	if remaining > 0.0 and far and _production and _production.batching:
		_transfer(center)
