extends SoftBody3D

@export var target_speed: float = 2.2
@export var jump_impulse: float = 4.0
@export var accel: float = 30.0
@export var crawl_enabled := false
## Fraction of the impact speed the slime is allowed to rebound with.
## 1.0 falls back to the solver's own rebound; lower values kill the
## repeated bouncing after a long drop.
@export_range(0.0, 1.0, 0.01) var landing_restitution: float = 0.15

@export_range(0.0, 2.0, 0.05) var landing_absorb_time := 0.3

## Relative to water. Zero uses the default from environment.json.
@export_range(0.0, 3.0, 0.01, "or_greater") var relative_density := 0.0

const Gravity := 9.81

var _prev_center := Vector3.ZERO
var _center := Vector3.ZERO
var _points := PackedVector3Array()
var _prev_points := PackedVector3Array()
var _sample_frame := -1
var _on_ground := false
var _was_on_ground := false
var _fall_speed := 0.0
var _absorb_left := 0.0
var _impact_speed := 0.0
var _initialized := false
var _crawl_direction := Vector3.RIGHT
var _crawl_neighbors: Array[PackedInt32Array] = []

var _areas := PackedFloat32Array()
var _volume := 0.0
var _water: Dictionary = {}
var _splash_armed := true

signal entered_water(speed: float)

var last_water_entry_velocity := Vector3.ZERO

@onready var _squish_sound: AudioStreamPlayer3D = $SquishSound
@onready var _jump_sound: AudioStreamPlayer3D = $JumpSound

func _ready() -> void:
	var mat := get_surface_override_material(0) as BaseMaterial3D
	if mat:
		# The water surface reads the opaque scene color. Include the
		# slime there so its submerged half can be tinted and refracted.
		mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	var settings := get_node_or_null("/root/WaterSettings")
	if settings != null:
		_water = settings.water
	_cache_surface_weights()
	if not _water.is_empty():
		pressure_coefficient = float(_water.get("pressure", pressure_coefficient))

func _cache_surface_weights() -> void:
	if mesh == null:
		return
	var arrays := mesh.surface_get_arrays(0)
	var verts := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	_areas.resize(verts.size())
	_areas.fill(0.0)
	var signed_volume := 0.0
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		var area := (verts[b] - verts[a]).cross(verts[c] - verts[a]).length() * 0.5
		var share := area / 3.0
		_areas[a] += share
		_areas[b] += share
		_areas[c] += share
		signed_volume += verts[a].dot((verts[b] - verts[a]).cross(verts[c] - verts[a])) / 6.0
	_volume = absf(signed_volume)

func surface_area() -> float:
	var sum := 0.0
	for a in _areas:
		sum += a
	return sum

func volume() -> float:
	return _volume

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
		_fall_speed = -vel.y
	var dir := _movement_direction()
	var crawling := crawl_enabled and _on_ground and Input.is_action_pressed("crawl")
	crawling = crawling and not Input.is_action_just_pressed("jump")
	_handle_movement(dir, vel, 0.85 if crawling else target_speed)
	if crawling:
		_handle_crawl(dir, vel, delta)
	_handle_landing()
	_handle_jump()
	_absorb_rebound(vel, delta)
	_apply_water_forces(vel, delta)
	_check_water_entry(vel)
	_prev_center = c

func _apply_water_forces(vel: Vector3, delta: float) -> void:
	if _water.is_empty() or _points.is_empty():
		return
	var level := float(_water.get("level", 0.0))
	var radius := pow(3.0 * _volume / (4.0 * PI), 1.0 / 3.0)
	if radius <= 0.0:
		return
	var depth := level - _center.y
	var fraction := clampf((depth + radius) / (2.0 * radius), 0.0, 1.0)
	if fraction <= 0.0:
		return
	# Archimedes on the equivalent sphere, then spread evenly over every point.
	# An even spread translates the body without deforming it; per-point
	# hydrostatic forces stretch a soft body to about twice its rest height and
	# the stretch feeds back into the displaced volume.
	# `density` is the slime's density relative to water, so the water density
	# that floats it at that fraction is mass / (density * volume). Solving for
	# the water density leaves total_mass and every impulse tuned against it
	# untouched, which keeps jump, poke and push behaviour identical.
	var ratio := buoyancy_density() * _volume
	if ratio <= 0.0:
		return
	var water_density := total_mass / ratio
	var buoyancy := Gravity * water_density * _volume * fraction * float(_water.get("buoyancy_gain", 1.0))
	var damp := float(_water.get("drag", 1.8)) * _volume * fraction * water_density
	var bias := (Vector3.UP * buoyancy - vel * damp) / float(_points.size())
	for i in _points.size():
		apply_force(i, bias)

