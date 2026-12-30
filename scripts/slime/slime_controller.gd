extends SoftBody3D

const AnchorCrawl = preload("res://scripts/slime/slime_anchor_crawl.gd")
const MIN_IMPACT_SPEED := 0.8
const LANDING_IMPACT_DAMPING := 0.65
const ANCHOR_GRAB_SPEED := 0.85
const ANCHOR_BRAKE_ACCEL := 9.0
const ANCHOR_CRAWL_PRESSURE_LIMIT := 5.5
const PRESSURE_CHANGE_RATE := 48.0
const CONFINED_PRESSURE := 3.25
const WALL_CLEARANCE_RATIO := 0.41
const WALL_SPREAD := 155.0
const BEND_START := deg_to_rad(20.0)
const BEND_GAIN := 100.0
const BEND_CAP := 140.0
const GRAVITY := 9.81

static var motion_tuning := preload("res://data/SlimeMotion.tres")
# One welded rest mesh. Keep only CPU data, never a cage or its live impulses.
static var _last_surface := {}

@export var target_speed: float = 2.2
@export var accel: float = 30.0
@export var movement_brake_accel := -1.0
@export var movement_turn_accel := -1.0
var partial_squeeze := false
@export var crawl_enabled := false
@export var anchor_crawl_enabled := false
@export var squeeze_speed := 0.85
@export var squeeze_ground_accel := 10.0
@export var squeeze_blend_rate := 2.0
## Fraction of the impact speed the slime is allowed to rebound with.
## 1.0 falls back to the solver's own rebound; lower values kill the
## repeated bouncing after a long drop.
@export_range(0.0, 1.0, 0.01) var landing_restitution: float = 0.15

@export_range(0.0, 2.0, 0.05) var landing_absorb_time := 0.3

@export var water_enabled := true
## Relative to water. Zero uses the default from environment.tres.
@export_range(0.0, 3.0, 0.01, "or_greater") var relative_density := 0.0

var surface_grounding := true
## Extra reach below the lowest vertex for the shared ground ray.
@export_range(0.0, 0.25, 0.005, "suffix:m") var ground_contact_margin := 0.03

var _prev_center := Vector3.ZERO
var _velocity := Vector3.ZERO
var _center := Vector3.ZERO
var _lowest_point := Vector3.INF
var _points := PackedVector3Array()
var _prev_points := PackedVector3Array()
var _sample_frame := -1
var _batch_surface := false
var _on_ground := false
var _was_on_ground := false
var _ground_hit: Dictionary = {}
var _fall_speed := 0.0
var _absorb_left := 0.0
var _impact_speed := 0.0
var _jump_restitution := 0.0
var _impact_restitution := 0.0
var _initialized := false
var _launch_pending := false
var _anchor_crawl := AnchorCrawl.new()
var _crawl_direction := Vector3.RIGHT
var _crawl_blend := 0.0
var _crawl_vertices := PackedInt32Array()
var _crawl_neighbors: Array[PackedInt32Array] = []
var resist_folds := false
var _squeeze_room := 0.0
var _rest_diameter := 0.0
var _hinges: Array[Vector4i] = []
var _bend_impulses := PackedVector3Array()

var _areas := PackedFloat32Array()
var _volume := 0.0
var _water: Dictionary = {}
var water_sampler: Node
var water_force := Vector3.ZERO
var _cargo_mass := 0.0
var _cargo_volume := 0.0
var _cargo_restitution := 0.0

signal landed(impact_speed_mps: float)
signal support_sound(voice: AudioStreamPlayer3D, lift: bool, point: Vector3, surface: Dictionary, weight: float)

@onready var _squish_sound: AudioStreamPlayer3D = $SquishSound
@onready var _landing_db := _squish_sound.volume_db
var _configured_pressure := 0.0

func _ready() -> void:
	if water_enabled and _water.is_empty():
		var settings := get_node_or_null("/root/WaterSettings")
		if settings != null:
			_water = settings.water
	_batch_surface = has_method(&"sample_surface") and OS.get_environment("SLIME_POINT_BATCH") != "0"
	_cache_surface_weights()
	if not _water.is_empty():
		pressure_coefficient = float(_water.get("pressure", pressure_coefficient))
	_configured_pressure = pressure_coefficient


