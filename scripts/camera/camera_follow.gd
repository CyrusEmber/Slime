extends Camera3D

@export var target_path: NodePath
@export var offset := Vector3(0, 1.35, 4.3)
@export var shoulder_offset := 0.55
@export var look_height := 0.48
@export var smooth := 8.0
@export var critically_damped := false
## Height above the waterline at which the follow camera stops sinking. Water
## has no collider, so the obstacle ray never sees it; without this ramp the
## view snaps through the surface.
@export var water_ramp_m := 0.5

const Obstruction := preload("res://scripts/camera/camera_obstruction.gd")
const COLLISION_MARGIN := Obstruction.COLLISION_MARGIN
const CLOSE_DISTANCE := Obstruction.CLOSE_DISTANCE
const FRAME_RADIUS := Obstruction.FRAME_RADIUS
const ORBIT_SENSITIVITY := 0.008
const MAX_ELEVATION := PI * 4.0 / 9.0
const MIN_ELEVATION := -MAX_ELEVATION
const MAX_GRADE := 0.6
const TAKEOVER_ACTIONS := [
	&"move_left", &"move_right", &"move_forward", &"move_back",
	&"jump", &"crawl", &"roll", &"water_marble", &"water_whip",
]
const Settings := preload("res://scripts/camera/slime_camera.gd")
const Action := preload("res://scripts/camera/camera_action.gd")
const Vista := preload("res://scripts/camera/camera_vista.gd")
const Shake := preload("res://scripts/camera/camera_shake.gd")

var tuning: Settings
var action: Action
var vista: Vista
var shake: Shake
var _obstruction: Obstruction
var _on_camera_ramp := false
var interior_weight := 0.0
var interior_door: Node3D
var _clearance: float:
	get: return _obstruction.clearance
var _previous_center := Vector3.INF
var _previous_orbit := Vector2.ZERO
var _settling_turn := false
var _target: Node3D
var _form_target := false
var _seed_form_center := false
var _arrival_pending := false
var _follow_center := Vector3.ZERO
var _follow_velocity := Vector3.ZERO
var _ground_grade := 0.0
var _body_height := INF
var sensitivity := 1.0
var _orbit_yaw := 0.0
var _orbit_pitch := 0.0
var _profile_transition: Tween
var _fire_time := 0.0
var _fire_view := Transform3D.IDENTITY


func _init(settings: Settings = preload("res://data/SlimeCamera.tres")) -> void:
	tuning = settings
	action = Action.new(settings)
	vista = Vista.new(settings)
	_obstruction = Obstruction.new(settings)
	shake = Shake.new(settings)
	add_child(shake)


func configure_play() -> void:
	shoulder_offset = tuning.shoulder_offset
	look_height = tuning.look_height
	critically_damped = tuning.critically_damped


func face_exit() -> void:
	_orbit_pitch = deg_to_rad(tuning.opening_pitch) - _base_elevation()


func framing_fire() -> bool:
	return _fire_time > 0.0


func frame_fire(focus: Vector3, eye: Vector3) -> void:
	_fire_view = Transform3D(Basis.IDENTITY, eye).looking_at(focus)
	_fire_time = 2.25


func frame_opening(point: Vector3) -> void:
	fov = vista.begin_opening(point, Vector2(_orbit_yaw, _orbit_pitch), fov)


func _end_opening() -> void:
	take_over_vista()
	if vista.opening_weight > 0.0:
		fov = vista.normal_fov
	vista.reset()


func _ready() -> void:
	if not _form_target:
		_target = get_node_or_null(target_path) as SoftBody3D
	_follow_center = global_position - offset - movement_basis().x * shoulder_offset
	_capture_mouse.call_deferred()

func retarget(body: SoftBody3D, spawn_center: Vector3) -> void:
	_end_opening()
	action.reset()
	shake.clear()
	_obstruction.reset()
	_previous_center = Vector3.INF
	_settling_turn = false
	_target = body
	_form_target = false
	_seed_form_center = false
	_follow_center = spawn_center
	_follow_velocity = Vector3.ZERO


## Align station shortcuts with the forward approach to the trials.
func reset_orbit() -> void:
	_end_opening()
	action.reset()
	shake.clear()
	_obstruction.reset()
	_previous_center = Vector3.INF
	_settling_turn = false
	_orbit_yaw = 0.0
	_orbit_pitch = 0.0
	_follow_velocity = Vector3.ZERO
	_seed_form_center = _form_target


