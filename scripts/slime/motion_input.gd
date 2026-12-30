extends RefCounted

## One sample per driver. Attach a separate instance for goals and submit
## before the body's physics callback. A missed submission leaves it neutral.
enum Source { DEVICE, GOAL }

var direction := Vector3.ZERO
var strength := 0.0
var jump_pressed := false
var jump_held := false
var jump_released := false
var crawl := false
var roll := false
var _source: Source
var _goal_frame := -1
var _wait_jump := false
var _wait_crawl := false
var _wait_roll := false


func _init(source := Source.DEVICE) -> void:
	_source = source


func uses_device() -> bool:
	return _source == Source.DEVICE


func discard_for_transfer() -> void:
	direction = Vector3.ZERO
	strength = 0.0
	jump_pressed = false
	jump_held = false
	jump_released = false
	crawl = false
	roll = false
	if uses_device():
		_wait_jump = Input.is_action_pressed("jump") or Input.is_action_just_pressed("jump")
		_wait_crawl = Input.is_action_pressed("crawl")
		_wait_roll = Input.is_action_pressed("roll")


func follow(center: Vector3, goal: Vector3, effort := 1.0) -> void:
	if uses_device():
		return
	_goal_frame = Engine.get_physics_frames()
	var offset := (goal - center).slide(Vector3.UP)
	if not offset.is_finite() or offset.is_zero_approx() or not is_finite(effort) or effort <= 0.0:
		direction = Vector3.ZERO
		strength = 0.0
		return
	strength = minf(effort, 1.0)
	direction = offset.normalized()


func sample(body: Node3D, analog := false) -> void:
	if not uses_device():
		if _goal_frame != Engine.get_physics_frames():
			direction = Vector3.ZERO
			strength = 0.0
		return

	jump_pressed = Input.is_action_just_pressed("jump")
	if not analog or _wait_jump:
		jump_held = Input.is_action_pressed("jump")
		jump_released = Input.is_action_just_released("jump")
	if not analog or _wait_crawl or _wait_roll:
		crawl = Input.is_action_pressed("crawl")
		roll = Input.is_action_pressed("roll")
	if _wait_jump:
		_wait_jump = jump_held
		jump_pressed = false
		jump_held = false
		jump_released = false
	if _wait_crawl:
		_wait_crawl = crawl
		crawl = false
	if _wait_roll:
		_wait_roll = roll
		roll = false
	direction = Vector3.ZERO
	strength = 0.0
	if body.get_tree().get_first_node_in_group("crest_helm"):
		return
	var axes: Vector2
	if analog:
		axes = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if axes.is_zero_approx():
			return
		strength = axes.length()
	else:
		axes = Vector2(Input.get_axis("move_left", "move_right"), Input.get_axis("move_forward", "move_back"))
		if axes.length_squared() < 0.01:
			return
		strength = 1.0
	direction = Vector3(axes.x, 0.0, axes.y)
	var camera := body.get_viewport().get_camera_3d()
	if camera != null and camera.has_method("movement_basis"):
		direction = camera.movement_basis() * direction
	if not analog:
		direction = direction.normalized()