func buoyancy_density() -> float:
	if relative_density > 0.0:
		return relative_density
	return float(_water.get("density", 0.62))


func _check_water_entry(velocity: Vector3) -> void:
	if _water.is_empty():
		return
	var level := float(_water.get("level", 0.0))
	var submerged := _center.y < level
	if submerged and _splash_armed and velocity.y < -0.8:
		last_water_entry_velocity = velocity
		entered_water.emit(-velocity.y)
	_splash_armed = not submerged

func _handle_landing() -> void:
	if _was_on_ground or not _on_ground:
		return
	_impact_speed = maxf(_fall_speed, 0.0)
	_absorb_left = landing_absorb_time
	if _fall_speed > 1.0:
		_squish_sound.volume_db = linear_to_db(clampf(_fall_speed / 6.0, 0.25, 1.0))
		_squish_sound.play()

func _absorb_rebound(vel: Vector3, delta: float) -> void:
	if _absorb_left <= 0.0 or landing_absorb_time <= 0.0:
		return
	_absorb_left = maxf(_absorb_left - delta, 0.0)
	if landing_restitution >= 1.0:
		return
	# The shell continues releasing energy as it recovers from compression.
	# Attenuate the permitted rebound speed over the absorption window.
	var elapsed_fraction := 1.0 - _absorb_left / landing_absorb_time
	var max_rise := _impact_speed * pow(landing_restitution, 1.0 + elapsed_fraction)
	if vel.y > max_rise:
		apply_central_impulse(Vector3.DOWN * (vel.y - max_rise) * total_mass)

func _check_ground(c: Vector3) -> void:
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(
		c, c + Vector3.DOWN * 0.65, collision_mask
	)
	query.exclude = [get_physics_rid()]
	_on_ground = not space.intersect_ray(query).is_empty()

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

func _handle_crawl(dir: Vector3, center_velocity: Vector3, delta: float) -> void:
	if _points.is_empty() or _points.size() != _prev_points.size():
		return
	if dir != Vector3.ZERO:
		_crawl_direction = dir
	if _crawl_neighbors.is_empty():
		_cache_crawl_neighbors()
	var side := Vector3.UP.cross(_crawl_direction)
	var point_mass := total_mass / _points.size()
	for i in _points.size():
		var offset := _points[i] - _center
		var velocity := (_points[i] - _prev_points[i]) / delta - center_velocity
		var width := offset.dot(side)
		# Spread the compression across the surface so neighboring points
		# aren't driven toward the same hard width or height limit.
		var squeeze := -width * 4.5 - velocity.dot(side) * 1.2
		var flatten := -offset.y * 5.0 - velocity.y * 1.2
		# Pull sharp folds toward the surrounding surface while crawling.
		var smoothing := Vector3.ZERO
		var neighbors := _crawl_neighbors[i]
		for neighbor in neighbors:
			smoothing += _points[neighbor] - _points[i]
		if not neighbors.is_empty():
			smoothing *= 650.0 / neighbors.size()
		var dv := (side * squeeze + Vector3.UP * flatten + smoothing).limit_length(48.0 * delta)
		apply_impulse(i, dv * point_mass)

func _cache_crawl_neighbors() -> void:
	_crawl_neighbors.resize(_points.size())
	var triangles: PackedInt32Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	# Each directed edge occurs once on the closed, consistently wound mesh.
	for i in range(0, triangles.size(), 3):
		var a := triangles[i]
		var b := triangles[i + 1]
		var c := triangles[i + 2]
		_crawl_neighbors[a].append(b)
		_crawl_neighbors[b].append(c)
		_crawl_neighbors[c].append(a)

func _handle_jump() -> void:
	if Input.is_action_just_pressed("jump") and _on_ground:
		_absorb_left = 0.0
		apply_central_impulse(Vector3.UP * jump_impulse)
		_jump_sound.play()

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
	for i in n:
		var point := get_point_transform(i)
		_points[i] = point
		sum += point
	_center = sum / n if n > 0 else global_position

func is_grounded() -> bool:
	return _on_ground

func body_center() -> Vector3:
	_sample_points()
	return _center