## GM travel has a known spawn point before Jolt publishes the new body.
func arrive(point: Vector3, focus: Vector3) -> void:
	reset_orbit()
	_follow_center = point
	_arrival_pending = true
	_seed_form_center = false
	var back := point - focus
	if Vector2(back.x, back.z).length_squared() > 0.001:
		_orbit_yaw = atan2(back.x, back.z) - atan2(offset.x, offset.z)
	reset_physics_interpolation()


## Keep the orbit and follow spring when swapping forms.
func follow_form(body: Node3D, camera_profile: Dictionary) -> void:
	_end_opening()
	var first_target := not _form_target and not is_instance_valid(_target)
	_target = body
	_form_target = true
	_seed_form_center = _seed_form_center or first_target
	var distance := float(camera_profile["distance_m"])
	var elevation := deg_to_rad(float(camera_profile["pitch_deg"]))
	var azimuth := atan2(offset.x, offset.z)
	var next_offset := Vector3(
		sin(azimuth) * cos(elevation), sin(elevation), cos(azimuth) * cos(elevation)
	) * distance
	var next_fov := float(camera_profile["fov_deg"])
	var next_smooth := float(camera_profile["follow_rate"]) * (tuning.follow_percent * 0.01)
	var duration := float(camera_profile["transition_s"]) * (tuning.transition_percent * 0.01)
	if _profile_transition != null:
		_profile_transition.kill()
		_profile_transition = null
	if _seed_form_center or duration <= 0.0 or not is_inside_tree():
		offset = next_offset
		fov = next_fov
		smooth = next_smooth
		return

	_profile_transition = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_profile_transition.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT).set_parallel()
	_profile_transition.tween_property(self, "offset", next_offset, duration)
	_profile_transition.tween_property(self, "fov", next_fov, duration)
	_profile_transition.tween_property(self, "smooth", next_smooth, duration)


func _capture_mouse() -> void:
	if get_tree().paused or OS.get_environment("SLIME_AUTOMATION") == "1":
		return
	if current and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _exit_tree() -> void:
	if current and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _input(event: InputEvent) -> void:
	if get_tree().has_group(&"open_game_menu"):
		return
	if not current:
		return
	if (vista.arc != 0.0 or _fire_time > 0.0) and _vista_input(event):
		take_over_vista()
	if event.is_action_pressed("close_menu") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_viewport().set_input_as_handled()
		return

	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		if event is InputEventMouseButton and event.pressed and event.is_action_pressed("capture_camera"):
			if get_viewport().gui_get_hovered_control() is BaseButton:
				return
			_capture_mouse()
			get_viewport().set_input_as_handled()
		return
	if not is_physics_processing() or not event is InputEventMouseMotion:
		return

	_orbit_yaw = wrapf(_orbit_yaw - event.relative.x * ORBIT_SENSITIVITY * sensitivity, -PI, PI)
	var base_elevation := _base_elevation()
	_orbit_pitch = clampf(
		_orbit_pitch + event.relative.y * ORBIT_SENSITIVITY * sensitivity,
		MIN_ELEVATION - base_elevation, MAX_ELEVATION - base_elevation
	)
	get_viewport().set_input_as_handled()

func movement_basis() -> Basis:
	return Basis(Vector3.UP, _orbit_yaw + atan2(offset.x, offset.z))


func _vista_input(event: InputEvent = null) -> bool:
	if event is InputEventMouseMotion:
		return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not event.relative.is_zero_approx()
	if event == null and get_tree().has_group(&"open_game_menu"):
		return true
	for control in TAKEOVER_ACTIONS:
		var pressed := event.is_action_pressed(control) if event else Input.is_action_pressed(control)
		if pressed:
			return true
	return false


func vista_ready(speed: float, position: float, beat: float, delta: float) -> bool:
	var idle := current and not _vista_input() and speed <= 0.28
	return vista.ready_on_beat(-global_basis.z, idle, position, beat, delta)


func take_over_vista() -> void:
	_fire_time = 0.0
	if vista.arc == 0.0:
		return
	# Only an interruption commits the visible heading to player controls.
	_previous_orbit += Vector2(vista.turn, vista.lift)
	_orbit_yaw = wrapf(_orbit_yaw + vista.turn, -PI, PI)
	_orbit_pitch += vista.lift
	vista.stop()


