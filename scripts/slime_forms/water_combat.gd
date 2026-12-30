extends Node3D

const Sounds := preload("res://data/GameAudio.tres")

signal water_contact(start: Vector3, end: Vector3, radius: float)
signal whip_started

const Cap := preload("res://scripts/slime_forms/practice_cap.gd")
const ImpactTarget := preload("res://scripts/slime_forms/impact_target.gd")
const WorldSurface := preload("res://scripts/environment/world_surface.gd")
const Effects := preload("res://scripts/slime_forms/water_attack_view.gd")

class RinseTarget extends Area3D:
	var oil: RefCounted

	func water_hit(_amount: int, _direction: Vector3) -> void:
		oil.rinse_pending = true

var _rinse_target: RinseTarget
var _player: Node3D
var _colony: Node3D
var _camera: Camera3D
var _settings: Dictionary
var _view := Effects.new()
var _pending := &""
var _recovery := 0.0
var _duration := 0.0
var _swing := false
var _forward := Vector3.FORWARD
var _struck := {}
var _marbles: Array[Dictionary] = []
var _body_frame := -1
var _primitive: SoftBody3D
var _pounce_left := 0.0
var _pounce_charge := 0.0
var _pounce_shape := SphereShape3D.new()
var _pounce_hits: Array[RID] = []


func setup(player: Node3D, colony: Node3D, camera: Camera3D, lane: Vector3) -> void:
	_player = player
	_colony = colony
	_camera = camera
	_settings = colony.settings.water_combat
	var guard := preload("res://scripts/slime_forms/primitive_guard.gd").new()
	add_child(guard)
	guard.setup(colony)
	add_child(_view)
	_view.setup(colony.hud)
	for side in [-0.5, 0.5]:
		var cap := Cap.new()
		add_child(cap)
		cap.global_position = lane + Vector3(side * _settings.practice_spacing_m, 0, _settings.practice_row_z)
	player.form_changed.connect(_body_changed)
	_body_changed(player.form_id, player.body)


func _body_changed(id: String, body: Node3D) -> void:
	_primitive = null
	_pounce_left = 0.0
	if id == "primitive":
		_primitive = body.get_node("Slime")
		_primitive.collision_mask |= PhysicsLayers.IMPACT_SOLID
		_primitive.pounced.connect(_start_pounce)
	if id == "water":
		_body_frame = Engine.get_physics_frames()
		return
	_pending = &""
	_swing = false
	_view.stop_whip()
	_view.aim.hide()


func _unhandled_input(event: InputEvent) -> void:
	if not _player.accepts_actions():
		return
	if get_tree().has_group(&"open_game_menu"):
		return
	if _primitive and event.is_action(&"water_marble"):
		if _primitive.guarding or _colony.preview or get_tree().has_group(&"crest_helm"):
			return
		if event is InputEventMouseButton and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			return
		_primitive.aim_pounce(-_camera.movement_basis().z, event.is_pressed())
		get_viewport().set_input_as_handled()
		return
	if _player.form_id != "water" or _colony.preview or _recovery > 0.0 or _pending != &"":
		return
	if event is InputEventMouseButton and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	for action in [&"water_whip", &"water_marble"]:
		if event.is_action_pressed(action):
			_pending = action
			get_viewport().set_input_as_handled()
			return


func _start_pounce() -> void:
	# The controller clears its charge immediately after takeoff.
	_pounce_charge = _primitive.jump_charge_fraction()
	Sounds.play_at(self, "pounce", _primitive.body_center(), lerpf(0.45, 1.0, _pounce_charge))
	_pounce_left = 0.55
	_pounce_hits.clear()


func _pounce_contacts(delta: float) -> void:
	_pounce_left -= delta
	var velocity: Vector3 = _player.body.body_velocity()
	var center: Vector3 = _player.body.body_center()
	var direction := velocity.normalized() if not velocity.is_zero_approx() else Vector3.FORWARD
	_pounce_shape.radius = _player.body.body_extent(direction)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _pounce_shape
	query.transform.origin = center
	query.collision_mask = PhysicsLayers.TARGET
	query.collide_with_bodies = false
	query.collide_with_areas = true
	query.exclude = _pounce_hits
	var space := get_world_3d().direct_space_state
	var hit := space.get_rest_info(query)
	if hit.is_empty():
		return
	var target := instance_from_id(hit.collider_id) as ImpactTarget
	_pounce_hits.append(hit.rid)
	if not target:
		return
	var speed := target.closing_speed(velocity, hit.normal)
	var damage := target.impact_damage(_primitive.total_mass, speed, hit.normal)
	damage *= float(_primitive.ground_motion.get("pounce_damage", 1.0))
	if damage <= 0.0:
		return
	var ray := PhysicsRayQueryParameters3D.create(center, hit.point, PhysicsLayers.WORLD, [_player.body.body_rid()])
	if not space.intersect_ray(ray).is_empty():
		return
	target.impact_hit(damage, -hit.normal)
	var impulse := target.exchange_impulse(_primitive.total_mass, speed, hit.normal)
	_primitive.apply_central_impulse(impulse)
	_colony.resources.feedback.report(&"pounce", _primitive, target, hit.point, -hit.normal, damage, _pounce_charge)


func _sync_rinse_target() -> void:
	var home: Node3D = _colony.home
	if not is_instance_valid(home):
		return
	var oil: RefCounted = home.oil_reaction
	var active: bool = oil.exposed() or oil.burning
	if active and not is_instance_valid(_rinse_target):
		_rinse_target = RinseTarget.new()
		_rinse_target.oil = oil
		_rinse_target.collision_mask = PhysicsLayers.NONE
		_rinse_target.monitoring = false
		var collider := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = 1.0
		collider.shape = sphere
		_rinse_target.add_child(collider)
		home.add_child(_rinse_target)
	if is_instance_valid(_rinse_target):
		_rinse_target.position = home._body.position
		_rinse_target.scale = Vector3.ONE * home._radius
		_rinse_target.collision_layer = PhysicsLayers.TARGET if active else PhysicsLayers.NONE


