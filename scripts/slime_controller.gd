extends SoftBody3D

const AnchorCrawl = preload("res://scripts/slime_anchor_crawl.gd")
const MIN_IMPACT_SPEED := 0.8
const LANDING_IMPACT_DAMPING := 0.65
const CRAWL_BLEND_SPEED := 2.0
const CRAWL_GROUND_ACCEL := 10.0
const ANCHOR_GRAB_SPEED := 0.85
const ANCHOR_BRAKE_ACCEL := 9.0
const ANCHOR_CRAWL_PRESSURE_LIMIT := 5.5
const PRESSURE_CHANGE_RATE := 48.0

@export var target_speed: float = 2.2
@export var accel: float = 30.0
@export var crawl_enabled := false
@export var anchor_crawl_enabled := false
## Fraction of the impact speed the slime is allowed to rebound with.
## 1.0 falls back to the solver's own rebound; lower values kill the
## repeated bouncing after a long drop.
@export_range(0.0, 1.0, 0.01) var landing_restitution: float = 0.15

@export_range(0.0, 2.0, 0.05) var landing_absorb_time := 0.3

@export_group("Charged Jump")
@export_range(0.05, 3.0, 0.01, "suffix:s") var jump_charge_time := 0.65
@export_range(0.0, 12.0, 0.1, "suffix:m/s") var min_jump_speed := 2.0
@export_range(0.1, 12.0, 0.1, "suffix:m/s") var max_jump_speed := 4.2
@export_range(0.0, 300.0, 0.5, "suffix:m/s²") var jump_squeeze_acceleration := 12.0
@export_range(0.25, 4.0, 0.05) var jump_charge_exponent := 2.0
@export_range(0.0, 0.25, 0.005, "suffix:m") var jump_support_margin := 0.06
@export_range(0.0, 3.0, 0.05, "suffix:m/s") var jump_max_rising_speed := 0.8
## Extra reach below the lowest vertex for the shared ground ray.
@export_range(0.0, 0.25, 0.005, "suffix:m") var ground_contact_margin := 0.03

var _prev_center := Vector3.ZERO
var _center := Vector3.ZERO
var _lowest_y := INF
var _points := PackedVector3Array()
var _prev_points := PackedVector3Array()
var _sample_frame := -1
var _on_ground := false
var _was_on_ground := false
var _ground_hit: Dictionary = {}
var _jump_charging := false
var _jump_charge := 0.0
var _fall_speed := 0.0
var _absorb_left := 0.0
var _impact_speed := 0.0
var _initialized := false
var _anchor_crawl := AnchorCrawl.new()
var _crawl_direction := Vector3.RIGHT
var _crawl_blend := 0.0
var _crawl_vertices := PackedInt32Array()
var _crawl_neighbors: Array[PackedInt32Array] = []

@onready var _squish_sound: AudioStreamPlayer3D = $SquishSound
@onready var _jump_sound: AudioStreamPlayer3D = $JumpSound
@onready var _configured_pressure := pressure_coefficient

func _physics_process(delta: float) -> void:
	var c := body_center()
	if not _initialized:
		_prev_center = c
		_initialized = true
		return
	var vel := (c - _prev_center) / delta
	_was_on_ground = _on_ground
	_check_ground(c)
	if not _on_ground:
		_fall_speed = maxf(-vel.y, 0.0)
	_handle_landing(vel)
	var dir := _movement_direction()
	var rolling := anchor_crawl_enabled and Input.is_action_pressed("roll")
	var squeezing := crawl_enabled and _on_ground and Input.is_action_pressed("crawl") and not rolling
	if _anchor_crawl.is_stepping() and (rolling or squeezing or not _on_ground
			or dir.is_zero_approx() or Input.is_action_just_pressed("jump")):
		release_crawl_anchors()
	var jumping := _handle_jump(vel.y, delta)
	squeezing = squeezing and not jumping
	if anchor_crawl_enabled:
		var crawling := _on_ground and not rolling and not squeezing and not jumping and not dir.is_zero_approx()
		var pressure := minf(_configured_pressure, ANCHOR_CRAWL_PRESSURE_LIMIT) if crawling else _configured_pressure
		if not is_equal_approx(pressure_coefficient, pressure):
			pressure_coefficient = move_toward(pressure_coefficient, pressure, PRESSURE_CHANGE_RATE * delta)
	if not anchor_crawl_enabled or rolling or squeezing or not _on_ground:
		_handle_movement(dir, vel, 0.85 if squeezing else target_speed)
	if jumping or not _on_ground or rolling:
		_crawl_blend = 0.0
	else:
		_crawl_blend = move_toward(_crawl_blend, float(squeezing), CRAWL_BLEND_SPEED * delta)
	if _crawl_blend > 0.0:
		_handle_crawl(dir, vel, delta)
	elif anchor_crawl_enabled and _on_ground and not rolling and not jumping and not dir.is_zero_approx():
		_handle_anchor_crawl(dir, vel, delta)
	_absorb_rebound(vel, delta)
	_prev_center = c

