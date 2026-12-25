extends Node3D

const Sounds := preload("res://data/GameAudio.tres")

## The gate faces the existing berry terrace. All paths are relative to the gate.
const Architecture = preload("res://scripts/gen/outpost_architecture.gd")
const LIGHT := Color("ffb761")
var weather_cover: Array[AABB] = []
var drip_edges: Array[PackedVector3Array] = []
const CLUB := preload("res://assets/models/Club.glb")
const BOW := preload("res://assets/models/Bow.glb")
# Keep the gate and the 0.8 m apron fixed as the deck extends behind the gate.
const DECK_SIZE := Vector3(8, 0.36, 6.4) * Vector3(sqrt(5.0), 1, sqrt(5.0))
const DECK_CENTER := Vector3(0, -0.18, 0.8 - DECK_SIZE.z * 0.5)
const HALF_WIDTH := DECK_SIZE.x * 0.5
const BACK := 0.8 - DECK_SIZE.z
const CELL := 0.25
const LANDING_DEPTH := 1.55
const RUN_SPEED := 2.65
const CLUB_REACH := 1.45
const Contact := preload("res://scripts/gen/outpost_contact.gd")
const Brain := preload("res://scripts/ai/island_brain.gd")
const Selector := preload("res://scripts/ai/utility_selector.gd")
const Routine := preload("res://scripts/ai/human_routine.gd")
const Encounter := preload("res://scripts/ai/encounter.gd")
const RESIDENT_TREE := preload("res://scripts/ai/resident.tres")

class Resident extends "res://scripts/slime_forms/impact_target.gd":
	signal staggered
	# Survive three consecutive whips during the first attack windup.
	const MAX_HEALTH := 7
	var health: float = MAX_HEALTH
	var rest := 0.0
	var brain: BTPlayer
	var ai: Selector
	var lod := preload("res://scripts/ai/actor_lod.gd").new()
	var encounter := Encounter.new()

	func water_hit(amount: int, _direction: Vector3) -> void:
		impact_hit(amount, _direction)

	func impact_hit(amount: float, _direction: Vector3) -> void:
		if rest > 0 or collision_layer == PhysicsLayers.NONE:
			return
		health = maxf(0.0, health - amount)
		if health == 0:
			rest = 9.0
			collision_layer = PhysicsLayers.NONE
			set_solid(false)
			staggered.emit()


var plans_available := false

var people: Array[Dictionary] = []
var _player: Node3D
var _settings: Dictionary
var _flame: Node3D
var _time := 0.0
var _resources: Node3D
var _arrow: Node3D
var _flight := Vector3.ZERO
var _flight_left := 0.0
var _reflected := false
var _aim: Vector3
var _caster: Dictionary = {}
var _cooldown := 0.0
var _body_frame := -1
var _center: Vector3
var _inside := false
var _grid := AStarGrid2D.new()
# The croft and open-settlement guards share _person but use their own navigation.
var _patrol_grid: AStarGrid2D
var _doorways: Array[Dictionary] = []


static func footprint(origin: Vector3, gate_z: float) -> Rect2:
	var corner := origin + Vector3.BACK * gate_z + DECK_CENTER - DECK_SIZE * 0.5
	return Rect2(corner.x, corner.z, DECK_SIZE.x, DECK_SIZE.z)


func setup(player: Node3D, settings: Dictionary, resources: Node3D, site: Dictionary) -> void:
	_player = player
	player.form_changed.connect(func(_id, _body): _body_frame = Engine.get_physics_frames())
	_resources = resources
	_settings = settings
	global_position = site.gate
	_build_camp(site.get("kind") == "city", site.get("seed", 0))
	Sounds.hearth(self, _flame.position)
	_arrow = Node3D.new()
	_arrow.name = "FlyingArrow"
	_arrow.hide()
	add_child(_arrow)
	_person(CLUB, [Vector3(0, 0, -1.1), Vector3(0, 0, 1.35),
			Vector3(1.75, 0, 2.55), Vector3(-1.7, 0, 2.55), Vector3(0, 0, 1.35)])
	for side in [-1.0, 1.0]:
		_person(BOW if side < 0 else CLUB, [
				Vector3(side * 1.5, 0, -3.8), Vector3(side * 0.85, 0, -2.6),
				Vector3(side * 1.65, 0, -1.35)])
	for side in [-1.0, 1.0]:
		_person(CLUB if side < 0 else BOW, [
				Vector3(side * 4, 0, -8.7), Vector3(side * 4, 0, -1.6),
				Vector3(side * 2.6, 0, -5), Vector3(side * 0.6, 0, -8.7)])


