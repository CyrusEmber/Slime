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
const CLOSE_DISTANCE := 1.55
const BODY_CLEARANCE := 1.15
const RETRACT_SPEED := 16.8
const CLOSE_TURN_RATE := 3.5 # radians per second
const FRAME_RADIUS := 0.46
const MAX_CRAWL_PITCH := PI * 0.38
const SIDE_VIEW_DOT := 0.6
const CLEARANCE_RETURN_SPEED := 12.0
const ORBIT_SENSITIVITY := 0.008
const MAX_ELEVATION := PI * 4.0 / 9.0
const MIN_ELEVATION := -MAX_ELEVATION
const OPENING_FOV := 43.5

var interior_weight := 0.0
var interior_door: Node3D
var shake := preload("res://scripts/camera_shake.gd").new()
var _clearance := INF
var _previous_yaw := INF
var _previous_turn := 0.0
var _probe := PhysicsShapeQueryParameters3D.new()
var _buffer := PhysicsShapeQueryParameters3D.new()
var _previous_center := Vector3.INF
var _target: Node3D
var _form_target := false
var _seed_form_center := false
var _arrival_pending := false
var _follow_center := Vector3.ZERO
var _squeeze_focus := Vector3.ZERO
var _follow_velocity := Vector3.ZERO
var sensitivity := 1.0
var _orbit_yaw := 0.0
var _orbit_pitch := 0.0
var _profile_transition: Tween
var _opening_origin := Vector3.INF
var _opening_angles := Vector2.ZERO
var _opening_fov := 0.0
var _opening_weight := 0.0


func frame_opening(point: Vector3) -> void:
	_opening_origin = point
	_opening_angles = Vector2(_orbit_yaw, _orbit_pitch)
	_opening_fov = fov
	_opening_weight = 1.0
	fov = OPENING_FOV


func _end_opening() -> void:
	if _opening_weight > 0.0:
		fov = _opening_fov
		_opening_weight = 0.0


func _update_opening(center: Vector3, delta: float) -> void:
	var travel := Vector2(center.x - _opening_origin.x, center.z - _opening_origin.z).length()
	var turn := Vector2(angle_difference(_opening_angles.x, _orbit_yaw), _orbit_pitch - _opening_angles.y)
	var release := maxf(smoothstep(0.08, 4.0, travel), smoothstep(0.01, 0.55, turn.length()))
	# A glance back at the vessel must not replay the opening zoom.
	_opening_weight = move_toward(_opening_weight, minf(_opening_weight, 1.0 - release), delta * 2.0)
	fov = lerpf(_opening_fov, OPENING_FOV, _opening_weight)


func _init() -> void:
	var sphere := SphereShape3D.new()
	sphere.radius = COLLISION_MARGIN
	_probe.shape = sphere
	var wide := SphereShape3D.new()
	wide.radius = COLLISION_MARGIN * 2.0
	_buffer.shape = wide
	add_child(shake)

func _ready() -> void:
	if not _form_target:
		_target = get_node_or_null(target_path) as SoftBody3D
	_follow_center = global_position - offset - movement_basis().x * shoulder_offset
	_capture_mouse.call_deferred()

func retarget(body: SoftBody3D, spawn_center: Vector3) -> void:
	_end_opening()
	shake.clear()
	_previous_yaw = INF
	_clearance = INF
	_previous_center = Vector3.INF
	_target = body
	_form_target = false
	_seed_form_center = false
	_follow_center = spawn_center
	_follow_velocity = Vector3.ZERO