func configure_water(settings: Dictionary) -> void:
	_water = settings
	water_enabled = not settings.is_empty()


func set_spawn_velocity(velocity: Vector3) -> void:
	_velocity = velocity
	_launch_pending = true


func body_velocity() -> Vector3:
	return _velocity

func _rest_surface() -> Array:
	return call(&"get_rest_surface") if has_method(&"get_rest_surface") else []


## Only for initial attachment. A simulated mesh can already be in world space.
func initial_surface() -> Array:
	var arrays := _rest_surface()
	return mesh.surface_get_arrays(0) if arrays.is_empty() else arrays


func _cache_surface_weights(reuse := true) -> void:
	if mesh == null:
		return
	var arrays := _rest_surface()
	var native_ring := resist_folds and _batch_surface and not arrays.is_empty() and has_method(&"get_rest_neighbors")
	if arrays.is_empty():
		arrays = mesh.surface_get_arrays(0)
	var verts := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var same_faces: bool = reuse and native_ring and not _last_surface.is_empty() \
			and _last_surface.verts.size() == verts.size() and _last_surface.indices == indices
	var same_shape: bool = same_faces and _last_surface.verts == verts
	if same_shape:
		_areas = _last_surface.areas.duplicate()
		_volume = _last_surface.volume
	else:
		_measure_surface(verts, indices)
	if not resist_folds:
		return
	var ring: Dictionary = {}
	if same_faces:
		ring = _last_surface.ring
	elif native_ring:
		ring = call(&"get_rest_neighbors")
	if ring.is_empty():
		_cache_crawl_neighbors(arrays)
	else:
		if reuse and not same_shape:
			ring.neighbors.make_read_only()
			ring.hinges.make_read_only()
			_last_surface = {
				"verts": verts, "indices": indices, "ring": ring,
				"areas": _areas.duplicate(), "volume": _volume,
			}
		_crawl_vertices = ring.vertices.duplicate()
		_crawl_neighbors = ring.neighbors
		_hinges = ring.hinges
	_bend_impulses.resize(verts.size())
	_rest_diameter = pow(6.0 * _volume / PI, 1.0 / 3.0)
	_squeeze_room = 1.0


func _measure_surface(verts: PackedVector3Array, indices: PackedInt32Array) -> void:
	_areas.resize(verts.size())
	_areas.fill(0.0)
	var signed_volume := 0.0
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		var normal := (verts[b] - verts[a]).cross(verts[c] - verts[a])
		var share := normal.length() * 0.5 / 3.0
		_areas[a] += share
		_areas[b] += share
		_areas[c] += share
		signed_volume += verts[a].dot(normal) / 6.0
	_volume = absf(signed_volume)

func surface_area() -> float:
	var sum := 0.0
	for a in _areas:
		sum += a
	return sum

func volume() -> float:
	return _volume


func set_cargo_load(mass: float, displaced_volume: float, restitution: float) -> void:
	total_mass += mass - _cargo_mass
	_cargo_mass = mass
	_cargo_volume = displaced_volume
	_cargo_restitution = restitution


func apply_cargo_impact(at: Vector3, reaction_velocity: Vector3) -> void:
	const PATCH_RADIUS := 0.25
	const MAX_PATCH_SPEED := 2.4
	const IMPACT_GAIN := 2.5
	_sample_points()
	if _points.is_empty():
		return
	var response := (reaction_velocity * (IMPACT_GAIN * _cargo_mass / total_mass)).limit_length(MAX_PATCH_SPEED)
	var peak_impulse := response * (total_mass / _points.size())
	var radius_squared := PATCH_RADIUS * PATCH_RADIUS
	for i in _points.size():
		var distance_squared := _points[i].distance_squared_to(at)
		if distance_squared < radius_squared:
			apply_impulse(i, peak_impulse * (1.0 - distance_squared / radius_squared))


func body_extent(direction: Vector3) -> float:
	_sample_points()
	if _batch_surface:
		return call(&"surface_extent", _points, _center, direction)
	var extent := 0.0
	for point in _points:
		extent = maxf(extent, (point - _center).dot(direction))
	return extent