## The preview and playable island share one architectural recipe, with physics only in play.
func preview(gate: Vector3, city: bool, library: RefCounted, detail := 0) -> void:
	set_physics_process(false)
	position = gate
	_build_camp(city, detail)
	bind_weather(library)


func bind_weather(library: RefCounted) -> void:
	Architecture.bind(self, library)


func _solid(at: Vector3, size: Vector3, surface: StringName = &"rock") -> void:
	if size.x > 2.0 and size.z > 1.0:
		weather_cover.append(AABB(global_position + at - size * 0.5, size))
	if _player == null:
		return
	var body := StaticBody3D.new()
	body.collision_layer = PhysicsLayers.SOLID_WORLD
	body.set_meta(&"surface_material", surface)
	body.position = at
	add_child(body)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)


func _build_camp(city := false, detail := 0) -> Architecture:
	var edge := floori((HALF_WIDTH - 0.6) / CELL)
	var rear := ceili((BACK + 0.6) / CELL)
	_patrol_grid = AStarGrid2D.new()
	for grid: AStarGrid2D in [_grid, _patrol_grid]:
		grid.region = Rect2i(-edge, rear, 2 * edge + 1, -rear - 1)
		grid.cell_size = Vector2.ONE * CELL
		grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		grid.update()
	var kit := Architecture.new()
	kit._random.seed = detail
	kit.deck(DECK_CENTER, DECK_SIZE, city)
	kit.gate()
	_solid(DECK_CENTER, DECK_SIZE, &"wood")
	_solid(Vector3(0, -0.12, 1.05), Vector3(2.3, 0.22, 1.3), &"wood")
	if city:
		for wall in kit.curtain:
			_solid(wall.get_center(), wall.size)
	else:
		_solid(Vector3(0, 0.58, BACK + 0.1), Vector3(DECK_SIZE.x, 1.16, 0.2))
	for side: float in [-1.0, 1.0]:
		if not city:
			_solid(Vector3(side * (HALF_WIDTH - 0.09), 0.58, BACK / 2), Vector3(0.18, 1.16, -BACK))
		for z in range(-13, 1, 2):
			for x in [3.7, HALF_WIDTH - 0.3]:
				_solid(Vector3(side * x, -1.15, z), Vector3(0.28, 2.2, 0.28), &"wood")
		var span := HALF_WIDTH - 1.0
		_solid(Vector3(side * (1 + span / 2), 0.63, 0), Vector3(span, 1.26, 0.22))
		_solid(Vector3(side, 1.15, 0), Vector3(0.32, 2.3, 0.45))
		for row in 3:
			var h := 3.6 if row == 1 else 2.25
			_house(kit, Vector3(side * 6.45, 0, -3.4 - row * 3.9), h, row + (3 if side > 0 else 0))
		_house(kit, Vector3(side * 2.45, 0, -11.2), 3.6 if side < 0 else 2.25, 6, side < 0 and not city)
		if city:
			_house(kit, Vector3(side * Architecture.GATE_HOUSE_X, 0, -1.55), 4.2, 7)
			_house(kit, Vector3(side * 2.45, 0, -7.7), 4.85, 8)
	if city:
		_house(kit, Vector3(0, 0, -9.5), 6.5, 9, true)
	var hearth := Vector3(0, 0, -2.9)
	_mark_cells(hearth, Vector2(0.72, 0.72))
	_solid(hearth + Vector3.UP * 0.1, Vector3(0.72, 0.2, 0.72))
	_flame = kit.hearth(self, hearth)
	kit.attach(self)
	if _player:
		for home in kit.buildings.models:
			if home.door.x > 0 and home.room:
				var threshold := home.pose.translated_local(Vector3.BACK * home.entry)
				_doorways.append({"pose": threshold, "half": home.door.x / 2, "depth": home.room.depth})
				# Leave a cell of margin for grid rounding. Narrow alleys must remain connected.
				var depth := LANDING_DEPTH + CELL
				var span := (threshold.basis * Vector3(home.door.x, 0, depth)).abs()
				_mark_cells(threshold * (Vector3.BACK * (depth / 2)), Vector2(span.x, span.z), true)
		var rooms := StaticBody3D.new()
		rooms.collision_layer = PhysicsLayers.SOLID_WORLD
		rooms.name = "BuildingCollision"
		add_child(rooms)
		for faces in kit.buildings.solid_chunks():
			var shape := ConcavePolygonShape3D.new()
			shape.backface_collision = true
			shape.set_faces(faces)
			var collider := CollisionShape3D.new()
			collider.shape = shape
			rooms.add_child(collider)
	for local in kit.weather_cover:
		weather_cover.append(global_transform * local)
	drip_edges.append_array(kit.drip_edges)
	return kit


