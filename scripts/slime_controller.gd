extends SoftBody3D

const AnchorCrawl = preload("res://scripts/slime_anchor_crawl.gd")
const WaterSkin = preload("res://scripts/environment/crest_skin.gd")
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
const WATER_ENTRY_DEPTH := 0.065
const WATER_EXIT_DEPTH := 0.025

@export var target_speed: float = 2.2
@export var jump_impulse: float = 4.0
@export var accel: float = 30.0
@export var movement_brake_accel := -1.0
@export var movement_turn_accel := -1.0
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
## Relative to water. Zero uses the default from environment.json.
@export_range(0.0, 3.0, 0.01, "or_greater") var relative_density := 0.0

@export_group("Charged Jump")
@export var charged_jump_enabled := false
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
var _velocity := Vector3.ZERO
var _center := Vector3.ZERO
var _lowest_point := Vector3.INF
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
var _in_water := false
var water_sampler: Node
var _water_recovering := false
var _water_support := Vector3.ZERO
var _water_generation := -1
var water_skin: WaterSkin
var _water_lift := 0.0
var water_force := Vector3.ZERO
var _water_slope := Vector2.ZERO
var _water_faces := PackedInt32Array()
var _depths := PackedFloat32Array()
var _cargo_mass := 0.0
var _cargo_volume := 0.0
var _cargo_restitution := 0.0

signal water_surface_crossed(at: Vector2, velocity: Vector3)
signal landed(impact_speed_mps: float)

@onready var _squish_sound: AudioStreamPlayer3D = $SquishSound
@onready var _jump_sound: AudioStreamPlayer3D = $JumpSound
var _configured_pressure := 0.0

func _ready() -> void:
	if water_enabled and _water.is_empty():
		var settings := get_node_or_null("/root/WaterSettings")
		if settings != null:
			_water = settings.water
	_cache_surface_weights()
	if not _water.is_empty():
		pressure_coefficient = float(_water.get("pressure", pressure_coefficient))
		if mesh != null:
			# The solver can publish its first points one tick after the scene is added.
			var spawn_bounds := global_transform * mesh.get_aabb()
			_in_water = spawn_bounds.position.y < float(_water.get("level", 0.0)) - WATER_ENTRY_DEPTH
	_configured_pressure = pressure_coefficient


func configure_water(settings: Dictionary) -> void:
	_water = settings
	water_enabled = not settings.is_empty()


func set_spawn_velocity(velocity: Vector3) -> void:
	_velocity = velocity
	_launch_pending = true


func body_velocity() -> Vector3:
	return _velocity

func _cache_surface_weights() -> void:
	if mesh == null:
		return
	var arrays := mesh.surface_get_arrays(0)
	var verts := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	_water_faces = indices
	_depths.resize(verts.size())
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
	if resist_folds:
		_cache_crawl_neighbors(arrays)
		_bend_impulses.resize(verts.size())
		_rest_diameter = pow(6.0 * _volume / PI, 1.0 / 3.0)
		_squeeze_room = 1.0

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
	var extent := 0.0
	for point in _points:
		extent = maxf(extent, (point - _center).dot(direction))
	return extent