## Align station shortcuts with the forward approach to the trials.
func reset_orbit() -> void:
	_end_opening()
	shake.clear()
	_previous_yaw = INF
	_clearance = INF
	_previous_center = Vector3.INF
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

	_orbit_yaw = wrapf(_orbit_yaw - event.relative.x * ORBIT_SENSITIVITY * sensitivity, -PI, PI)
	var base_elevation := _base_elevation()
	_orbit_pitch = clampf(
		_orbit_pitch + event.relative.y * ORBIT_SENSITIVITY * sensitivity,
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
	if _opening_weight > 0.0:
		_update_opening(c, delta)
		elevation += deg_to_rad(11.5) * _opening_weight
	if _form_target:
		elevation = clampf(elevation, MIN_ELEVATION, MAX_ELEVATION)
	var basis := movement_basis()
	var shoulder := basis.x * shoulder_offset
	var orbit := (basis.z * cos(elevation) + Vector3.UP * sin(elevation)) * offset.length()
	var focus_height := look_height + 0.94 * _opening_weight
	if interior_weight > 0.0:
		# Frame the tabletop above the player as the camera crosses a doorway.
		orbit = orbit.limit_length(lerpf(orbit.length(), 2.05, interior_weight))
		orbit.y += 0.52 * interior_weight
		focus_height += 0.38 * interior_weight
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
	var before := global_basis
	_squeeze_focus = Vector3.ZERO
	global_position = _clear_camera_position(c, desired, delta)
	_previous_center = c
	var look_center := _follow_center if _form_target else c
	# During the initial drop, spring lag can push the vessel below the frame.
	if _opening_weight > 0.0:
		look_center.y -= maxf(0.0, look_center.y - c.y - 0.08) * _opening_weight
	# An unchanged shoulder/height offset can exceed the whole frustum at a wall.
	var distance := global_position.distance_to(c)
	var framing := smoothstep(CLOSE_DISTANCE, 3.5, distance)
	var aim := (c + _squeeze_focus).lerp(look_center + Vector3.UP * focus_height + shoulder, framing)
	if Vector2(aim.x - global_position.x, aim.z - global_position.z).length_squared() > 1e-8:
		look_at(aim, Vector3.UP)
	if elevation < 0.0 and global_position.y > desired.y:
		# Share blocked pitch between looking up and keeping the player in frame.
		var blocked := -elevation - asin(clampf(-global_basis.z.y, -1.0, 1.0))
		rotate_object_local(Vector3.RIGHT, maxf(0.0, blocked) * 0.5)
	# The arm can still be long when it first retracts under a loft.
	if continuous and (distance < 3.5 or _clearance < CLOSE_DISTANCE):
		_smooth_view(before, c, delta)


# A small slide above the player can still swing the horizon sharply. Limit
# yaw and pitch together without rolling or letting the body leave the frame.
func _smooth_view(before: Basis, center: Vector3, delta: float) -> void:
	var start := before.get_euler()
	var end := global_basis.get_euler()
	var turn := Vector2(end.x - start.x, angle_difference(start.y, end.y))
	var step := CLOSE_TURN_RATE * delta
	if turn.length() <= step:
		return
	var view := Basis.from_euler(start + Vector3(turn.x, turn.y, 0) * (step / turn.length()))
	var local := view.transposed() * (center - global_position)
	var projection := get_camera_projection()
	if (absf(local.x) + FRAME_RADIUS) * projection.x.x <= -local.z \
			and (absf(local.y) + FRAME_RADIUS) * projection.y.y <= -local.z:
		global_basis = view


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
	var query := PhysicsRayQueryParameters3D.create(pivot, desired, PhysicsLayers.CAMERA_BLOCKER)
	var rid: RID = _target.body_rid() if _form_target else _target.get_physics_rid()
	query.exclude = [rid]
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(query)
	if not hit.is_empty() and desired.y < _follow_center.y and hit.normal.y > 0.7:
		var floor_plane := Plane(hit.normal, hit.position)
		desired = floor_plane.project(desired) + hit.normal * COLLISION_MARGIN
		query.to = desired
		hit = space.intersect_ray(query)

	# Cast along the actual line of sight, including a margin at grazing corners.
	# A ray still covers initial overlaps ignored by shape motion in tight gaps.
	_probe.transform = Transform3D(Basis.IDENTITY, pivot)
	_probe.exclude = query.exclude
	_probe.collision_mask = PhysicsLayers.CAMERA_BLOCKER
	var arm := desired - pivot
	var limit := _reachable(space, arm, hit)
	var continuous := pivot.distance_squared_to(_previous_center) < 0.25
	# Anticipate beams and doorposts without catching a low lip under the view.
	_buffer.transform = Transform3D(Basis.IDENTITY, pivot + Vector3.UP * COLLISION_MARGIN * 2.0)
	_buffer.exclude = query.exclude
	_buffer.collision_mask = PhysicsLayers.CAMERA_BLOCKER
	limit = minf(limit, _early_limit(space, arm))
	var turn := angle_difference(_previous_yaw, _orbit_yaw) if is_finite(_previous_yaw) else 0.0
	# Mouse events can arrive every other physics tick. Average only the
	# forecast so a gap does not extend the arm back toward the same post.
	var forecast_turn := (turn + _previous_turn) * 0.5 if is_finite(_previous_yaw) else 0.0
	_previous_turn = turn
	_previous_yaw = _orbit_yaw
	# Only a centred orbit keeps its heading when the arm changes length.
	# Shoulder framing must still ease the lateral offset with the radius.
	var steering := continuous and not is_zero_approx(forecast_turn) \
			and is_zero_approx(shoulder_offset) and interior_weight == 0.0 \
			and not Input.is_action_pressed("crawl")
	if steering:
		# A roof can constrain the whole orbit even without an active door.
		query.to = pivot + Vector3.UP * arm.length()
		steering = space.intersect_ray(query).is_empty()
	if steering:
		var forecast := _turn_clearance(space, arm, forecast_turn, delta)
		var nearest := global_position.distance_to(pivot) - RETRACT_SPEED * delta
		limit = minf(limit, maxf(nearest, forecast))
	var returning := is_finite(_clearance)
	_clearance = minf(limit, _clearance + CLEARANCE_RETURN_SPEED * delta)
	var clear := _clearance >= arm.length()
	var water: bool = _form_target and arm.y > 0.0 \
			and _target.get_meta(&"surface_material", &"") == &"water"
	var crawling := water and (Input.is_action_pressed("crawl") or returning)
	var low := false
	var slot := Vector3.ZERO
	if crawling:
		var axis := _crawl_axis(pivot)
		low = _low_opening(space, query, axis.cross(Vector3.UP))
		if low:
			# Lower the arm before swinging it through the aperture.
			slot = global_basis.x if global_basis.z.y > 0.06 else axis
		else:
			slot = _slot_normal(space, query, axis)
	if clear and not returning and slot == Vector3.ZERO:
		_clearance = INF
		return desired
	# A clear ray may precede the eye by several frames. Keep sweeping
	# until the actual eye catches up, including after a slide along a jamb.
	var reach := arm if clear else arm.normalized() * _clearance
	if _clearance < CLOSE_DISTANCE and arm.y > 0.0:
		reach = _landing_view(space, query, arm, reach)
	if crawling:
		reach = _squeeze_view(space, query, limit, reach, low, delta, slot)
	# A manual orbit already has a safe radius. Keep its angular input
	# independent from the linear travel budget used for automatic corrections.
	if steering and not crawling and _clearance >= CLOSE_DISTANCE \
			and global_position.distance_to(pivot) >= CLOSE_DISTANCE:
		if clear:
			_clearance = INF
		return pivot + reach
	var recovering := returning and water
	if continuous and (minf(reach.length(), global_position.distance_to(pivot)) < 2.4 or recovering):
		reach = _turn_arm(space, query, reach, delta)
	return _resolve_travel(space, query, reach, arm, clear, continuous, delta)


func _early_limit(space: PhysicsDirectSpaceState3D, arm: Vector3) -> float:
	_buffer.motion = arm
	var early := space.cast_motion(_buffer)[0] * arm.length()
	return maxf(1.05, early + COLLISION_MARGIN)


# Budget radial travel before the orbit reaches a post. Sample the wider
# sweep along the requested arc. The current sightline still sets the hard limit.
func _turn_clearance(space: PhysicsDirectSpaceState3D, arm: Vector3, turn: float,
		delta: float) -> float:
	var limit := arm.length()
	var step := RETRACT_SPEED * delta
	for ticks in [3, 6, 9, 12]:
		var travel: float = (ticks - 3) * step
		if travel + BODY_CLEARANCE >= limit or absf(turn) * ticks > PI * 0.5:
			break
		var future := arm.rotated(Vector3.UP, turn * ticks)
		limit = minf(limit, _early_limit(space, future) + travel)
	return limit


func _resolve_travel(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D,
		reach: Vector3, arm: Vector3, clear: bool, continuous: bool, delta: float) -> Vector3:
	var pivot := query.from
	var result := pivot + reach
	# When the orbit brushes an edge, retract along the last clear sightline.
	# Discard this easing immediately on a warp or if the body moves behind cover.
	var step := RETRACT_SPEED * delta
	if continuous and global_position.distance_to(result) > step:
		var previous := global_position - pivot
		var arc := previous.angle_to(reach) * maxf(previous.length(), reach.length())
		var travel := Vector2(arc, previous.length() - reach.length()).length()
		var next := previous.slerp(reach, minf(1.0, step / travel))
		# A jamb can cut off the old sightline before the new orbit is clear.
		# Spend the step retracting while there is still room to turn.
		_buffer.transform = _probe.transform
		_buffer.motion = previous
		if previous.length() > CLOSE_DISTANCE and space.cast_motion(_buffer)[0] < 1.0:
			next = previous.limit_length(maxf(BODY_CLEARANCE, previous.length() - step))
		query.to = pivot + next
		if _reachable(space, next, space.intersect_ray(query)) >= next.length():
			return query.to
		return pivot + _slide_view(space, query, previous, reach, step)
	if clear and reach.is_equal_approx(arm):
		_clearance = INF
	return result


# Use actual travel to find the opening even when the player is looking
# sideways. Only the camera arm changes direction, never the movement basis.
func _crawl_axis(pivot: Vector3) -> Vector3:
	var motion := pivot - _previous_center
	motion.y = 0.0
	# Ignore small deformations at rest and discontinuities on arrival.
	if motion.length_squared() <= 0.00001 or motion.length_squared() >= 0.25:
		return global_basis.x
	var axis := motion.normalized().cross(Vector3.UP)
	return -axis if axis.dot(global_basis.x) < -SIDE_VIEW_DOT else axis


# The leading edge can pass under a wall before the centre-to-eye ray sees it.
func _low_opening(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D,
		back: Vector3) -> bool:
	var pivot := query.from
	var above := pivot + Vector3.UP * BODY_CLEARANCE * 0.5
	query.to = above
	if not space.intersect_ray(query).is_empty():
		return true
	# Test both the leading edge of the body and the path back to the eye.
	# A lintel can remain between them well after the centre has crossed it.
	var span := back * (CLOSE_DISTANCE + COLLISION_MARGIN)
	for offset: Vector3 in [-span, span]:
		query.to = pivot + offset
		if not space.intersect_ray(query).is_empty():
			continue
		query.from = above
		query.to = above + offset
		var low := not space.intersect_ray(query).is_empty()
		query.from = pivot
		if low:
			return true
	return false


# A side slit has two opposing faces within the body diameter. Look for
# them at the centre and at either end of the arm. Keep the current side
# unless a grazing view would send the eye through a jamb.
func _slot_normal(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D,
		across: Vector3) -> Vector3:
	var pivot := query.from
	var along := across.cross(Vector3.UP) * (CLOSE_DISTANCE - COLLISION_MARGIN)
	for offset: Vector3 in [Vector3.ZERO, along, -along]:
		query.from = pivot + offset
		query.to = query.from + across * FRAME_RADIUS
		var right := space.intersect_ray(query)
		if right.is_empty():
			continue
		query.to = query.from - across * FRAME_RADIUS
		var left := space.intersect_ray(query)
		if left.is_empty() or left.normal.dot(right.normal) > -0.99 or absf(left.normal.y) > 0.01:
			continue
		var axis: Vector3 = left.normal
		query.from = pivot
		if absf(axis.dot(global_basis.x)) < SIDE_VIEW_DOT and offset != Vector3.ZERO:
			return axis if axis.cross(Vector3.UP).dot(offset) < 0 else -axis
		return axis if axis.dot(global_basis.x) >= 0.0 else -axis
	query.from = pivot
	return Vector3.ZERO


# Water stretches vertically in a slit and spreads sideways on leaving it.
# A fixed sphere around its centre misses both extremes.
func _squeeze_view(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D,
		limit: float, reach: Vector3, low: bool, delta: float, slot: Vector3) -> Vector3:
	var skin: PackedVector3Array = _target.body_surface_points()
	if skin.is_empty():
		return reach
	var orbit := movement_basis()
	if slot != Vector3.ZERO:
		orbit = Basis(slot, Vector3.UP, slot.cross(Vector3.UP))
	var height := 0.0
	var foot := 0.0
	var width := 0.0
	for point in skin:
		var v := point - query.from
		height = maxf(height, absf(v.y))
		foot = minf(foot, v.y)
		width = maxf(width, absf(v.dot(orbit.x)))
	# Keep tracking the flattened body for the first ticks after release.
	if not Input.is_action_pressed("crawl") and height >= FRAME_RADIUS * 0.8 \
			and (not low or limit >= CLOSE_DISTANCE):
		return reach
	if slot == Vector3.ZERO and limit >= CLOSE_DISTANCE and height <= BODY_CLEARANCE * 0.5:
		return reach
	var previous: PackedVector3Array = _target.body_surface_points(true)
	var projection := get_camera_projection()
	var spread := clampf((width - height) / FRAME_RADIUS, 0.0, 1.0)
	var target_pitch := spread * MAX_CRAWL_PITCH
	var current_pitch := asin(clampf(global_basis.z.y, -1.0, 1.0))
	var pitch := 0.0 if low else move_toward(current_pitch, target_pitch, CLOSE_TURN_RATE * delta)
	var turning := slot != Vector3.ZERO and global_basis.x.dot(slot) < cos(CLOSE_TURN_RATE * delta)
	var minimum := CLOSE_DISTANCE + COLLISION_MARGIN if low or turning else BODY_CLEARANCE
	# At a low opening the widest diagonal sweeps past the lens mid-turn.
	if low and turning:
		minimum += COLLISION_MARGIN
	var attempts := 2 if pitch > 0.0 else 1
	for attempt in attempts:
		var back := orbit.z.rotated(orbit.x, -pitch) if attempt == 0 else orbit.z
		var up := back.cross(orbit.x)
		# The upper and lower frustum planes each require a minimum
		# distance along the arm. Shift the focus to balance the two.
		var top := 0.0
		var bottom := 0.0
		var fit := 0.0
		for i in skin.size():
			var v := skin[i] - query.from
			# Include one physics tick of deformation in the fit.
			if previous.size() == skin.size():
				v += (skin[i] - previous[i]).limit_length(COLLISION_MARGIN)
			var z := v.dot(back)
			var y := v.dot(up) * projection.y.y
			top = maxf(top, z + y)
			bottom = maxf(bottom, z - y)
			fit = maxf(fit, z + maxf(near, absf(v.dot(orbit.x)) * projection.x.x))
		fit = maxf(fit, (top + bottom) * 0.5)
		var correction := up * (top - bottom) * 0.5 / projection.y.y
		if low:
			# The centre bobs as the body flattens. Keep the probe above
			# the floor instead of following the centroid into the ground.
			correction.y = foot + 2.0 * COLLISION_MARGIN
		var distance := maxf(minimum, fit + COLLISION_MARGIN * 0.75)
		var candidate := back * distance + correction
		var probe := candidate + candidate.normalized() * COLLISION_MARGIN
		query.to = query.from + probe
		var available := _reachable(space, probe, space.intersect_ray(query))
		if available >= BODY_CLEARANCE and (low or available >= candidate.length() - COLLISION_MARGIN * 0.5):
			_squeeze_focus = correction * maxf(0.0, global_basis.x.dot(orbit.x))
			return candidate.limit_length(available)
	return reach


# Ease the direction around the moving body, leaving radial retraction free.
# Keep the original collision solution if the intermediate arm hits a post.
func _turn_arm(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D,
		reach: Vector3, delta: float) -> Vector3:
	var old := global_position - _previous_center
	var yaw := atan2(old.x, old.z)
	var pitch := asin(clampf(old.normalized().y, -1.0, 1.0))
	var turn := Vector2(angle_difference(yaw, atan2(reach.x, reach.z)),
			asin(clampf(reach.normalized().y, -1.0, 1.0)) - pitch)
	var step := CLOSE_TURN_RATE * delta
	if turn.length() <= step:
		return reach
	turn = turn.limit_length(step)
	var direction := Basis(Vector3.UP, yaw + turn.x) * Vector3.BACK.rotated(Vector3.RIGHT, -pitch - turn.y)
	# The early obstacle probe can shorten the target below body clearance.
	# Test the turning direction past that radius before rejecting it. A
	# shorter target alone says nothing about the space along this arc.
	var radius := maxf(BODY_CLEARANCE, reach.length())
	var probe_length := maxf(BODY_CLEARANCE + COLLISION_MARGIN, radius)
	var bounded := direction * probe_length
	query.to = query.from + bounded
	var available := _reachable(space, bounded, space.intersect_ray(query))
	if available >= BODY_CLEARANCE:
		return bounded.limit_length(minf(radius, available))
	# A low lintel can block a simultaneous pitch and yaw correction while
	# leaving space to move sideways. Stay inside the same angular budget.
	var best := reach
	var score := INF
	for i in 8:
		var offset_angle := turn.rotated((i + 1) * PI / 4)
		var back := Basis(Vector3.UP, yaw + offset_angle.x) * Vector3.BACK.rotated(
				Vector3.RIGHT, -pitch - offset_angle.y)
		var candidate := back * probe_length
		query.to = query.from + candidate
		var distance := _reachable(space, candidate, space.intersect_ray(query))
		if distance < BODY_CLEARANCE:
			continue
		candidate = candidate.limit_length(minf(radius, distance))
		var cost := candidate.distance_squared_to(reach)
		if cost < score:
			best = candidate
			score = cost
	return best


# When the arc clips a post, try a single step along the edge. Prefer progress
# toward the new view with room to turn. If trapped, visibility takes priority.
func _slide_view(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D,
		previous: Vector3, reach: Vector3, step: float) -> Vector3:
	var best := reach
	var score := INF
	# A full step can overshoot a narrow gap and reverse on the next tick.
	var right := global_basis.x * 0.25
	var up := global_basis.y * 0.25
	for direction: Vector3 in [-previous.normalized(), Vector3.ZERO,
			right, -right, up, -up, global_basis.x, -global_basis.x,
			global_basis.y, -global_basis.y, Vector3.UP, Vector3.DOWN]:
		var candidate := previous + direction * step
		query.to = query.from + candidate
		var available := _reachable(space, candidate, space.intersect_ray(query))
		candidate = candidate.limit_length(available)
		var travel := candidate.distance_to(previous)
		if travel > step + 0.001 or candidate.length() < BODY_CLEARANCE:
			continue
		var cost := candidate.distance_to(reach) + candidate.length() * 0.5
		cost += maxf(0.0, travel - step * 0.25) * 1.5
		if cost < score:
			score = cost
			best = candidate
	return best


# Prefer a higher pitch without changing heading. Under a lintel, try the
# horizontal gap and finally a view along the wall, without rotating controls.
func _landing_view(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D,
		arm: Vector3, reach: Vector3) -> Vector3:
	var raised := reach
	raised.y = sqrt(maxf(0.0, CLOSE_DISTANCE ** 2 - reach.x ** 2 - reach.z ** 2))
	var heading := Vector3(arm.x, 0, arm.z).normalized()
	var high := heading * 0.21 + Vector3.UP * 1.34
	var level := heading * CLOSE_DISTANCE
	var side := heading.cross(Vector3.UP)
	if side.dot(global_position - query.from) < 0.0:
		side = -side
	var low := heading * 0.35 + Vector3.UP * 0.36
	for candidate: Vector3 in [raised, high, level, low + side * 1.28, low - side * 1.28]:
		query.to = query.from + candidate
		var available := _reachable(space, candidate, space.intersect_ray(query))
		if available > reach.length():
			reach = candidate.normalized() * available
		if reach.length() >= BODY_CLEARANCE:
			break
	return reach


func _reachable(space: PhysicsDirectSpaceState3D, arm: Vector3, hit: Dictionary) -> float:
	_probe.motion = arm
	var limit := space.cast_motion(_probe)[0] * arm.length()
	if not hit.is_empty():
		limit = minf(limit, maxf(0.0, _probe.transform.origin.distance_to(hit.position) - COLLISION_MARGIN))
	return limit