func _physics_process(delta: float) -> void:
	var c := body_center()
	if not _initialized:
		_prev_center = c
		_initialized = true
		# Only a restored swimmer can already have a wet support reply.
		if is_instance_valid(water_sampler) and water_sampler.contacts.wet:
			_step_water(_velocity, false, delta)
		if not _velocity.is_zero_approx():
			apply_central_impulse(_velocity * total_mass)
		return
	# Jolt can publish local coordinates before the first step at the spawn position.
	var vel := _velocity if _launch_pending else (c - _prev_center) / delta
	_launch_pending = false
	_velocity = vel
	_was_on_ground = _on_ground
	_check_ground(c)
	if not _on_ground:
		_fall_speed = maxf(-vel.y, 0.0)
	_handle_landing(vel)
	_control(vel, delta)
	_prev_center = c


func _control(vel: Vector3, delta: float) -> void:
	var dir := _movement_direction()
	var rolling := anchor_crawl_enabled and Input.is_action_pressed("roll")
	var crawl_held := Input.is_action_pressed("crawl")
	var diving := crawl_held and _can_dive(_center)
	var squeezing := crawl_enabled and _on_ground and crawl_held and not rolling and not diving
	var under_roof := resist_folds and _under_low_roof()
	if _anchor_crawl.is_stepping() and (rolling or squeezing or not _on_ground
			or dir.is_zero_approx()):
		release_crawl_anchors()
	if anchor_crawl_enabled or resist_folds:
		var crawling := (anchor_crawl_enabled and _on_ground and not rolling
				and not squeezing and not dir.is_zero_approx())
		var pressure := minf(_configured_pressure, ANCHOR_CRAWL_PRESSURE_LIMIT) if crawling else _configured_pressure
		if resist_folds:
			_squeeze_room = _squeeze_clearance(dir) if squeezing and not under_roof else 1.0
			pressure = lerpf(minf(CONFINED_PRESSURE, pressure), pressure, _squeeze_room)
			if not crawl_enabled and not dir.is_zero_approx():
				var compression := 1.0 - _squeeze_clearance(dir)
				pressure += compression * 36.0
		if not is_equal_approx(pressure_coefficient, pressure):
			pressure_coefficient = move_toward(pressure_coefficient, pressure, PRESSURE_CHANGE_RATE * delta)
	if not anchor_crawl_enabled or rolling or squeezing or not _on_ground:
		_handle_movement(dir, vel, squeeze_speed if squeezing else target_speed, under_roof)
	if not _on_ground or rolling or diving:
		_crawl_blend = 0.0
	else:
		var strength := float(squeezing)
		if partial_squeeze and crawl_held:
			strength = 0.24
		_crawl_blend = move_toward(_crawl_blend, 0.0 if under_roof else strength, squeeze_blend_rate * delta)
	if _crawl_blend > 0.0:
		_handle_crawl(dir, vel, delta)
	elif anchor_crawl_enabled and _on_ground and not rolling and not dir.is_zero_approx():
		_handle_anchor_crawl(dir, vel, delta)
	_absorb_rebound(vel, delta)
	if resist_folds:
		_resist_folds(delta)
	_step_water(vel, diving)


## Return the current from the same support sample used for buoyancy and drag.
func _step_water(vel: Vector3, diving: bool, entry_step := 0.0) -> Vector3:
	water_force = Vector3.ZERO
	if not water_enabled or _water.is_empty():
		return Vector3.ZERO
	if not is_instance_valid(water_sampler) or not "crest_preview" in water_sampler or not water_sampler.crest_preview:
		if (_water.has("flat_water_drag") or DisplayServer.get_name() == "headless") and touches_water():
			_step_flat_buoyancy(vel, diving)
		return Vector3.ZERO
	var at := Vector2(_center.x, _center.z)
	var box: Dictionary = water_sampler.crest_preview.floating_box
	if box.is_empty():
		return Vector3.ZERO
	var water: Dictionary = water_sampler.sample(self, at, box._ObjectWidth * 0.5)
	# Sampling refreshes contacts for this tick, even on a dry bank.
	if not touches_water():
		return Vector3.ZERO
	var floating := preload("res://scripts/environment/crest_floating.gd")
	# During a dive lift can balance gravity, but cannot cancel the dive input.
	var lift_limit := float(ProjectSettings.get_setting("physics/3d/default_gravity")) if diving else INF
	var acceleration := floating.slime_acceleration(box, water, _center, float(_water.level), vel, lift_limit,
			motion_tuning.buoyancy, motion_tuning.water_drag)
	water_force = acceleration * total_mass
	if diving and water.valid:
		water_force.y -= (total_mass - _cargo_mass) * float(_water.dive_accel_mps2) * motion_tuning.dive_speed
	if water_force == Vector3.ZERO:
		return water.get("support_velocity", water.get("surface_velocity", Vector3.ZERO))
	if entry_step > 0.0:
		# Jolt's vertex force uses the previous step, which can be zero on load.
		apply_central_impulse(water_force * entry_step)
	else:
		for i in _points.size():
			apply_force(i, water_force / _points.size())
	return water.get("support_velocity", water.get("surface_velocity", Vector3.ZERO))


