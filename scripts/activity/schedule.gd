extends RefCounted

## Shared cadence for work owned by the original simulation phases.
enum Level { FULL, MEDIUM, FAR, BACKGROUND, DORMANT }
const NEAR_SQ := 24.0 * 24.0
const FAR_M := 64.0
const FAR_SQ := FAR_M * FAR_M
const ROUTINE := [60, 15, 5, 1, 0]
const POSE := [60, 30, 10, 0, 0]
const GROWTH := [10, 5, 1, 0, 0]
const VIEW := &"_activity_view"


## Compile once per task graph. Owners keep their existing clock and dispatch.
## The first ready task in registration order wins. Fail closed on invalid graphs.
static func task_order(tasks: Array[int], after: Dictionary) -> Array[int]:
	var pending := {}
	for task in tasks:
		if pending.has(task):
			return []
		pending[task] = after.get(task, [])
	for task in after:
		if not pending.has(task) or not after[task] is Array:
			return []
		for predecessor in after[task]:
			if not pending.has(predecessor):
				return []
	var order: Array[int] = []
	while not pending.is_empty():
		var ready := false
		for task in tasks:
			if not pending.has(task):
				continue
			ready = true
			for predecessor in pending[task]:
				if pending.has(predecessor):
					ready = false
					break
			if ready:
				order.append(task)
				pending.erase(task)
				break
		if not ready:
			return []
	return order


class View:
	var tick: int
	var world_id: int
	var camera_id: int
	var eye: Vector3
	var basis: Basis
	var projection: Projection
	var draw: int
	var visibility_known := false
	var _cut_draw: int


## Published views are immutable. A same-tick teleport or camera cut replaces
## the sample rather than modifying the one still held by another owner.
static func capture(viewport: Viewport) -> View:
	var tick := Engine.get_physics_frames()
	var world_id := viewport.find_world_3d().get_instance_id()
	var camera := viewport.get_camera_3d()
	var camera_id := camera.get_instance_id() if camera else 0
	var eye := camera.global_position if camera else Vector3.INF
	var basis := camera.global_basis if camera else Basis.IDENTITY
	var projection := camera.get_camera_projection() if camera else Projection()
	var draw := Engine.get_frames_drawn()
	var previous: View = viewport.get_meta(VIEW) if viewport.has_meta(VIEW) else null
	var same := previous != null and previous.world_id == world_id \
			and previous.camera_id == camera_id and previous.projection == projection
	if same and previous.tick == tick and previous.eye == eye and previous.basis == basis \
			and previous.draw == draw:
		return previous
	var view := View.new()
	# Match the displacement and rotation limits of temporal history. A
	# second physics step before the next draw still sees the old notifiers.
	var cut := not same or not camera or previous.eye.distance_squared_to(eye) > 16.0 \
			or previous.basis.z.dot(basis.z) < 0.707107 or previous.basis.y.dot(basis.y) < 0.707107
	view.draw = draw
	view._cut_draw = draw if cut else previous._cut_draw
	view.visibility_known = draw > view._cut_draw and RenderingServer.get_rendering_device() != null
	view.tick = tick
	view.world_id = world_id
	view.camera_id = camera_id
	view.eye = eye
	view.basis = basis
	view.projection = projection
	viewport.set_meta(VIEW, view)
	return view


static func distance_level(point: Vector3, player: Vector3, eye: Vector3) -> int:
	var distance := minf(point.distance_squared_to(player), point.distance_squared_to(eye))
	if distance <= NEAR_SQ:
		return Level.FULL
	return Level.MEDIUM if distance <= FAR_SQ else Level.FAR


static func resolve(base: int, hidden: bool, urgent: bool, active := true) -> int:
	if urgent:
		return Level.FULL
	if not active:
		return Level.DORMANT
	if hidden and base != Level.FULL:
		return Level.BACKGROUND
	return base


static func phase(identity: int) -> int:
	return posmod(identity, 60)


## Stable even when actors are inserted in a different order. Non-divisible
## rates advance on crossing a whole period, without accumulating float error.
static func due(tick: int, phase_offset: int, hz: int, ticks_per_second: int,
		last_delivery := -1, wake := false) -> bool:
	if tick == last_delivery:
		return false
	if wake:
		return true
	if hz <= 0:
		return false
	if hz >= ticks_per_second:
		return true
	return ((tick + phase_offset) * hz) % ticks_per_second < hz