func start_vista() -> void:
	vista.start(get_world_3d().direct_space_state, _target.body_center(), _target.body_rid(),
			global_position, movement_basis().z, _base_elevation() + _orbit_pitch, offset.length(), COLLISION_MARGIN)


func _base_elevation() -> float:
	return atan2(offset.y, Vector2(offset.x, offset.z).length())

## Place the lens before the loading pass. Jolt may still report the old body
## pose on restore, so use the validated landing through the first live tick.
func prepare_entry(landing: Vector3) -> void:
	action.reset()
	_follow_center = landing
	_follow_velocity = Vector3.ZERO
	_seed_form_center = false
	_arrival_pending = true
	_place_camera(landing, 0.0)
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_target):
		return
	var c: Vector3 = _follow_center if _arrival_pending else _target.body_center()
	_arrival_pending = false
	# A restored soft body may publish its new position one tick after reset.
	# Never pull the collision arm across the old map from a stale spring.
	if _seed_form_center or (_previous_center.is_finite() and c.distance_to(_previous_center) > offset.length()):
		_follow_center = c
		_follow_velocity = Vector3.ZERO
		_seed_form_center = false
	var anchor := _terrain_anchor(c, delta)
	var decay := exp(-smooth * delta)
	if critically_damped:
		var displacement := _follow_center - anchor
		var spring := _follow_velocity + smooth * displacement
		_follow_center = anchor + (displacement + spring * delta) * decay
		_follow_velocity = (_follow_velocity - smooth * spring * delta) * decay
	else:
		_follow_center = _follow_center.lerp(anchor, 1.0 - decay)
	_place_camera(c, delta)
	if _fire_time > 0.0:
		if _vista_input() or not current:
			take_over_vista()
			return
		_fire_time = maxf(0.0, _fire_time - delta)
		var weight := smoothstep(0.0, 0.65, 2.25 - _fire_time) * smoothstep(0.0, 0.8, _fire_time)
		global_transform = global_transform.interpolate_with(_fire_view, weight)


