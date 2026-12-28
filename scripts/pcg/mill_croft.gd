extends Node3D

const Kit := preload("res://scripts/pcg/valley_kit.gd")
const ActorLOD := preload("res://scripts/ai/actor_lod.gd")
const Guard := preload("res://scripts/pcg/croft_guard.gd")
const Resident := preload("res://scripts/pcg/croft_resident.gd")
const Mill := preload("res://scripts/pcg/valley_mill.gd")
const Village := preload("res://scripts/pcg/valley_village.gd")
const Baker := preload("res://scripts/pcg/mill_baker.gd")
const Encounter := preload("res://scripts/ai/encounter.gd")
const TABLE := Vector3(0.5, 0, -0.25)
const BED := Vector3(-0.95, 0, -0.5)
const DOOR := Vector3(0, 0, 1.875)
const YARD := Vector3(1.25, 0, 3.5)
const NOTICE_SECONDS := 0.55
const STOCK := {"mycelium": Vector3(1.05, 0.79, -1.15), "oatcake": Vector3(0.2, 0.79, -1.15)}
enum Activity { SLEEP, COOK, WORK, MEAL, GARDEN }
enum Reaction { CALM, INVESTIGATE, WARN, FLEE, SHELTER }

var guard := Guard.new()
var resident := Resident.new()
var baker := Baker.new()
var _chat := 0.0
var _next_visit := 0.0
var encounter := Encounter.new()
var door := StaticBody3D.new()
var activity := Activity.MEAL
var reaction := Reaction.CALM
var supplies := {}
var _restock := {}
var _weather: Node
var _bag: Node3D
var _camera: Camera3D
var _body_frame := -1
var _last_seen := Vector3.ZERO
var _player_point := Vector3.ZERO
var _seen := false
var _sweep_pose := 0.0
var _remaining := 0.0
var _exposure := 0.0
var _sweep := 0.0
var _routine := 0.0
var _asleep := false
var _waking := 0.0
var _commute := Curve3D.new()
var _travel := 0.0


func setup(island: Node3D) -> void:
	_weather = island.weather
	_camera = island.camera
	_bag = island.course.resources
	_bag.player.form_changed.connect(_body_changed)
	_body_changed(_bag.player.form_id, _bag.player.body)
	_bag.swallowed.connect(_eating)
	_bag.spat.connect(_spit)
	add_child(door)
	door.position = DOOR
	_camera.interior_door = door
	var panel := Kit.new()
	panel._lot(0, 0)
	panel.frame.basis = Basis.from_scale(Vector3(2.06, 1.47, 1.0))
	panel._door(false)
	panel.finish(door, island._material_library)
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.78, 2.02, 0.16)
	var slab := CollisionShape3D.new()
	slab.shape = shape
	slab.position.y = 1.01
	door.add_child(slab)
	_close(false)
	add_child(guard)
	guard.station(island.course.colony)
	add_child(baker)
	baker.open(island._material_library, guard, transform.affine_inverse() * Village.SHOPKEEPER, island.world_load)
	add_child(resident)
	resident.setup(island._material_library, false, island.world_load)
	resident.position = TABLE
	resident.threatened.connect(_flee)
	encounter.attach(resident, Encounter.Kind.HUMAN, 1.41)
	resident.ai.register(&"flee", func(): return 100.0, _seek_guard, func(): return reaction == Reaction.FLEE)
	resident.ai.register(&"shelter", func(): return 90.0, _shelter, func(): return reaction == Reaction.SHELTER)
	resident.ai.register(&"warn", func(): return 70.0, _warn,
			func(): return reaction == Reaction.WARN or _exposure >= NOTICE_SECONDS)
	resident.ai.register(&"investigate", func(): return 40.0, _search,
			func(): return reaction == Reaction.INVESTIGATE)
	resident.ai.register(&"talk", func(): return 30.0, _talk, _can_talk)
	resident.ai.register(&"watch", func(): return 25.0, _watch, _can_watch)
	resident.ai.register(&"daily", func(): return 10.0, _daily)
	# Follow the two clear village lanes to the millstone, then retrace them.
	_commute.add_point(Guard.PORCH)
	var mill := Mill.STONE.slide(Vector3.UP)
	for at in [Vector3(transform.origin.x, 0, 0), Vector3(mill.x, 0, 0), mill + Vector3.BACK * 1.6]:
		_commute.add_point(transform.affine_inverse() * at)
	for kind in STOCK:
		_supply(kind)