func _mark_cells(at: Vector3, size: Vector2, landing := false) -> void:
	var center := Vector2(at.x, at.z)
	var bounds := Rect2(center - size / 2, size).grow(0.38)
	for x in range(floori(bounds.position.x / CELL), ceili(bounds.end.x / CELL) + 1):
		for z in range(floori(bounds.position.y / CELL), ceili(bounds.end.y / CELL) + 1):
			var cell := Vector2i(x, z)
			if _grid.is_in_boundsv(cell) and bounds.has_point(_grid.get_point_position(cell)):
				if landing:
					_patrol_grid.set_point_weight_scale(cell, 2.0)
				else:
					_grid.set_point_solid(cell)
					_patrol_grid.set_point_solid(cell)


func _house(kit: Architecture, house: Vector3, h: float, variant: int, tower := false) -> void:
	_mark_cells(house, Vector2(1.92, 2.3))
	# Patrols skirt the plot. Only the cut shell and furniture block the player.
	kit.house(house, h, variant, tower)


## The walled layout occupies some of the open village's patrol stops.
## Prefer a nearby free stop off the landing, keeping the exterior gate loop intact.
func _patrol_stop(wanted: Vector3) -> Vector3:
	var cell := _cell(wanted)
	if wanted.z >= 0 or (not _grid.is_point_solid(cell) and _patrol_grid.get_point_weight_scale(cell) == 1):
		return wanted
	var best := INF
	var stop := wanted
	for row in range(_grid.region.position.y, _grid.region.end.y):
		for col in range(_grid.region.position.x, _grid.region.end.x):
			var id := Vector2i(col, row)
			if _grid.is_point_solid(id) or _patrol_grid.get_point_weight_scale(id) > 1:
				continue
			var p := _grid.get_point_position(id)
			var distance := p.distance_squared_to(Vector2(wanted.x, wanted.z))
			if distance < best:
				best = distance
				stop = Vector3(p.x, 0, p.y)
	return stop


func _person(model: PackedScene, path: Array) -> void:
	if _patrol_grid:
		path = path.map(_patrol_stop)
	var body := Resident.new()
	body.collision_layer = PhysicsLayers.NONE
	body.collision_mask = PhysicsLayers.NONE
	body.monitoring = false
	var hitbox := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.37
	capsule.height = 1.5
	hitbox.shape = capsule
	hitbox.position.y = 0.75
	body.add_child(hitbox)
	body.add_solid(hitbox, 5.0, &"metal")
	body.set_meta(&"weapon_material", &"wood")
	body.staggered.connect(func():
		plans_available = true
		Sounds.play_at(self, "stagger", body.global_position)
	)
	add_child(body)
	body.position = path[0]
	var visual := model.instantiate() as Node3D
	body.add_child(visual)
	var contact := Contact.new(visual, model == BOW)
	if contact.arrow_mesh != null and _arrow.get_child_count() == 0:
		var shaft := MeshInstance3D.new()
		shaft.mesh = contact.arrow_mesh
		var bounds := shaft.get_aabb()
		shaft.position = -bounds.get_center() - Vector3.BACK * bounds.size.z * 0.5
		_arrow.add_child(shaft)
	var player := visual.get_node("AnimationPlayer") as AnimationPlayer
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	for clip in [&"Walk", &"Run"]:
		player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	var sign := Label3D.new()
	body.add_child(sign)
	sign.position.y = 2.14
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.font_size = 64
	sign.pixel_size = 0.005
	sign.modulate = LIGHT
	sign.text = "!"
	sign.hide()
	body.encounter.attach(body, Encounter.Kind.HUMAN, 1.22)
	body.add_child(body.lod)
	body.brain = Brain.attach(body, RESIDENT_TREE, self)
	var person := {"body": body, "anim": player, "bow": model == BOW, "path": path, "index": 1, "sign": sign,
			"contact": contact, "shown_health": 0, "shift": people.size(), "duty": &"patrol",
			"state": "patrol", "wait": people.size() * 0.8, "route": [], "laps": 0}
	body.brain.blackboard.set_var(&"person", person)
	people.append(person)