func _place_camera(c: Vector3, delta: float) -> void:
	if vista.arc != 0.0 and (_vista_input() or not current or action.focus > 0.0):
		take_over_vista()
	if c.distance_squared_to(_previous_center) >= 0.25:
		action.reset()
	var charge := 0.0
	if _form_target and _target.has_method(&"pounce_charge_fraction"):
		charge = _target.pounce_charge_fraction()
	var push := action.advance(charge, delta)
	var elevation := _base_elevation() + _orbit_pitch
	vista.advance(delta, elevation, action.focus)
	elevation += vista.lift
	if vista.opening_weight > 0.0:
		fov = vista.update_opening(c, Vector2(_orbit_yaw, _orbit_pitch), delta)
		elevation += deg_to_rad(tuning.opening_lift) * vista.opening_weight
	if _form_target:
		elevation = clampf(elevation, MIN_ELEVATION, MAX_ELEVATION)
	var basis := movement_basis()
	if vista.turn != 0.0:
		basis = basis.rotated(Vector3.UP, vista.turn)
	var requested := elevation
	if delta > 0.0 and _ground_grade > 0.0:
		# Keep the manual look-up range when pitching past the horizon.
		var assist := smoothstep(-PI / 12.0, 0.0, requested)
		elevation = lerpf(requested, maxf(requested, atan(_ground_grade)), assist)
	var shoulder := basis.x * shoulder_offset
	# Shorten the requested orbit before collision, never the wall-limited radius.
	var radius := offset.length() * (1.0 - push * (1.0 - vista.opening_weight)) + vista.extra
	var orbit := (basis.z * cos(elevation) + Vector3.UP * sin(elevation)) * radius
	var focus_height := look_height + tuning.opening_focus * vista.opening_weight
	if interior_weight > 0.0:
		# Frame the tabletop above the player as the camera crosses a doorway.
		orbit = orbit.limit_length(lerpf(orbit.length(), tuning.interior_distance, interior_weight))
		orbit.y += tuning.interior_lift * interior_weight
		focus_height += tuning.interior_focus * interior_weight
	var desired := _follow_center + orbit + shoulder
	desired = _ramp_above_water(desired)
	var pivot := c + Vector3.UP * focus_height
	if interior_weight > 0 and is_instance_valid(interior_door) and not interior_door.visible:
		# An unobstructed centre ray can still leave half the body behind a jamb.
		# Ease toward the aperture only when the orbit passes through it.
		var local := interior_door.to_local(desired)
		var eye := interior_door.to_local(pivot)
		if local.z > 0 and eye.z < 0:
			var crossing := eye.lerp(local, -eye.z / (local.z - eye.z))
			var through := 1.0 - smoothstep(0.85, 1.25, absf(crossing.x))
			local.x *= 1.0 - through * smoothstep(0, 0.65, local.z) * interior_weight
			desired = interior_door.to_global(local)
	var continuous := c.distance_squared_to(_previous_center) < 0.25
	var manual := Vector2.ZERO
	if continuous:
		manual.x = angle_difference(_previous_orbit.x, _orbit_yaw)
		manual.y = _orbit_pitch - _previous_orbit.y
		# Orbit history uses single-precision Vector2 components.
		if manual.is_zero_approx():
			manual = Vector2.ZERO
	_previous_orbit = Vector2(_orbit_yaw, _orbit_pitch)
	var before := global_basis
	var rid: RID = _target.body_rid() if _form_target else _target.get_physics_rid()
	var centered := is_zero_approx(shoulder_offset) and interior_weight == 0.0
	var water: bool = _form_target and _target.get_meta(&"surface_material", &"") == &"water"
	global_position = _obstruction.resolve(self, c, desired, rid, delta, movement_basis(),
			centered, _target if water else null, Input.is_action_pressed("crawl"), manual, _on_camera_ramp)
	if _obstruction.constrained_turn:
		# The eye used the travel budget for this turn. Ease the aim with it.
		manual = Vector2.ZERO
	if vista.arc != 0.0 and global_position.distance_to(desired) > COLLISION_MARGIN:
		take_over_vista()
	_previous_center = c
	var look_center := _follow_center if _form_target else c
	# During the initial drop, spring lag can push the vessel below the frame.
	if vista.opening_weight > 0.0:
		look_center.y -= maxf(0.0, look_center.y - c.y - 0.08) * vista.opening_weight
	# An unchanged shoulder/height offset can exceed the whole frustum at a wall.
	var distance := global_position.distance_to(c)
	var framing := smoothstep(CLOSE_DISTANCE, 3.5, distance)
	var aim := (c + _obstruction.focus_shift).lerp(look_center + Vector3.UP * focus_height + shoulder, framing)
	if Vector2(aim.x - global_position.x, aim.z - global_position.z).length_squared() > 1e-8:
		look_at(aim, Vector3.UP)
		# The default framing leaves the lower 40% below the body.
		# Ease back to centre at grazing angles, in close quarters and on arrival.
		if _form_target:
			var room := framing * (1.0 - vista.opening_weight) * (1.0 - interior_weight)
			room *= 1.0 - smoothstep(0.0, FRAME_RADIUS, Vector2(shoulder_offset, look_height).length())
			room *= smoothstep(PI / 18.0, PI / 6.0, requested)
			rotate_object_local(Vector3.RIGHT, room * atan(tuning.framing_percent * 0.02 * tan(deg_to_rad(fov) * 0.5)))
	if elevation < 0.0 and global_position.y > desired.y:
		# Share blocked pitch between looking up and keeping the player in frame.
		var blocked := -elevation - asin(clampf(-global_basis.z.y, -1.0, 1.0))
		# Reserve the lower edge of the frustum for the body even when
		# the floor forces the eye uphill against a steep look-up input.
		var local := to_local(c)
		var depth := Vector2(local.y, local.z).length()
		var margin := asin(clampf(FRAME_RADIUS / maxf(depth, FRAME_RADIUS), 0.0, 1.0))
		var room := atan(1.0 / get_camera_projection().y.y) + atan2(local.y, -local.z) - margin
		rotate_object_local(Vector3.RIGHT, clampf(blocked * 0.5, 0.0, maxf(room, 0.0)))
	# Finish an interrupted turn after the arm clears a doorway. Ending
	# at the distance boundary would apply all remaining yaw in one frame.
	var close := distance < 3.5 or _clearance < CLOSE_DISTANCE or _obstruction.under_lintel
	_settling_turn = continuous and (close or _settling_turn) \
			and _smooth_view(before, c, delta, manual)


