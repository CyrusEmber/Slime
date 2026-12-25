extends VisibleOnScreenNotifier3D

## Owned by the actor. Never disable the actor's physics or use camera visibility for sight.
const Selector := preload("res://scripts/ai/utility_selector.gd")
const GROUP := &"island_ai_lod"
const NEAR_SQ := 24.0 * 24.0
const FAR_SQ := 64.0 * 64.0

var near := true
var sleeping := false
var pose_due := true
var pose_delta := 0.0
var pose_interval := 0.0
var last_tick := -1
var decisions := 0
var decision_usec := 0
var _elapsed := 0.0
var _phase := 0
var _rendered := false


func _ready() -> void:
	add_to_group(GROUP)
	_phase = get_instance_id() % 60
	aabb = AABB(Vector3(-1.2, -1.0, -1.2), Vector3(2.4, 3.6, 2.4))
	_rendered = DisplayServer.get_name() != "headless"


## Return true when the owner should select again. The owner still advances the
## chosen action at the original fixed step and invalidates it on gameplay events.
func begin(delta: float, player: Vector3, urgent: bool) -> bool:
	var camera := get_viewport().get_camera_3d()
	var distance := global_position.distance_squared_to(player)
	if camera:
		distance = minf(distance, global_position.distance_squared_to(camera.global_position))
	var tick := Engine.get_physics_frames()
	var wake := last_tick != tick - 1
	last_tick = tick
	near = distance <= NEAR_SQ
	if near or urgent:
		sleeping = false
		pose_interval = 0.0
		pose_delta = delta
		_elapsed = 0.0
		pose_due = true
		return true
	var far := distance > FAR_SQ
	pose_interval = 0.1 if far else 1.0 / 30.0
	if _rendered and camera and not is_on_screen():
		# Owners still advance the current action and interrupt on events.
		sleeping = true
		pose_due = false
		return wake or (tick + _phase) % Engine.physics_ticks_per_second == 0
	wake = wake or sleeping
	sleeping = false
	_elapsed = delta if wake else _elapsed + delta
	pose_due = wake or _elapsed + 0.000001 >= pose_interval
	if pose_due:
		pose_delta = _elapsed
		_elapsed = 0.0
	return wake or (tick + _phase) % (12 if far else 4) == 0


## Preserve BTPlayer's manual tick, leaf lifecycle and updated signal on reuse.
func tick_tree(brain: BTPlayer, selector: Selector, delta: float, select: bool) -> void:
	if select:
		decide(brain, delta)
	else:
		selector.reuse_once = true
		brain.update(delta)


## Includes the selected action on decision ticks, excludes reused actions and skinning.
func decide(controller: Object, delta: float) -> void:
	var start := Time.get_ticks_usec()
	if controller is BTPlayer:
		controller.update(delta)
	else:
		controller.step(delta)
	decision_usec += Time.get_ticks_usec() - start
	decisions += 1