func _physics_process(delta: float) -> void:
	if _body_frame == Engine.get_physics_frames():
		return
	_time += delta
	_flame.scale.y = 1.0 + 0.16 * sin(11.0 * _time)
	_center = _player.body.body_center()
	var local := to_local(_center)
	_inside = absf(local.x) < HALF_WIDTH - 0.18 and local.z < 0.0 and local.z > BACK + 0.2 and local.y > 0.0
	if _inside:
		_resources.visited["outpost/%.3f/%.3f" % [global_position.x, global_position.z]] = true
	_update_people(delta)


func _update_people(delta: float) -> void:
	_cooldown = maxf(0, _cooldown - delta)
	var hour := 9.0
	if _resources.terrain and _resources.terrain.weather:
		hour = _resources.terrain.weather.hour()
	for person in people:
		person.duty = Routine.duty(hour, person.shift, people.size())
		var body: Resident = person.body
		if not body.can_process():
			continue
		body.collision_layer = PhysicsLayers.TARGET if body.rest <= 0 and _inside and _on_duty(body) else PhysicsLayers.NONE
		var before := body.global_position
		body.encounter.visible = body.rest <= 0.0
		var routine: bool = not _inside and body.rest <= 0.0 and person.state == "patrol" \
				and _caster != person and body.recoil.is_zero_approx() and not _patrol_interrupted()
		var decide := body.lod.begin(delta, _center, not routine)
		body.encounter.sense(delta, body.encounter.visible and can_watch(person), not body.lod.near)
		var anim: AnimationPlayer = person.anim
		var manual := body.lod.pose_interval > 0.0
		if manual != (anim.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL):
			anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL if manual \
					else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
		var changed: bool = body.encounter.interested() or body.ai.current not in [&"Patrol", &"Break"] \
				or (body.ai.current == &"Break") != (person.duty != &"patrol")
		body.lod.tick_tree(body.brain, body.ai, delta, decide or changed)
		if manual and body.lod.pose_due:
			anim.advance(body.lod.pose_delta)
		body.walk_velocity = (body.global_position - before) / delta
	if _inside and _resources.outing != null and _resources.outing.adult != null:
		_resources.outing.assist(people, _center)
	if _flight_left > 0.0:
		_advance_arrow(delta)
	if not _caster.is_empty() and _caster.body.can_process():
		_attack(delta)


func _patrol_interrupted() -> bool:
	return false


func _on_duty(body: Resident) -> bool:
	return body.position.z < 0


func _attack(delta: float) -> void:
	if _caster.state != "alert":
		_arrow.hide()
		_caster = {}
		return
	var anim: AnimationPlayer = _caster.anim
	var time := anim.current_animation_position
	var contact: Contact = _caster.contact
	_face(_caster, to_local(_aim) - _caster.body.position, delta)
	if _resources.guard:
		_resources.guard.face_threat(_caster.body.global_position)
	if _caster.bow:
		if time < Contact.DRAW:
			return
		var start := contact.skin_pose() * contact.grip
		_arrow.global_position = start
		_arrow.look_at(_aim, Vector3.UP, true)
		_arrow.show()
		if time < Contact.RELEASE:
			return
		_flight = start.direction_to(_aim) * float(_settings.arrow_mps)
		_reflected = false
		_flight_left = 1.5
		Sounds.play_at(self, "arrow", start)
	elif time >= Contact.SWING_START:
		var point := contact.swing_contact(_player.body.body_rid())
		if point.is_finite():
			var attacker: Resident = _caster.body
			var incoming := attacker.global_position.direction_to(_center).slide(Vector3.UP).normalized()
			_resources.receive_attack(_settings.contact_damage, incoming,
					_repel.bind(attacker, incoming, anim, point), point)
		elif time < Contact.SWING_END:
			return
	else:
		return
	_cooldown = _settings.recovery_s
	_caster = {}


func _repel(strength: float, attacker: Resident, incoming: Vector3, anim: AnimationPlayer, point: Vector3) -> void:
	if is_instance_valid(attacker) and attacker.rest <= 0.0:
		# Pull the weapon back from the actual contact pose during knockback.
		var strike := anim.current_animation_position
		anim.play(&"ClubAttack", 0.0, -1.45, true)
		anim.seek(strike, true)
		attacker.exchange_impulse(_player.body.get_node("Slime").total_mass, 7.0 * strength, incoming)
		_resources.feedback.report(&"counter", _player.body.get_node("Slime"), attacker, point, -incoming, strength)


