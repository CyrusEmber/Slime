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

const COLLISION_MARGIN := 0.18
const CLEARANCE_RETURN_SPEED := 12.0
const ORBIT_SENSITIVITY := 0.008
const MAX_ELEVATION := PI * 4.0 / 9.0
const MIN_ELEVATION := -MAX_ELEVATION

var collision_exceptions: Array[RID] = []
var shake := preload("res://scripts/camera_shake.gd").new()
var _clearance := INF
var _target: Node3D
var _form_target := false
var _seed_form_center := false
var _arrival_pending := false
var _follow_center := Vector3.ZERO
var _follow_velocity := Vector3.ZERO
var _orbit_yaw := 0.0
var _orbit_pitch := 0.0
var _profile_transition: Tween

func _init() -> void:
	add_child(shake)

func _ready() -> void:
	if not _form_target:
		_target = get_node_or_null(target_path) as SoftBody3D
	_follow_center = global_position - offset - movement_basis().x * shoulder_offset
	_capture_mouse.call_deferred()

func retarget(body: SoftBody3D, spawn_center: Vector3) -> void:
	shake.clear()
	_clearance = INF
	_target = body
	_form_target = false
	_seed_form_center = false
	_follow_center = spawn_center
	_follow_velocity = Vector3.ZERO


## Align station shortcuts with the forward approach to the trials.
func reset_orbit() -> void:
	shake.clear()
	_clearance = INF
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
	var next_smooth := float(camera_profile["follow_rate"])
	var duration := float(camera_profile["transition_s"])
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
	if OS.get_environment("SLIME_AUTOMATION") == "1":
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
	if event.is_action_pressed("ui_cancel") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_viewport().set_input_as_handled()
		return

	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			if get_viewport().gui_get_hovered_control() is BaseButton:
				return
			_capture_mouse()
			get_viewport().set_input_as_handled()
		return
	if not is_physics_processing() or not event is InputEventMouseMotion:
		return

	_orbit_yaw = wrapf(_orbit_yaw - event.relative.x * ORBIT_SENSITIVITY, -PI, PI)
	var base_elevation := _base_elevation()
	_orbit_pitch = clampf(
		_orbit_pitch + event.relative.y * ORBIT_SENSITIVITY,
		MIN_ELEVATION - base_elevation, MAX_ELEVATION - base_elevation
	)
	get_viewport().set_input_as_handled()

func movement_basis() -> Basis:
	return Basis(Vector3.UP, _orbit_yaw + atan2(offset.x, offset.z))

func _base_elevation() -> float:
	return atan2(offset.y, Vector2(offset.x, offset.z).length())

func _physics_process(delta: float) -> void:
	if not is_instance_valid(_target):
		return
	var c: Vector3 = _follow_center if _arrival_pending else _target.body_center()
	_arrival_pending = false
	if _seed_form_center:
		_follow_center = c
		_follow_velocity = Vector3.ZERO
		_seed_form_center = false
	var decay := exp(-smooth * delta)
	if critically_damped:
		var displacement := _follow_center - c
		var spring := _follow_velocity + smooth * displacement
		_follow_center = c + (displacement + spring * delta) * decay
		_follow_velocity = (_follow_velocity - smooth * spring * delta) * decay
	else:
		_follow_center = _follow_center.lerp(c, 1.0 - decay)
	var elevation := _base_elevation() + _orbit_pitch
	if _form_target:
		elevation = clampf(elevation, MIN_ELEVATION, MAX_ELEVATION)
	var basis := movement_basis()
	var shoulder := basis.x * shoulder_offset
	var orbit := (basis.z * cos(elevation) + Vector3.UP * sin(elevation)) * offset.length()
	var desired := _follow_center + orbit + shoulder
	desired = _ramp_above_water(desired)
	var pivot := c + Vector3.UP * look_height
	global_position = _clear_camera_position(pivot, desired, delta)
	var look_center := _follow_center if _form_target else c
	look_at(look_center + Vector3.UP * look_height + shoulder, Vector3.UP)
	if elevation < 0.0 and global_position.y > desired.y:
		# Share blocked pitch between looking up and keeping the player in frame.
		var blocked := -elevation - asin(clampf(-global_basis.z.y, -1.0, 1.0))
		rotate_object_local(Vector3.RIGHT, maxf(0.0, blocked) * 0.5)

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

func _clear_camera_position(pivot: Vector3, desired: Vector3, delta: float) -> Vector3:
	var mask: int
	var rid: RID
	if _form_target:
		mask = _target.body_collision_mask()
		rid = _target.body_rid()
	else:
		var slime := _target as SoftBody3D
		mask = slime.collision_mask
		rid = slime.get_physics_rid()
	var query := PhysicsRayQueryParameters3D.create(pivot, desired, mask)
	query.exclude = collision_exceptions + [rid]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and desired.y < _follow_center.y and hit.normal.y > 0.7:
		# Slide up the floor instead of pushing the camera inside the player.
		var floor_plane := Plane(hit.normal, hit.position)
		desired = floor_plane.project(desired) + hit.normal * COLLISION_MARGIN
		query.to = desired
		hit = get_world_3d().direct_space_state.intersect_ray(query)
	# Pull in immediately, but ease back out when the ray clears an edge.
	var limit := INF
	if not hit.is_empty():
		limit = maxf(0.0, pivot.distance_to(hit.position) - COLLISION_MARGIN)
	_clearance = minf(limit, _clearance + CLEARANCE_RETURN_SPEED * delta)
	if _clearance >= pivot.distance_to(desired):
		_clearance = INF
		return desired
	return pivot.move_toward(desired, _clearance)