func _physics_process(delta: float) -> void:
	var c := body_center()
	if not _initialized:
		_prev_center = c
		_initialized = true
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
	var dir := _movement_direction()
	var rolling := anchor_crawl_enabled and Input.is_action_pressed("roll")
	var crawl_held := Input.is_action_pressed("crawl")
	var diving := crawl_held and _can_dive(c)
	var squeezing := crawl_enabled and _on_ground and crawl_held and not rolling and not diving
	var under_roof := resist_folds and _under_low_roof()
	if _anchor_crawl.is_stepping() and (rolling or squeezing or not _on_ground
			or dir.is_zero_approx() or Input.is_action_just_pressed("jump")):
		release_crawl_anchors()
	var jumping := _handle_jump(vel.y, delta)
	squeezing = squeezing and not jumping
	if anchor_crawl_enabled or resist_folds:
		var crawling := (anchor_crawl_enabled and _on_ground and not rolling
				and not squeezing and not jumping and not dir.is_zero_approx())
		var pressure := minf(_configured_pressure, ANCHOR_CRAWL_PRESSURE_LIMIT) if crawling else _configured_pressure
		if resist_folds:
			_squeeze_room = _squeeze_clearance(dir) if squeezing and not under_roof else 1.0
			pressure = lerpf(minf(CONFINED_PRESSURE, pressure), pressure, _squeeze_room)
		if not is_equal_approx(pressure_coefficient, pressure):
			pressure_coefficient = move_toward(pressure_coefficient, pressure, PRESSURE_CHANGE_RATE * delta)
	if not anchor_crawl_enabled or rolling or squeezing or not _on_ground:
		_handle_movement(dir, vel, squeeze_speed if squeezing else target_speed, under_roof)
	if jumping or not _on_ground or rolling or diving:
		_crawl_blend = 0.0
	else:
		_crawl_blend = move_toward(_crawl_blend, float(squeezing and not under_roof), squeeze_blend_rate * delta)
	if _crawl_blend > 0.0:
		_handle_crawl(dir, vel, delta)
	elif anchor_crawl_enabled and _on_ground and not rolling and not jumping and not dir.is_zero_approx():
		_handle_anchor_crawl(dir, vel, delta)
	_absorb_rebound(vel, delta)
	if resist_folds:
		_resist_folds(delta)
	var confirm_contact := true
	if water_enabled and is_instance_valid(water_sampler):
		var at := Vector2(_center.x, _center.z)
		var water: Dictionary = water_sampler.sample(self, at, pow(3.0 * _volume / (4.0 * PI), 1.0 / 3.0))
		_water_lift = lerpf(_water_lift, water.height, 1.0 - exp(-delta * 18.0))
		_water_slope = _water_slope.lerp(water.slope, 1.0 - exp(-delta * 18.0))
		if "crest_preview" in water_sampler and water_sampler.crest_preview:
			var floating := preload("res://scripts/environment/crest_floating.gd")
			var island: bool = water_sampler.crest_preview.sample_name == "Island"
			var changed: bool = water.has("generation") and _water_generation != water.generation
			var acceleration := Vector3.ZERO
			if island:
				acceleration = water_skin.solve(self, water, float(_water.level), delta, changed)
			else:
				acceleration = floating.slime_acceleration(water_sampler.crest_preview.floating_box,
						water, _center, pow(3.0 * _volume / (4.0 * PI), 1.0 / 3.0), float(_water.level), vel)
			confirm_contact = water.status != "unavailable"
			if changed:
				_water_generation = water.generation
				_water_recovering = false
				_water_lift = water.height
				_in_water = water.valid and float(_water.level) + water.height - _lowest_point.y > WATER_ENTRY_DEPTH
				confirm_contact = false
			if water.status == "dry":
				_in_water = false
				confirm_contact = false
				_water_recovering = false
			if water.status == "unavailable" and not water.get("estimate", false):
				_water_recovering = true
			if _water_recovering:
				var recovered := _water_support.move_toward(acceleration, 120.0 * delta)
				_water_recovering = not confirm_contact or not recovered.is_equal_approx(acceleration)
				acceleration = recovered
			_water_support = acceleration
			water_force = acceleration * total_mass
			if diving and not acceleration.is_zero_approx() and (water.valid or water.get("estimate", false)):
				water_force.y -= (total_mass - _cargo_mass) * float(_water.dive_accel_mps2)
			if island:
				water_skin.apply(self, water_force, _water_recovering)
			else:
				for i in _points.size():
					apply_force(i, water_force / _points.size())
		else:
			var flow: Vector2 = water_sampler.current
			_apply_water_forces(vel - Vector3(flow.x, 0.0, flow.y), diving)
	else:
		_water_lift = 0.0
		_water_slope = Vector2.ZERO
		_apply_water_forces(vel, diving)
	if confirm_contact:
		_check_water_contact(vel)
	_prev_center = c

func _can_dive(center: Vector3) -> bool:
	var area: Rect2 = _water.get("dive_area", Rect2())
	return area.has_point(Vector2(center.x, center.z)) and center.y <= float(_water.get("level", 0.0))


func _submerged_fraction(level: float) -> float:
	# Integrate positive depth over each oriented triangle projected onto XZ.
	# The cut at the waterline has zero depth. Normalizing by the whole mesh
	# preserves displaced mass when the pressure solver temporarily compresses it.
	var plane := Vector3(_water_slope.x, -1, _water_slope.y)
	var low := INF
	var high := -INF
	for i in _points.size():
		var depth := level - _center.y + plane.dot(_points[i] - _center)
		_depths[i] = depth
		low = minf(low, depth)
		high = maxf(high, depth)
	if high <= 0.0 or low >= 0.0:
		return float(low >= 0.0)
	var wet := 0.0
	var whole := 0.0
	for i in range(0, _water_faces.size(), 3):
		var a := _water_faces[i]
		var b := _water_faces[i + 1]
		var c := _water_faces[i + 2]
		var area := (_points[b] - _points[a]).cross(_points[c] - _points[a]).y
		var sum := _depths[a] + _depths[b] + _depths[c]
		whole += area * sum
		var hi := maxf(_depths[a], maxf(_depths[b], _depths[c]))
		if hi <= 0.0:
			continue
		var lo := minf(_depths[a], minf(_depths[b], _depths[c]))
		if lo >= 0.0:
			wet += area * sum
			continue
		var mid := sum - hi - lo
		if mid <= 0.0:
			wet += area * hi * hi * hi / ((hi - lo) * (hi - mid))
		else:
			wet += area * (sum - lo * lo * lo / ((lo - hi) * (lo - mid)))
	return clampf(wet / whole, 0.0, 1.0) if absf(whole) > 0.000001 else 0.0