func _return_arrow(strength: float, at: Vector3, incoming: Vector3) -> void:
	_arrow.set_meta(&"impact_material", &"metal")
	_resources.feedback.report(&"arrow_counter", _player.body.get_node("Slime"), _arrow, at, -incoming.normalized(), strength)
	_reflected = true
	_flight = -incoming * lerpf(0.65, 1.0, strength)
	_flight_left = 1.5
	_arrow.global_position = at
	_arrow.look_at(at + _flight, Vector3.UP, true)
	_arrow.show()


func _advance_arrow(delta: float) -> void:
	# The node origin is the tip. The first surface on this step wins, even
	# if the arrow crosses the entire soft body between physics frames.
	var start := _arrow.global_position
	var end := start + _flight * delta
	var ray := PhysicsRayQueryParameters3D.create(start, end, PhysicsLayers.WORLD_AND_PLAYER)
	if _reflected:
		ray.collision_mask = PhysicsLayers.WORLD_AND_TARGET
		ray.collide_with_areas = true
	ray.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	_flight_left -= delta
	if hit.is_empty() and _flight_left > 0.0 and _inside:
		_arrow.global_position = end
		return
	_arrow.hide()
	_flight_left = 0.0
	if _reflected:
		var target := hit.get("collider") as Resident
		if _inside and target:
			target.impact_hit(1.0, _flight.normalized())
		_reflected = false
	elif _inside and hit.get("rid") == _player.body.body_rid():
		_resources.receive_attack(_settings.contact_damage, _flight,
				_return_arrow.bind(hit.position, _flight), hit.position)


func recover(person: Dictionary, delta: float) -> void:
	var body: Resident = person.body
	if person.state != "rest":
		person.state = "rest"
		person.anim.stop()
		person.erase("target")
		body.scale = Vector3.ONE * 0.65
		person.sign.show()
		person.sign.text = "..."
	body.rest = maxf(0, body.rest - delta)
	if body.rest == 0:
		body.set_solid(true)
		body.health = Resident.MAX_HEALTH
		body.scale = Vector3.ONE
		person.state = "return"


func sees_player(person: Dictionary) -> bool:
	var body: Resident = person.body
	var eye := body.global_position + Vector3.UP * 1.22
	var radius := float(_settings.leave_m if person.state == "alert" else _settings.notice_m)
	if not _inside or not _on_duty(body) or eye.distance_squared_to(_center) > radius * radius:
		return false
	var query := PhysicsRayQueryParameters3D.create(eye, _center, PhysicsLayers.WORLD)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## The grid routes patrols around the footprint. A direct chase into a
## blocked cell would stop a solid guard in the only way out. Approach the
## nearer jamb while the player is in a room or on its landing.
func _door_approach(guard: Vector3, goal: Vector3, pursuing: bool) -> Vector3:
	for door in _doorways:
		var pose: Transform3D = door.pose
		var local := pose.inverse() * goal
		var half: float = door.half
		if absf(local.x) > half or local.z < -door.depth or local.z > LANDING_DEPTH:
			continue
		var from := pose.inverse() * guard
		if not pursuing and (absf(from.x) >= half + 0.29 or from.z > 2.1 or from.z < 0):
			continue
		var side := 1 if from.x >= 0 else -1
		for direction in [side, -side]:
			var foot := pose * Vector3(direction * (half + 0.39), 0, 0.73)
			if not _grid.is_point_solid(_cell(foot)):
				return foot
	return Vector3.INF


func alert(person: Dictionary, delta: float) -> void:
	if person.state != "alert" or person.shown_health != person.body.health:
		person.state = "alert"
		person.erase("target")
		person.shown_health = person.body.health
		person.sign.show()
		person.sign.text = "!  " + person.body.health_text(person.shown_health, Resident.MAX_HEALTH)
	var offset: Vector3 = _center - person.body.global_position
	offset.y = 0
	var distance := offset.length()
	var reach := float(_settings.notice_m) if person.bow else CLUB_REACH
	if _caster == person:
		return
	var target := to_local(_center)
	var flank := _door_approach(person.body.position, target, distance > reach)
	if flank.is_finite() and person.body.position.distance_to(flank) > 0.04:
		_move(person, flank, RUN_SPEED, delta)
		return
	if distance > reach:
		if flank.is_finite():
			person.anim.stop()
			_face(person, global_basis.inverse() * offset, delta)
		else:
			_move(person, target, RUN_SPEED, delta)
		return
	_face(person, global_basis.inverse() * offset, delta)
	var anim: AnimationPlayer = person.anim
	if _caster.is_empty() and _cooldown <= 0:
		_caster = person
		_aim = _center
		person.contact.previous.clear()
		if person.bow:
			Sounds.play_at(self, "bow_draw", person.body.global_position)
		var clip := &"BowAttack" if person.bow else &"ClubAttack"
		# Align each clip's strike with the windup. The club still needs mesh contact.
		var strike := Contact.RELEASE if person.bow else Contact.SWING_CENTER
		var rate := strike / float(_settings.windup_s)
		anim.play(clip, 0.08, rate)
	elif anim.current_animation in ["Walk", "Run"]:
		anim.stop()