# The course lake is a plane in both renderers. Headless fixtures also use this fallback.
func _step_flat_buoyancy(vel: Vector3, diving: bool) -> void:
	var displaced := _volume + _cargo_volume
	var ratio := buoyancy_density() * _volume
	if displaced <= 0.0 or ratio <= 0.0 or _points.is_empty():
		return
	var radius := pow(3.0 * displaced / (4.0 * PI), 1.0 / 3.0)
	var fraction := clampf((float(_water.get("level", 0.0)) - _center.y + radius) / (2.0 * radius), 0.0, 1.0)
	if fraction <= 0.0:
		return
	var mass := total_mass - _cargo_mass
	var wet_mass := mass / ratio * displaced * fraction
	var lift := GRAVITY * wet_mass * motion_tuning.buoyancy * float(_water.get("buoyancy_gain", 1.0))
	var drag := float(_water.get("flat_water_drag", _water.get("drag", 1.8))) * wet_mass * motion_tuning.water_drag
	var dive := mass * float(_water.dive_accel_mps2) * motion_tuning.dive_speed if diving else 0.0
	water_force = Vector3.UP * (lift - dive) - vel * drag
	if water_force == Vector3.ZERO:
		return
	var bias := water_force / float(_points.size())
	for i in _points.size():
		apply_force(i, bias)


func _can_dive(center: Vector3) -> bool:
	var area: Rect2 = _water.get("dive_area", Rect2())
	var level := float(_water.get("level", 0.0))
	if not area.has_point(Vector2(center.x, center.z)):
		return false
	# Crest can float the centre above the waterline while the shell is wet.
	if is_instance_valid(water_sampler) and "crest_preview" in water_sampler and water_sampler.crest_preview:
		return _lowest_point.y <= level
	return center.y <= level


func buoyancy_density() -> float:
	if relative_density > 0.0:
		return relative_density
	return float(_water.get("density", 0.62))


func loaded_buoyancy_density() -> float:
	if _cargo_mass <= 0.0:
		return buoyancy_density()
	var water_density := (total_mass - _cargo_mass) / (buoyancy_density() * _volume)
	return total_mass / (water_density * (_volume + _cargo_volume))


func _play_sound(sound: AudioStreamPlayer3D, weight: float) -> void:
	# Jolt moves the surface independently of the SoftBody3D transform.
	sound.global_position = body_center()
	if support_sound.has_connections() and _on_ground and not _ground_hit.is_empty():
		support_sound.emit(sound, sound != _squish_sound, _ground_hit.position, support_surface(), weight)
	sound.play()


func _handle_landing(velocity: Vector3) -> void:
	if _was_on_ground or not _on_ground:
		return
	# The jump's extra rebound applies only to its first landing.
	_impact_restitution = _jump_restitution
	_jump_restitution = 0.0
	if surface_grounding:
		if _fall_speed < MIN_IMPACT_SPEED:
			return
		# Dissipate incoming motion when the mesh reaches the support.
		var normal: Vector3 = _ground_hit.normal
		var contact_speed := clampf(-velocity.dot(normal), 0.0, _fall_speed)
		var absorbed_speed := contact_speed * LANDING_IMPACT_DAMPING
		absorbed_speed *= 1.0 - maxf(_impact_restitution, maxf(landing_restitution, _cargo_restitution))
		apply_central_impulse(normal * absorbed_speed * total_mass)
	_impact_speed = _fall_speed
	_absorb_left = landing_absorb_time
	if _fall_speed > 1.0:
		var db: float = _squish_sound.get_meta(&"mix_db", _landing_db)
		_squish_sound.volume_db = db + linear_to_db(clampf(_fall_speed / 6.0, 0.25, 1.0))
		_play_sound(_squish_sound, clampf(_fall_speed / 6.0, 0.0, 1.0))
	landed.emit(_fall_speed)

