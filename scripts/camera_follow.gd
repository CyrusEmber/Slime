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
const ORBIT_SENSITIVITY := 0.008
const MIN_ELEVATION := PI / 18.0
const MAX_ELEVATION := PI * 4.0 / 9.0

var _target: SoftBody3D
var _follow_center := Vector3.ZERO
var _follow_velocity := Vector3.ZERO
var _orbit_yaw := 0.0
var _orbit_pitch := 0.0

func _ready() -> void:
	_target = get_node_or_null(target_path) as SoftBody3D
	_follow_center = global_position - offset - movement_basis().x * shoulder_offset
	_capture_mouse.call_deferred()

func retarget(body: SoftBody3D, spawn_center: Vector3) -> void:
	_target = body
	_follow_center = spawn_center
	_follow_velocity = Vector3.ZERO


func _capture_mouse() -> void:
	if current and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _exit_tree() -> void:
	if current and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _input(event: InputEvent) -> void:
	if not current:
		return
	if event.is_action_pressed("ui_cancel") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_viewport().set_input_as_handled()
		return

	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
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
	if _target == null:
		return
	var c: Vector3 = _target.body_center()
	var decay := exp(-smooth * delta)
	if critically_damped:
		var displacement := _follow_center - c
		var spring := _follow_velocity + smooth * displacement
		_follow_center = c + (displacement + spring * delta) * decay
		_follow_velocity = (_follow_velocity - smooth * spring * delta) * decay
	else:
		_follow_center = _follow_center.lerp(c, 1.0 - decay)
	var elevation := _base_elevation() + _orbit_pitch
	var basis := movement_basis()
	var shoulder := basis.x * shoulder_offset
	var orbit := (basis.z * cos(elevation) + Vector3.UP * sin(elevation)) * offset.length()
	var desired := _follow_center + orbit + shoulder
	desired = _ramp_above_water(desired)
	var pivot := c + Vector3.UP * look_height
	global_position = _clear_camera_position(pivot, desired)
	look_at(pivot + shoulder, Vector3.UP)

func _ramp_above_water(position: Vector3) -> Vector3:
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

func _clear_camera_position(pivot: Vector3, desired: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(pivot, desired, _target.collision_mask)
	query.exclude = [_target.get_physics_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return desired
	var contact: Vector3 = hit["position"]
	return contact.move_toward(pivot, COLLISION_MARGIN)