func _handle_landing(velocity: Vector3) -> void:
	if _was_on_ground or not _on_ground or _fall_speed < MIN_IMPACT_SPEED:
		return
	# Dissipate incoming motion at contact, before it compresses the mesh further.
	var normal: Vector3 = _ground_hit.normal
	var contact_speed := clampf(-velocity.dot(normal), 0.0, _fall_speed)
	var absorbed_speed := contact_speed * LANDING_IMPACT_DAMPING * (1.0 - landing_restitution)
	apply_central_impulse(normal * absorbed_speed * total_mass)
	_impact_speed = _fall_speed
	_absorb_left = landing_absorb_time
	if _fall_speed > 1.0:
		_squish_sound.volume_db = linear_to_db(clampf(_fall_speed / 6.0, 0.25, 1.0))
		_squish_sound.play()

func _absorb_rebound(vel: Vector3, delta: float) -> void:
	if _absorb_left <= 0.0:
		return
	_absorb_left -= delta
	var max_rise := _impact_speed * landing_restitution
	# While supported, upward motion lets the compressed mesh regain its shape.
	if not _on_ground and vel.y > max_rise:
		apply_central_impulse(Vector3.DOWN * (vel.y - max_rise) * total_mass)

func _check_ground(c: Vector3) -> void:
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(
		c, Vector3(c.x, _lowest_y - ground_contact_margin, c.z), collision_mask
	)
	query.exclude = [get_physics_rid()]
	_ground_hit = space.intersect_ray(query)
	_on_ground = not _ground_hit.is_empty()

func _movement_direction() -> Vector3:
	var dir := Vector3(
		Input.get_axis("move_left", "move_right"),
		0.0,
		Input.get_axis("move_forward", "move_back")
	)
	if dir.length_squared() < 0.01:
		return Vector3.ZERO
	var camera := get_viewport().get_camera_3d()
	if camera != null and camera.has_method("movement_basis"):
		var view_basis: Basis = camera.movement_basis()
		dir = view_basis * dir
	return dir.normalized()

func _handle_movement(dir: Vector3, vel: Vector3, speed: float) -> void:
	if dir == Vector3.ZERO:
		return
	var target_vel := dir * speed
	var max_dv := accel * get_physics_process_delta_time()
	var dv_x := clampf(target_vel.x - vel.x, -max_dv, max_dv)
	var dv_z := clampf(target_vel.z - vel.z, -max_dv, max_dv)
	apply_central_impulse(Vector3(dv_x, 0.0, dv_z) * total_mass)

func _handle_anchor_crawl(dir: Vector3, velocity: Vector3, delta: float) -> void:
	var support := ground_plane()
	var tangent_velocity := velocity.slide(support.normal)
	if not _anchor_crawl.is_stepping() and tangent_velocity.length() > ANCHOR_GRAB_SPEED:
		apply_central_impulse(-tangent_velocity.limit_length(ANCHOR_BRAKE_ACCEL * delta) * total_mass)
		return
	_anchor_crawl.advance(self, _points, _prev_points, _center, support, dir, delta)

func release_crawl_anchors() -> void:
	if _anchor_crawl.is_stepping():
		_anchor_crawl.stop(self)

func configured_pressure() -> float:
	return _configured_pressure