func _absorb_rebound(vel: Vector3, delta: float) -> void:
	if _absorb_left <= 0.0 or landing_absorb_time <= 0.0:
		return
	_absorb_left = maxf(_absorb_left - delta, 0.0)
	var restitution := maxf(_impact_restitution, maxf(landing_restitution, _cargo_restitution))
	var max_rise := _impact_speed * restitution
	if surface_grounding:
		# Give the compressed mesh room to recover while it is still supported.
		if _on_ground:
			return
	else:
		if restitution >= 1.0:
			return
		# Attenuate the permitted rebound as the shell releases stored energy.
		var elapsed_fraction := 1.0 - _absorb_left / landing_absorb_time
		max_rise *= pow(restitution, elapsed_fraction)
	if vel.y > max_rise:
		apply_central_impulse(Vector3.DOWN * (vel.y - max_rise) * total_mass)

func _check_ground(c: Vector3) -> void:
	var space := get_world_3d().direct_space_state
	var support_y := _lowest_point.y - ground_contact_margin if surface_grounding else c.y - 0.65
	var query := PhysicsRayQueryParameters3D.create(
		c, Vector3(c.x, support_y, c.z), collision_mask
	)
	query.exclude = [get_physics_rid()]
	_ground_hit = space.intersect_ray(query)
	_on_ground = not _ground_hit.is_empty()

func _movement_direction() -> Vector3:
	if get_tree().get_first_node_in_group("crest_helm"):
		return Vector3.ZERO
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

func _handle_movement(dir: Vector3, vel: Vector3, speed: float, under_roof: bool) -> void:
	var rate := accel
	if dir == Vector3.ZERO and (movement_brake_accel < 0.0 or not _on_ground):
		return
	if dir == Vector3.ZERO:
		rate = movement_brake_accel
	elif movement_turn_accel >= 0.0:
		var horizontal_velocity := Vector3(vel.x, 0.0, vel.z)
		if horizontal_velocity.length_squared() > 0.01 and dir.dot(horizontal_velocity.normalized()) < 0.99:
			rate = movement_turn_accel
	var target_vel := dir * speed
	if under_roof and not dir.is_zero_approx():
		target_vel = _limit_wall_push(target_vel)
	var max_dv := rate * get_physics_process_delta_time()
	var dv_x := clampf(target_vel.x - vel.x, -max_dv, max_dv)
	var dv_z := clampf(target_vel.z - vel.z, -max_dv, max_dv)
	apply_central_impulse(Vector3(dv_x, 0.0, dv_z) * (total_mass - _cargo_mass))


func _under_low_roof() -> bool:
	var ray := PhysicsRayQueryParameters3D.create(
			_center, _center + Vector3.UP * _rest_diameter * 0.5, collision_mask, [get_physics_rid()])
	var roof := get_world_3d().direct_space_state.intersect_ray(ray)
	return not roof.is_empty() and roof.collider is StaticBody3D and roof.normal.y < -0.5


func _limit_wall_push(target: Vector3) -> Vector3:
	# Under a low ceiling the shell cannot expand upward to absorb a wall push.
	var ray := PhysicsRayQueryParameters3D.create(
			_center, _center + target.normalized() * _rest_diameter, collision_mask, [get_physics_rid()])
	var wall := get_world_3d().direct_space_state.intersect_ray(ray)
	if wall.is_empty() or not wall.collider is StaticBody3D:
		return target
	var normal: Vector3 = wall.normal
	if absf(normal.y) > 0.2:
		return target
	normal = normal.slide(Vector3.UP).normalized()
	var distance: float = (_center - wall.position).dot(normal)
	var clearance := distance - _rest_diameter * WALL_CLEARANCE_RATIO
	var compression := 1.0 - smoothstep(WALL_CLEARANCE_RATIO, 0.60, distance / _rest_diameter)
	if compression > 0.0 and target.dot(normal) < 0.0:
		_spread_on_wall(normal, compression)
	var approach := maxf(clearance, 0.0) * 10.0
	return target + normal * maxf(0.0, -target.dot(normal) - approach)