func rejoin(person: Dictionary, delta: float) -> void:
	if person.state == "alert":
		person.state = "return"
		person.erase("target")
		person.anim.stop()
		person.wait = _settings.calm_s if _inside else 0.0
	walk_route(person, delta)


func can_pause(person: Dictionary) -> bool:
	return not _inside and person.state == "patrol" and _caster != person


func take_break(person: Dictionary) -> void:
	person.anim.stop()
	person.sign.text = tr("Meal break") if person.duty == &"meal" else tr("Zzz")
	person.sign.show()


func can_watch(person: Dictionary) -> bool:
	return not _inside and person.state == "patrol" and (person.wait > 0.0 or not _on_duty(person.body))


func watch(person: Dictionary, delta: float) -> void:
	# Keep the route clock and stride. Only turn to look while passing.
	var direction: Vector3 = to_local(person.body.encounter.target.global_position) - person.body.position
	walk_route(person, delta)
	_face(person, direction, delta)


func walk_route(person: Dictionary, delta: float) -> void:
	var body: Resident = person.body
	person.sign.hide()
	if person.wait > 0:
		person.wait -= delta
		return
	var goal: Vector3 = person.path[person.index]
	var speed := 1.2 if person.state == "return" else 0.85
	if goal.z >= 0 and body.position.z < 0 and absf(body.position.x) > 0.45:
		# Return through the opening even after a chase along the fence.
		_move(person, Vector3(0, 0, -0.75), speed, delta)
	elif goal.z >= 0 or body.position.z >= 0:
		_step(person, goal, speed, delta)
	else:
		_move(person, goal, speed, delta)
	if body.position.is_equal_approx(goal):
		person.anim.stop()
		person.erase("target")
		person.index = (person.index + 1) % person.path.size()
		person.wait = 0.6
		if person.index == 1:
			person.state = "patrol"
			person.laps += 1
			person.wait = 2.5


func _cell(point: Vector3) -> Vector2i:
	return Vector2i((Vector2(point.x, point.z) / CELL).round()).clamp(
			_grid.region.position, _grid.region.end - Vector2i.ONE)


func _move(person: Dictionary, goal: Vector3, speed: float, delta: float) -> void:
	var body: Resident = person.body
	goal.y = 0
	var target := _cell(goal)
	if not person.has("target") or target != person.target:
		person.target = target
		var grid := _patrol_grid if _patrol_grid and person.state != "alert" else _grid
		person.route = grid.get_id_path(_cell(body.position), target, true)
		if not person.route.is_empty():
			person.route.pop_front()
	var waypoint := goal
	if not person.route.is_empty():
		var pos := _grid.get_point_position(person.route.front())
		waypoint = Vector3(pos.x, 0, pos.y)
		if body.position.distance_to(waypoint) <= speed * delta:
			person.route.pop_front()
	elif _grid.is_point_solid(target):
		person.anim.pause()
		return
	_step(person, waypoint, speed, delta)


func _step(person: Dictionary, goal: Vector3, speed: float, delta: float) -> void:
	var body: Resident = person.body
	if not body.recoil.is_zero_approx():
		person.erase("target")
		return
	_face(person, goal - body.position, delta)
	body.position = body.position.move_toward(goal, speed * delta)
	var clip := &"Run" if speed == RUN_SPEED else &"Walk"
	var anim: AnimationPlayer = person.anim
	if anim.current_animation != clip or not anim.is_playing():
		anim.play(clip, 0.1)


func _face(person: Dictionary, direction: Vector3, delta: float) -> void:
	var body: Resident = person.body
	if direction.length_squared() > 0.001:
		body.rotation.y = lerp_angle(body.rotation.y, atan2(direction.x, direction.z), minf(1.0, delta * 9))