func _handle_crawl(dir: Vector3, center_velocity: Vector3, delta: float) -> void:
	if _points.is_empty() or _points.size() != _prev_points.size():
		return
	if dir != Vector3.ZERO:
		_crawl_direction = dir
	if _crawl_vertices.is_empty():
		_cache_crawl_neighbors()
	# Load the body against its support instead of pulling the contact vertices inward.
	var ground_normal: Vector3 = _ground_hit.normal
	apply_central_impulse(-ground_normal * CRAWL_GROUND_ACCEL * delta * total_mass * _crawl_blend)
	var side := Vector3.UP.cross(_crawl_direction)
	var point_mass := total_mass / _crawl_vertices.size()
	for i in _crawl_vertices:
		var offset := _points[i] - _center
		var velocity := (_points[i] - _prev_points[i]) / delta - center_velocity
		var width := offset.dot(side)
		var squeeze := -width * 3.0 - velocity.dot(side) * 1.2
		var vertical_damping := -velocity.y * 1.2
		# Pull sharp folds toward the surrounding surface while crawling.
		var smoothing := Vector3.ZERO
		var neighbors := _crawl_neighbors[i]
		for neighbor in neighbors:
			smoothing += _points[neighbor] - _points[i]
		if not neighbors.is_empty():
			smoothing *= 650.0 / neighbors.size()
		var dv := (side * squeeze + Vector3.UP * vertical_damping + smoothing).limit_length(48.0 * delta)
		apply_impulse(i, dv * point_mass * _crawl_blend)

func _cache_crawl_neighbors() -> void:
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var triangles: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var physical_indices: Dictionary[Vector3, int] = {}
	var welded := PackedInt32Array()
	# Render seams can map several mesh vertices to one simulated vertex.
	for i in vertices.size():
		if not physical_indices.has(vertices[i]):
			physical_indices[vertices[i]] = i
			_crawl_vertices.append(i)
		welded.append(physical_indices[vertices[i]])
	_crawl_neighbors.resize(vertices.size())
	for i in range(0, triangles.size(), 3):
		var a := welded[triangles[i]]
		var b := welded[triangles[i + 1]]
		var c := welded[triangles[i + 2]]
		_crawl_neighbors[a].append(b)
		_crawl_neighbors[b].append(c)
		_crawl_neighbors[c].append(a)

func _handle_jump(vertical_speed: float, delta: float) -> bool:
	# The lower vertices can still be in range just after takeoff.
	var starting := Input.is_action_just_pressed("jump") and vertical_speed <= jump_max_rising_speed
	if not _jump_charging and not starting:
		return false
	if not _has_jump_support():
		_jump_charging = false
		return false
	if not _jump_charging:
		_jump_charging = true
		_jump_charge = 0.0
	if Input.is_action_just_released("jump") or not Input.is_action_pressed("jump"):
		# Interpolate energy across the charge curve, then convert it to speed.
		var minimum := minf(min_jump_speed, max_jump_speed)
		var charge := pow(_jump_charge, jump_charge_exponent)
		var speed := sqrt(lerpf(minimum ** 2, max_jump_speed ** 2, charge))
		_jump_charging = false
		_absorb_left = 0.0
		apply_central_impulse(Vector3.UP * maxf(speed - vertical_speed, 0.0) * total_mass)
		_jump_sound.play()
		return true
	_jump_charge = minf(_jump_charge + delta / jump_charge_time, 1.0)
	# Load the soft body against the floor so its simulated contact patch flattens.
	var ground_normal: Vector3 = _ground_hit.normal
	apply_central_impulse(-ground_normal * jump_squeeze_acceleration * _jump_charge * delta * total_mass)
	return true

func _has_jump_support() -> bool:
	if not _on_ground:
		return false
	var normal: Vector3 = _ground_hit.normal
	var floor_position: Vector3 = _ground_hit.position
	for point in _points:
		if normal.dot(point - floor_position) <= jump_support_margin:
			return true
	return false

func cancel_jump_charge() -> void:
	_jump_charging = false
	_jump_charge = 0.0

func point_count() -> int:
	if mesh == null:
		return 0
	var arrays := mesh.surface_get_arrays(0)
	if arrays.is_empty():
		return 0
	return (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()

func _sample_points() -> void:
	var frame := Engine.get_physics_frames()
	if frame == _sample_frame:
		return
	_sample_frame = frame
	var buffer := _prev_points
	_prev_points = _points
	_points = buffer
	var n := point_count()
	_points.resize(n)

	var sum := Vector3.ZERO
	_lowest_y = global_position.y if n == 0 else INF
	for i in n:
		var point := get_point_transform(i)
		_points[i] = point
		sum += point
		_lowest_y = minf(_lowest_y, point.y)
	_center = sum / n if n > 0 else global_position

func is_grounded() -> bool:
	return _on_ground

## World-space support plane from the latest ground hit. Valid while grounded.
func ground_plane() -> Plane:
	return Plane(_ground_hit.normal, _ground_hit.position)

func body_center() -> Vector3:
	_sample_points()
	return _center