func _apply_water_forces(vel: Vector3, diving: bool) -> void:
	water_force = Vector3.ZERO
	if _water.is_empty() or _points.is_empty():
		return
	var level := float(_water.get("level", 0.0))
	var displaced_volume := _volume + _cargo_volume
	if displaced_volume <= 0.0 or _depths.size() != _points.size():
		return
	var radius := pow(3.0 * displaced_volume / (4.0 * PI), 1.0 / 3.0)
	# Courses and analytic water use the original calibrated flat-water model.
	var resolved := is_instance_valid(water_sampler)
	var fraction := _submerged_fraction(level + _water_lift) if resolved else clampf(
			(level - _center.y + radius) / (2.0 * radius), 0.0, 1.0)
	if fraction <= 0.0:
		return
	# Spread the net buoyancy evenly over every point.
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
	var water_density := (total_mass - _cargo_mass) / ratio
	var wet_mass := water_density * displaced_volume * fraction
	var buoyancy := GRAVITY * wet_mass * float(_water.get("buoyancy_gain", 1.0))
	var damp := float(_water.get("drag", 1.8)) * wet_mass
	# Additional form drag on the immersed frontal area at swimming speed.
	var lateral := Vector3(vel.x, 0, vel.z)
	var form_drag := Vector3.ZERO
	if resolved:
		form_drag = 0.5 * water_density * PI * radius * radius * fraction * 0.12 * lateral.length() * lateral
	var dive_force := (total_mass - _cargo_mass) * float(_water.dive_accel_mps2) if diving else 0.0
	water_force = Vector3.UP * (buoyancy - dive_force) - vel * damp - form_drag
	var bias := water_force / float(_points.size())
	for i in _points.size():
		apply_force(i, bias)

func buoyancy_density() -> float:
	if relative_density > 0.0:
		return relative_density
	return float(_water.get("density", 0.62))


func loaded_buoyancy_density() -> float:
	if _cargo_mass <= 0.0:
		return buoyancy_density()
	var water_density := (total_mass - _cargo_mass) / (buoyancy_density() * _volume)
	return total_mass / (water_density * (_volume + _cargo_volume))


func _check_water_contact(velocity: Vector3) -> void:
	if _water.is_empty() or _points.is_empty():
		return
	var level := float(_water.get("level", 0.0))
	# A small gap between the two thresholds keeps the deforming skin from retriggering.
	var depth := level + _water_lift - _lowest_point.y
	var at := Vector2(_lowest_point.x, _lowest_point.z)
	if water_skin and water_skin.area > 0.0:
		at = water_skin.footprint
	var in_water := depth > (WATER_EXIT_DEPTH if _in_water else WATER_ENTRY_DEPTH)
	if in_water == _in_water:
		return
	_in_water = in_water
	var crossing_speed := -velocity.y if in_water else velocity.y
	if crossing_speed > 0.8:
		water_surface_crossed.emit(at, velocity)

func _handle_landing(velocity: Vector3) -> void:
	if _was_on_ground or not _on_ground:
		return
	if charged_jump_enabled:
		if _fall_speed < MIN_IMPACT_SPEED:
			return
		# Dissipate incoming motion when the mesh reaches the support.
		var normal: Vector3 = _ground_hit.normal
		var contact_speed := clampf(-velocity.dot(normal), 0.0, _fall_speed)
		var absorbed_speed := contact_speed * LANDING_IMPACT_DAMPING
		absorbed_speed *= 1.0 - maxf(landing_restitution, _cargo_restitution)
		apply_central_impulse(normal * absorbed_speed * total_mass)
	_impact_speed = _fall_speed
	_absorb_left = landing_absorb_time
	if _fall_speed > 1.0:
		_squish_sound.volume_db = linear_to_db(clampf(_fall_speed / 6.0, 0.25, 1.0))
		_squish_sound.play()
	landed.emit(_fall_speed)

func _absorb_rebound(vel: Vector3, delta: float) -> void:
	if _absorb_left <= 0.0 or landing_absorb_time <= 0.0:
		return
	_absorb_left = maxf(_absorb_left - delta, 0.0)
	var restitution := maxf(landing_restitution, _cargo_restitution)
	var max_rise := _impact_speed * restitution
	if charged_jump_enabled:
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
	var support_y := _lowest_point.y - ground_contact_margin if charged_jump_enabled else c.y - 0.65
	var query := PhysicsRayQueryParameters3D.create(
		c, Vector3(c.x, support_y, c.z), collision_mask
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

func _handle_jump(vertical_speed: float, delta: float) -> bool:
	if not charged_jump_enabled:
		if not _on_ground or not Input.is_action_just_pressed("jump"):
			return false
		_absorb_left = 0.0
		# Keep launch energy available under load. Cargo still lowers takeoff speed.
		var load_scale := sqrt(total_mass / (total_mass - _cargo_mass))
		apply_central_impulse(Vector3.UP * jump_impulse * load_scale)
		_jump_sound.play()
		return true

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