func _spread_on_wall(normal: Vector3, compression: float) -> void:
	# Spread the contact side more than the free arc. Cancel net thrust along the wall.
	var tangent := Vector3.UP.cross(normal)
	var point_mass := total_mass / _crawl_vertices.size()
	var gain := compression * WALL_SPREAD * get_physics_process_delta_time() * point_mass
	var net := 0.0
	for i in _crawl_vertices:
		var offset := _points[i] - _center
		var near_wall := 1.0 - smoothstep(-0.4, 0.35, offset.dot(normal) / _rest_diameter)
		var impulse := offset.dot(tangent) * near_wall * gain
		apply_impulse(i, tangent * impulse)
		net += impulse
	apply_central_impulse(-tangent * net)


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

func set_configured_pressure(value: float) -> void:
	_configured_pressure = value
	pressure_coefficient = value


func configured_pressure() -> float:
	return _configured_pressure


# Ease pressure and crawl smoothing in a slot. Hinge resistance stays active.
func _squeeze_clearance(dir: Vector3) -> float:
	var side := Vector3.UP.cross(dir if dir != Vector3.ZERO else _crawl_direction)
	var width := body_extent(side) + body_extent(-side)
	return smoothstep(0.75, 1.0, width / _rest_diameter)


func _handle_crawl(dir: Vector3, center_velocity: Vector3, delta: float) -> void:
	if _points.is_empty() or _points.size() != _prev_points.size():
		return
	if dir != Vector3.ZERO:
		_crawl_direction = dir
	if _crawl_vertices.is_empty():
		_cache_crawl_neighbors(mesh.surface_get_arrays(0))
	# Load the body against its support instead of pulling the contact vertices inward.
	var ground_normal: Vector3 = _ground_hit.normal
	apply_central_impulse(-ground_normal * squeeze_ground_accel * delta * total_mass * _crawl_blend)
	var side := Vector3.UP.cross(_crawl_direction)
	var point_mass := total_mass / _crawl_vertices.size()
	var smoothing_rate := lerpf(650.0, 325.0, _squeeze_room)
	for i in _crawl_vertices:
		var offset := _points[i] - _center
		var velocity := (_points[i] - _prev_points[i]) / delta - center_velocity
		var width := offset.dot(side)
		var squeeze := -width * 3.0 - velocity.dot(side) * 1.2
		var vertical_damping := -velocity.y * 1.2
		var smoothing := Vector3.ZERO
		var neighbors := _crawl_neighbors[i]
		for neighbor in neighbors:
			smoothing += _points[neighbor] - _points[i]
		if not neighbors.is_empty():
			smoothing *= smoothing_rate / neighbors.size()
		var dv := (side * squeeze + Vector3.UP * vertical_damping + smoothing).limit_length(48.0 * delta)
		apply_impulse(i, dv * point_mass * _crawl_blend)

func _resist_folds(delta: float) -> void:
	if _points.size() != _prev_points.size() or _crawl_vertices.is_empty():
		return
	_compute_bend_impulses(delta)
	for i in _crawl_vertices:
		if _bend_impulses[i] != Vector3.ZERO:
			apply_impulse(i, _bend_impulses[i])