func _exit_tree() -> void:
	if is_instance_valid(_camera):
		_camera.interior_weight = 0.0
		_camera.interior_door = null


func _close(closed: bool) -> void:
	var layers := PhysicsLayers.SOLID_WORLD if closed else PhysicsLayers.NONE
	if door.visible == closed and door.collision_layer == layers:
		return
	door.visible = closed
	door.collision_layer = layers


func _supply(kind: String) -> void:
	var item = _bag.add_item(kind, to_global(STOCK[kind]))
	item.global_position.y += item.radius
	item.freeze = true
	item.mill_culture = kind == "mycelium"
	supplies[kind] = item
	_restock[kind] = 60.0


func _refresh_stock(delta: float, away: bool) -> void:
	for kind in STOCK:
		var item = supplies[kind]
		if is_instance_valid(item) and item in _bag.loose and item.freeze:
			continue
		_restock[kind] = maxf(0.0, _restock[kind] - delta)
		if away and _restock[kind] == 0.0:
			_supply(kind)


func _body_changed(_id: String, body: Node3D) -> void:
	_body_frame = Engine.get_physics_frames()
	body.landed.connect(_landed)


func _landed(speed: float) -> void:
	if speed > 3.0 and _body_frame != Engine.get_physics_frames():
		_noise(_bag.player.body.body_center(), 3.8)


func _eating(at: Vector3, _digested: bool) -> void:
	_noise(at, 2.7)


func _spit(item: RigidBody3D) -> void:
	_noise(item.global_position, 3.5)


func _indoors(p: Vector3) -> bool:
	return absf(p.x) < 2.38 and absf(p.z) < DOOR.z and p.y > 0 and p.y < 2.4


func _noise(at: Vector3, reach: float) -> void:
	var point := to_local(at)
	baker.hear(point, reach)
	if not _indoors(point) or reaction > Reaction.INVESTIGATE or door.visible:
		return
	if resident.position.distance_to(point) <= reach:
		_investigate(point)


func _investigate(point: Vector3) -> void:
	if _asleep:
		_waking = 1.35
	reaction = Reaction.INVESTIGATE
	_remaining = 3.6
	_last_seen = point


func _flee() -> void:
	if reaction == Reaction.SHELTER:
		return
	reaction = Reaction.FLEE
	_asleep = false
	_waking = 0.0
	_sweep = 0
	if guard.audible(resident.position, baker.position, 5.5):
		baker.report(Guard.SEARCH)
	_close(false)


static func schedule(hour: float) -> Activity:
	if hour < 6 or hour >= 21:
		return Activity.SLEEP
	if hour < 8 or (hour >= 17 and hour < 19):
		return Activity.COOK
	if hour < 12:
		return Activity.WORK
	if hour >= 13 and hour < 17:
		return Activity.GARDEN
	return Activity.MEAL


func _physics_process(delta: float) -> void:
	if Engine.get_physics_frames() == _body_frame:
		return
	var point := to_local(_bag.player.body.body_center())
	var depth := minf(2.38 - absf(point.x), DOOR.z - absf(point.z))
	_camera.interior_weight = smoothstep(0, 0.85, depth) if _indoors(point) else 0.0
	_refresh_stock(delta, point.length_squared() > 81)
	var hour: float = _weather.hour()
	var previous_activity := activity
	activity = schedule(hour)
	_player_point = point
	if resident.can_process():
		_step_householder(delta, activity != previous_activity)
	var talking := resident.can_process() and resident.ai.current == &"talk"
	if not talking:
		_chat = 0.0
	var visit := activity == Activity.GARDEN and _next_visit == 0 and reaction == Reaction.CALM
	baker.step(delta, hour, visit, talking, _chat >= 1.9, to_global(point))