func _physics_process(delta: float) -> void:
	if _primitive:
		var menu := get_tree().has_group(&"open_game_menu") or get_tree().has_group(&"crest_helm")
		var cursor := DisplayServer.get_name() != "headless" and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
		if _colony.preview or menu or cursor:
			_primitive.cancel_pounce()
		if _pounce_left > 0.0 and not _colony.resources.feedback.is_stopped(_primitive):
			_pounce_contacts(delta)
	_sync_rinse_target()
	_recovery = maxf(0.0, _recovery - delta)
	_advance_marbles(delta)
	if _body_frame == Engine.get_physics_frames():
		return
	if _player.form_id != "water" or _colony.preview:
		_pending = &""
		_view.aim.hide()
		_view.stop_whip()
		_swing = false
		return
	var center: Vector3 = _player.body.body_center()
	var aim := center + Vector3.UP * 0.06
	var start := aim
	if _pending == &"water_whip" or (_swing and _pending == &""):
		# The XPBD body sits higher. Sweep from its lower flank and keep
		# the projectile and aiming ray on the original sight line.
		start = center + Vector3.DOWN * (0.25 * _player.body.body_extent(Vector3.DOWN))
	var facing: Vector3 = -_camera.movement_basis().z
	if _pending != &"":
		_swing = _pending == &"water_whip"
		_pending = &""
		_duration = _settings.whip_duration_s if _swing else _settings.marble_recovery_s
		_recovery = _duration
		Sounds.play_at(self, "whip" if _swing else "marble", start)
		if _swing:
			whip_started.emit()
			_forward = facing
			_struck.clear()
		else:
			var orb := _view.marble(facing)
			orb.global_position = start
			_marbles.append({"orb": orb, "direction": facing, "remaining": _settings.marble_range_m})
	if _swing:
		_sweep(start, delta)
	_show_aim(aim, facing)


func _trace(start: Vector3, end: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(start, end, PhysicsLayers.WORLD_AND_TARGET)
	query.collide_with_areas = true
	query.hit_from_inside = true
	return get_world_3d().direct_space_state.intersect_ray(query)


func _show_aim(start: Vector3, facing: Vector3) -> void:
	var end := start + facing * float(_settings.marble_range_m)
	var hit := _trace(start, end)
	var point: Vector3 = hit.get("position", end)
	_view.aim.visible = not _camera.is_position_behind(point)
	_view.aim.scale = Vector2.ONE * maxf(1.0, get_viewport().get_visible_rect().size.y / 1080.0)
	_view.aim.position = _camera.unproject_position(point)
	_view.aim.on_target = not hit.is_empty() and hit.collider.has_method("water_hit")
	_view.aim.recovery = _recovery / _duration if _duration > 0.0 else 0.0
	_view.aim.queue_redraw()


func _sweep(start: Vector3, delta: float) -> void:
	if _recovery <= 0.0:
		_swing = false
		_view.stop_whip()
		return
	var phase := 1.0 - _recovery / _duration
	var previous := maxf(0.0, phase - delta / _duration)
	var arc := deg_to_rad(_settings.whip_arc_deg)
	var end := start
	# Sample the entire swept angle even when a physics tick crosses a small cap.
	var steps := maxi(1, ceili((phase - previous) * arc / 0.07))
	for i in steps:
		var t := lerpf(previous, phase, (i + 1.0) / steps)
		var direction := _forward.rotated(Vector3.UP, arc * (0.5 - t))
		var extension := smoothstep(0.0, 0.23, t) * (1.0 - smoothstep(0.75, 1.0, t))
		var reach := lerpf(0.22, _settings.whip_reach_m, extension)
		end = start + direction * reach
		var hit := _trace(start, end)
		if not hit.is_empty():
			end = hit.position
			var target: Object = hit.collider
			if not _struck.has(target):
				_struck[target] = true
				if target.has_method("water_hit"):
					target.water_hit(2, direction)
					_view.splash(end)
				if target is ImpactTarget:
					_colony.resources.feedback.report(&"whip", _player.body, target, end, direction, 2.0)
				else:
					var part := WorldSurface.contact_part(target, hit.shape)
					_colony.resources.feedback.report(&"whip_surface", _player.body, part, end, direction, 1.0)
		water_contact.emit(start, end, 0.20)
	_view.whip(start, end, phase)


func _advance_marbles(delta: float) -> void:
	for i in range(_marbles.size() - 1, -1, -1):
		var marble := _marbles[i]
		var orb: Node3D = marble.orb
		var step := minf(float(_settings.marble_speed_mps) * delta, marble.remaining)
		var end: Vector3 = orb.global_position + marble.direction * step
		var hit := _trace(orb.global_position, end)
		water_contact.emit(orb.global_position, hit.get("position", end), 0.135)
		marble.remaining -= step
		if hit.is_empty() and marble.remaining > 0.0:
			orb.global_position = end
			continue
		if not hit.is_empty():
			if hit.collider.has_method("water_hit"):
				hit.collider.water_hit(1, marble.direction)
			if hit.collider is RinseTarget:
				Sounds.play_at(self, "water_hit", hit.position)
			else:
				var kind := &"marble" if hit.collider is ImpactTarget else &"wall_splash"
				var part := WorldSurface.contact_part(hit.collider, hit.shape)
				_colony.resources.feedback.report(kind, orb, part, hit.position, marble.direction, 1.0)
			_view.splash(hit.position)
		orb.queue_free()
		_marbles.remove_at(i)