func _compute_bend_impulses(delta: float) -> void:
	_bend_impulses.fill(Vector3.ZERO)
	var point_mass := total_mass / _crawl_vertices.size()
	var cutoff := cos(BEND_START)
	# x,y form the shared edge. z,w are opposite vertices in clockwise faces.
	for h in _hinges:
		var a := _points[h.x]
		var edge := _points[h.y] - a
		var c := _points[h.z] - a
		var d := _points[h.w] - a
		var left := c.cross(edge)
		if left.dot(d) <= 0.0: # Convex or flat.
			continue
		var right := edge.cross(d)
		if minf(left.length_squared(), right.length_squared()) < 1e-14:
			continue
		var l := left.normalized()
		var r := right.normalized()
		var cosine := l.dot(r)
		if cosine >= cutoff:
			continue
		var angle := acos(clampf(cosine, -1.0, 1.0))
		# Dihedral gradients scale with inverse triangle height. Project the
		# reactions onto both ends of the edge to balance force and torque.
		var length := edge.length()
		var inv := 1.0 / edge.length_squared()
		var p := l * (length / left.length())
		var q := r * (length / right.length())
		var b := p * (c.dot(edge) * inv) + q * (d.dot(edge) * inv)
		var origin := p + q - b
		var norm := p.length_squared() + q.length_squared() + origin.length_squared() + b.length_squared()
		var speed := (p.dot(_points[h.z] - _prev_points[h.z]) + q.dot(_points[h.w] - _prev_points[h.w])
				- origin.dot(a - _prev_points[h.x]) - b.dot(_points[h.y] - _prev_points[h.y])) / delta
		var rate := BEND_GAIN * (angle - BEND_START) + 0.15 * speed
		var size := clampf(rate, 0.0, BEND_CAP) * point_mass / norm
		_bend_impulses[h.z] -= p * size
		_bend_impulses[h.w] -= q * size
		_bend_impulses[h.y] += b * size
		_bend_impulses[h.x] += origin * size


func _pair_edge(edges: Dictionary, a: int, b: int, c: int) -> void:
	var reverse := Vector2i(b, a)
	if edges.has(reverse):
		_hinges.append(Vector4i(a, b, c, edges[reverse]))
	else:
		edges[Vector2i(a, b)] = c


func _cache_crawl_neighbors(arrays: Array) -> void:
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
	var edges := {}
	for i in range(0, triangles.size(), 3):
		var a := welded[triangles[i]]
		var b := welded[triangles[i + 1]]
		var c := welded[triangles[i + 2]]
		_crawl_neighbors[a].append(b)
		_crawl_neighbors[b].append(c)
		_crawl_neighbors[c].append(a)
		if resist_folds:
			_pair_edge(edges, a, b, c)
			_pair_edge(edges, b, c, a)
			_pair_edge(edges, c, a, b)

func point_count() -> int:
	# One weight per render vertex, including seams. Avoid reading back the dynamic mesh.
	if not _areas.is_empty():
		return _areas.size()
	return mesh.surface_get_array_len(0) if mesh != null and mesh.get_surface_count() > 0 else 0

func _sample_points() -> void:
	var frame := Engine.get_physics_frames()
	if frame == _sample_frame:
		return
	_sample_frame = frame
	var buffer := _prev_points
	_prev_points = _points
	_points = buffer
	var n := point_count()
	if _batch_surface and n > 0:
		var result: Array = call(&"sample_surface")
		if not result.is_empty():
			_points = result[0]
			_center = result[1]
			_lowest_point = result[2]
			return
	_points.resize(n)

	var sum := Vector3.ZERO
	_lowest_point = global_position if n == 0 else Vector3.INF
	for i in n:
		var point := get_point_transform(i)
		_points[i] = point
		sum += point
		if point.y < _lowest_point.y:
			_lowest_point = point
	_center = sum / n if n > 0 else global_position

func is_grounded() -> bool:
	return _on_ground


func support_surface() -> Dictionary:
	return preload("res://scripts/environment/world_surface.gd").from_hit(_ground_hit) if _on_ground else {}


## Reuse this tick's support sample and lowest vertex. No extra Crest query.
func touches_water() -> bool:
	if not water_enabled or _water.is_empty():
		return false
	if is_instance_valid(water_sampler):
		var contacts: Node = water_sampler.contacts
		return contacts.wet and _lowest_point.y <= contacts.level + contacts.lift
	return _lowest_point.y <= float(_water.level)


## World-space support plane from the latest ground hit. Valid while grounded.
func ground_plane() -> Plane:
	return Plane(_ground_hit.normal, _ground_hit.position)

func body_center() -> Vector3:
	_sample_points()
	return _center


## Simulated world-space vertices in render mesh index order.
func body_surface_points(previous: bool = false) -> PackedVector3Array:
	_sample_points()
	return _prev_points if previous else _points