# Filter compression relative to the floor, never the real collision pivot.
# Limit the correction so large jumps and ledge drops keep their normal spring.
func _terrain_anchor(center: Vector3, delta: float) -> Vector3:
	_on_camera_ramp = false
	var elevation := _base_elevation() + _orbit_pitch
	if not _form_target or vista.opening_weight > 0.0 or interior_weight > 0.0 \
			or Input.is_action_pressed("crawl"):
		_body_height = INF
		_ground_grade = 0.0
		return center
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(center, center + Vector3.DOWN,
			PhysicsLayers.CAMERA_BLOCKER, [_target.body_rid()])
	var support := space.intersect_ray(query)
	var continuous := center.distance_squared_to(_previous_center) < 0.25
	if support.is_empty() or support.normal.y < 0.7:
		_body_height = INF
		_ground_grade = move_toward(_ground_grade, 0.0, delta) if continuous else 0.0
		return center
	var floor_y: float = support.position.y
	_on_camera_ramp = PhysicsServer3D.body_get_collision_layer(support.rid) == PhysicsLayers.CAMERA_BLOCKER
	var height := center.y - floor_y
	if not continuous or not is_finite(_body_height):
		_body_height = height
	_body_height = lerpf(_body_height, height, 1.0 - exp(-tuning.height_response * delta))
	center.y += clampf(_body_height - height, -tuning.max_bob, tuning.max_bob)
	var grade := 0.0
	if elevation > -PI / 12.0 and elevation < atan(MAX_GRADE):
		var span := offset.length() * cos(elevation)
		grade = _trailing_grade(space, query, support, movement_basis().z, span)
	var weight := 1.0 - exp(-tuning.grade_response * delta) if continuous else 1.0
	_ground_grade = lerpf(_ground_grade, grade, weight)
	if _ground_grade < 0.001:
		_ground_grade = 0.0
	return center


# Sample from the body to the eye. Stop at a break in the surface rather
# than extrapolating one triangle's normal across the crest or a cliff.
func _trailing_grade(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D,
		support: Dictionary, back: Vector3, span: float) -> float:
	var center := query.from
	var floor_y: float = support.position.y
	var uphill: bool = support.normal.dot(back) < -0.01
	var grade := 0.0
	var previous := floor_y
	var step := span / 3.0
	var rise := MAX_GRADE * step
	for i in range(1, 4):
		var at := center + back * (step * i)
		query.from = Vector3(at.x, previous + rise, at.z)
		query.to = Vector3(at.x, previous - rise, at.z)
		var ground := space.intersect_ray(query)
		if ground.is_empty() or ground.normal.y < 0.7:
			break
		previous = ground.position.y
		# The far sample may already be flat beyond the crest. Keep its
		# height if the near side rises, but ignore a box on a flat floor.
		uphill = uphill or ground.normal.dot(back) < -0.01
		if uphill:
			grade = maxf(grade, (previous - floor_y) / (step * i))
	return grade


# A small slide above the player can still swing the horizon sharply. Limit
# yaw and pitch together without rolling or letting the body leave the frame.
func _smooth_view(before: Basis, center: Vector3, delta: float, manual: Vector2) -> bool:
	var start := before.get_euler()
	var end := global_basis.get_euler()
	# The manual orbit has already happened. Smooth only the residual
	# correction, without carrying blocked pitch through a floor or roof.
	start.y += manual.x
	start.x += clampf(-manual.y, minf(0.0, end.x - start.x), maxf(0.0, end.x - start.x))
	var turn := Vector2(end.x - start.x, angle_difference(start.y, end.y))
	var step := tuning.close_turn_rate * delta
	if turn.length() <= step:
		return false
	var view := Basis.from_euler(start + Vector3(turn.x, turn.y, 0) * (step / turn.length()))
	var local := view.transposed() * (center - global_position)
	var projection := get_camera_projection()
	if (absf(local.x) + FRAME_RADIUS) * projection.x.x <= -local.z \
			and (absf(local.y) + FRAME_RADIUS) * projection.y.y <= -local.z:
		global_basis = view
		return true
	return false


func _ramp_above_water(position: Vector3) -> Vector3:
	if water_ramp_m <= 0.0:
		return position
	var level := 0.0
	var settings := get_node_or_null("/root/WaterSettings")
	if settings != null:
		level = float(settings.water.get("level", 0.0))
	var ceiling := level + water_ramp_m
	if position.y >= ceiling:
		return position
	var t := clampf((ceiling - position.y) / water_ramp_m, 0.0, 1.0)
	position.y = lerpf(position.y, ceiling, t)
	return position