func _step_householder(delta: float, changed: bool) -> void:
	var before := resident.global_position
	_seen = _indoors(_player_point) and _sees(_player_point)
	_remaining = maxf(0, _remaining - delta)
	if reaction < Reaction.WARN:
		_exposure = move_toward(_exposure, NOTICE_SECONDS if _seen else 0.0, delta)
	_sweep_pose = 0.0
	encounter.visible = not _asleep
	encounter.sense(delta, encounter.visible and reaction == Reaction.CALM, not resident.lod.near)
	resident.gait.eating = false
	resident.gait.working = false
	resident.gait.speaking = false
	_next_visit = maxf(0.0, _next_visit - delta)
	var routine := not changed and reaction == Reaction.CALM and resident.ai.current == &"daily" \
			and not _seen and not _can_watch() and not _can_talk() and guard.alarm <= 0
	# The pair share a visit and dialogue clock, even behind the mill.
	if resident.lod.begin(delta, to_global(_player_point), not routine, null, ActorLOD.Mode.ACTIVE):
		resident.lod.decide(resident.ai, delta)
	else:
		resident.ai.execute(delta)
	_feedback()
	resident.animate(delta, before, _asleep, _sweep_pose)


func _search(delta: float) -> void:
	_waking = maxf(0, _waking - delta)
	_asleep = _waking > 0
	if not _asleep:
		_move(_last_seen, 1.25, delta)
	if _remaining == 0.0:
		reaction = Reaction.CALM


func _warn(delta: float) -> void:
	if reaction != Reaction.WARN:
		reaction = Reaction.WARN
		_remaining = 3.2
		_exposure = 0.0
		_last_seen = _player_point
	_sweep_pose = _evict(_player_point, _seen, delta)


func _seek_guard(delta: float) -> void:
	if guard.alarm > 0 and _travel <= 0:
		reaction = Reaction.SHELTER
		return
	if _travel > 0:
		_follow_lane(false, 2.5, delta)
	else:
		_move(Guard.PORCH, 2.5, delta)
	if resident.position.z > 2.2 and guard.heard_call(resident.position):
		reaction = Reaction.SHELTER


func _shelter(delta: float) -> void:
	_move(YARD, 2.0, delta)
	if guard.alarm == 0.0:
		reaction = Reaction.CALM


func _sees(point: Vector3) -> bool:
	if _asleep or door.visible or _travel > 0:
		return false
	var offset := (point - resident.position).slide(Vector3.UP)
	if offset.length() > 0.68 and resident.basis.z.dot(offset.normalized()) < 0.53:
		return false
	var eye := resident.global_position + Vector3.UP * 1.41
	var ray := PhysicsRayQueryParameters3D.create(eye, to_global(point), PhysicsLayers.WORLD)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _evict(point: Vector3, seen: bool, delta: float) -> float:
	if not seen:
		_sweep = 0
		_investigate(_last_seen)
		return 0.0
	_last_seen = point
	if _remaining == 0.0 or _bag.player.volume_ratio >= 1.5:
		_flee()
		return 0.0
	var distance := (point - resident.position).slide(Vector3.UP).length()
	if distance > 0.94:
		_move(point, 1.65, delta)
		_sweep = 0.0
		return 0.0
	_turn(point - resident.position, delta)
	var prior := _sweep
	_sweep = fposmod(_sweep + delta, 1.65)
	if prior < 0.65 and _sweep >= 0.65 and point.y < 1.25:
		var incoming := resident.global_position.direction_to(to_global(point)).slide(Vector3.UP).normalized()
		_bag.receive_attack(0.05, incoming, func(_strength): _flee())
	return sin(_sweep * TAU / 1.3) * 0.92 if _sweep < 1.3 else 0.0


func _can_talk() -> bool:
	return activity == Activity.GARDEN and reaction == Reaction.CALM and not _seen \
			and _next_visit <= 0 and resident.position.is_equal_approx(YARD) and baker.available() \
			and guard.audible(resident.position, baker.position, 1.6)


func _talk(delta: float) -> void:
	_turn(baker.position - resident.position, delta)
	_chat += delta
	resident.gait.speaking = _chat < 1.9
	if _chat >= 4.0:
		_next_visit = 45.0


func _can_watch() -> bool:
	return reaction == Reaction.CALM and activity != Activity.SLEEP and not _seen \
			and guard.alarm <= 0.0 and encounter.interested()


func _watch(delta: float) -> void:
	_daily(delta)
	_turn(to_local(encounter.target.global_position) - resident.position, delta)


func _daily(delta: float) -> void:
	var point := _player_point
	_routine = fposmod(_routine + delta, 16.0)
	var goal := TABLE
	var facing := Vector3.FORWARD
	match activity:
		Activity.SLEEP:
			goal = BED
		Activity.WORK:
			goal = Guard.PORCH
			facing = Vector3.BACK
		Activity.GARDEN:
			goal = YARD if _routine < 9 else Guard.PORCH
			facing = Vector3.BACK if _routine < 9 else Vector3.FORWARD
		Activity.COOK, Activity.MEAL:
			if _routine >= (10.0 if activity == Activity.COOK else 6.0):
				goal = Vector3(-0.25, 0, 1.0)
				facing = Vector3.BACK
			elif activity == Activity.MEAL:
				facing = Vector3.BACK
	_asleep = false
	var clear := not _indoors(point) and (absf(point.z - DOOR.z) > 1.2 or absf(point.x) > 1.8)
	var indoors_alarm := guard.alarm > 0 and guard.destination == Guard.SEARCH
	_close(activity == Activity.WORK and _travel > 0 and (clear or door.visible) and not indoors_alarm)
	if _travel > 0 or (activity == Activity.WORK and resident.position.is_equal_approx(goal)):
		_follow_lane(activity == Activity.WORK, 1.55, delta)
		return
	if _move(goal, 1.05, delta):
		_turn(facing, delta)
		_asleep = activity == Activity.SLEEP
		resident.gait.eating = activity == Activity.MEAL and goal == TABLE
		resident.gait.working = activity == Activity.COOK or activity == Activity.GARDEN


func _follow_lane(outbound: bool, speed: float, delta: float) -> void:
	var stop := _commute.get_baked_length() if outbound else 0.0
	_travel = move_toward(_travel, stop, speed * delta)
	var next := _commute.sample_baked(_travel)
	if not next.is_equal_approx(resident.position):
		resident.look_at(to_global(next), Vector3.UP, true)
	resident.position = next
	if outbound and _travel == stop:
		resident.gait.working = true
		_turn((transform.affine_inverse() * Mill.STONE) - resident.position, delta)


func _turn(direction: Vector3, delta: float) -> void:
	resident.rotation.y = rotate_toward(resident.rotation.y, atan2(direction.x, direction.z), delta * 5.5)


func _move(goal: Vector3, speed: float, delta: float) -> bool:
	if not resident.recoil.is_zero_approx():
		return false
	goal = Vector3(clampf(goal.x, -1, 1.5), 0, clampf(goal.z, -0.5, 3.75))
	if goal.z > 1.15 and goal.z < 2.6:
		goal = Vector3(0, 0, 1.15)
	var here := resident.position
	if here.is_equal_approx(goal):
		return true
	var next := goal
	if here.z < 1.2 and goal.z > 1.2:
		next = Vector3(0, 0, 1.25)
	elif here.z > 2.55 and goal.z < 2.55:
		next = Guard.PORCH - Vector3.BACK * 0.25
	elif here.z >= 1.2 and here.z <= 2.55:
		next = Vector3(0, 0, 2.6 if goal.z > DOOR.z else 1.15)
	_turn(next - here, delta)
	resident.position = here.move_toward(next, speed * delta)
	return false


func _feedback() -> void:
	if resident.gait.speaking:
		resident.sign.text = tr("Any fresh bread?")
		return
	match reaction:
		Reaction.INVESTIGATE:
			resident.sign.text = "?"
		Reaction.WARN:
			resident.sign.text = tr("Shoo!")
		Reaction.FLEE:
			resident.sign.text = tr("Guards!")
		Reaction.SHELTER:
			resident.sign.text = "!"
		_:
			resident.sign.text = tr("Zzz") if _asleep else ("?" if _exposure > 0 else "")
