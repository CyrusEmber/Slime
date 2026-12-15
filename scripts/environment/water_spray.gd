extends RefCounted

## Transient crown sheets and ballistic droplets. All droplets share one mesh.
const Crown := preload("res://scripts/environment/water_crown.gd")
const SpinFan := preload("res://scripts/environment/water_spin.gd")
const MAX_DROPS := 128
const GRAVITY := 9.81
const MAX_AGE := 0.55
const LARGE_RELEASE := 0.098
const SMALL_RELEASE := 0.145
const WASH_RELEASE := 0.208
const EXIT_RELEASE := 0.065
const SHEET_WATER_PARAMETERS := [
	&"bed_height", &"height_field", &"water_extent", &"water_level", &"tint",
	&"wave_band", &"wave_shape", &"ocean_waves", &"displacements", &"map_scales",
]
const SHEET_WATER_FRAME_PARAMETERS := [&"water_phase", &"ripple_enabled", &"ripple_rect"]
const ISLAND_PARAMETERS := [&"crest_center", &"crest_base_scale", &"crest_mesh_alpha", &"crest_last_pair",
		&"crest_displacement", &"crest_coverage", &"crest_domain_extent", &"crest_shore"]
var boundary: Callable
var impacts := []
var next_probe := 0

class Drop:
	var position: Vector3
	var velocity: Vector3
	var diameter: float
	var age := 0.0
	var near_body := false
	var from_bow := false
	var from_spin := false
	var bubble := false
	var probe := -1
	var surface_y := NAN

	func _init(at: Vector3, motion: Vector3, size: float, washed: bool = false) -> void:
		position = at
		velocity = motion
		diameter = size
		near_body = washed


var _drops: Array[Drop] = []
var _crowns: Array[Crown] = []
var _bow: Crown
var _fold_phase := 0.0
var crest := PackedFloat32Array()
var returns := PackedVector4Array()
var _released_bows: Array[Crown] = []
var _fans: Array[SpinFan] = []
var _spin_rng := RandomNumberGenerator.new()
var _travel_to_fan := 0.08
var _spin_angle := 0.0
var _rising_bank := Vector2.ZERO
var _peel_next := false
var _rng := RandomNumberGenerator.new()
var _mesh: MultiMesh
var _crown_mesh: MeshInstance3D
var _surface: ShaderMaterial
var _sheet: ShaderMaterial
var _level := 0.0
var _geometry_dirty := true


func _init() -> void:
	_rng.seed = 6379
	_spin_rng.seed = 4203


func bind(parent: Node, surface: ShaderMaterial) -> void:
	_geometry_dirty = true
	var droplet := SphereMesh.new()
	droplet.radial_segments = 12
	droplet.rings = 6
	var water := ShaderMaterial.new()
	water.shader = preload("res://assets/shaders/environment/splash_drop.gdshader")
	water.render_priority = 2
	droplet.material = water

	_mesh = MultiMesh.new()
	_mesh.transform_format = MultiMesh.TRANSFORM_3D
	_mesh.mesh = droplet
	_mesh.instance_count = MAX_DROPS
	_mesh.visible_instance_count = 0
	var batch := MultiMeshInstance3D.new()
	batch.name = "SplashDroplets"
	batch.multimesh = _mesh
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(batch)

	_surface = surface
	_sheet = ShaderMaterial.new()
	_sheet.shader = preload("res://assets/shaders/environment/splash_sheet.gdshader")
	_sheet.set_shader_parameter("island_sheet", boundary.is_valid())
	for parameter in SHEET_WATER_PARAMETERS:
		var value: Variant = _surface.get_shader_parameter(parameter)
		if value != null:
			_sheet.set_shader_parameter(parameter, value)
	_sheet.render_priority = 1
	_crown_mesh = MeshInstance3D.new()
	_crown_mesh.name = "SplashCrown"
	_crown_mesh.material_override = _sheet
	_crown_mesh.extra_cull_margin = 0.12
	_crown_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(_crown_mesh)


func crossing(
		at: Vector2, radius: float, speed: float, motion: Vector2,
		level: float, leaving: bool) -> void:
	_geometry_dirty = true
	_level = level
	_bow = null
	_crowns.append(Crown.new(at, radius, speed, motion, level, leaving))


func _release(crown: Crown, large: bool) -> void:
	var strength := crown.strength
	var count := roundi(lerpf(2.0, 6.0, strength) if large else lerpf(10.0, 22.0, strength))
	if not large:
		count -= crown.lip_threads.size() / 2
	var size_range := Vector2(0.041, 0.063) if large else Vector2(0.016, 0.028)
	var lift_range := Vector2(0.48, 0.90) if large else Vector2(0.28, 0.69)
	for i in count:
		if _drops.size() >= MAX_DROPS:
			break
		var lobe := floori(float(i * Crown.LOBES) / count)
		var side := _rng.randf_range(-0.2, 0.2) if large else _rng.randf_range(-0.55, 0.55)
		# Fine spray peels off in small groups around the longer lip folds.
		var clustered := not large and i % 3 != 2
		if clustered:
			@warning_ignore("integer_division")
			lobe = (i / 3 * 3 + 1) % Crown.LOBES
			side *= 0.52
		if crown.entry_exposure(crown.direction(lobe, side)) < 0.25:
			lobe = (lobe + Crown.LOBES / 2) % Crown.LOBES
		var direction := crown.direction(lobe, side)
		var start := crown.point(lobe, side, 1.0)
		var outward := _rng.randf_range(0.63, 1.23) * (0.75 + strength * 0.52)
		outward *= 0.68 if clustered else 1.0
		var motion := direction * outward + crown.bias * 0.85
		var lift := _rng.randf_range(lift_range.x, lift_range.y) * (0.80 + strength * 0.21)
		lift *= 1.0 - 0.46 * maxf(0.0, direction.dot(crown.bias))
		var velocity := Vector3(motion.x, lift, motion.y)
		_drops.append(Drop.new(start, velocity, _rng.randf_range(size_range.x, size_range.y)))


func _release_thread(crown: Crown, thread: Crown.LipThread) -> void:
	if _drops.size() >= MAX_DROPS:
		return
	var start := crown.thread_point(thread, 1.0)
	if start.y <= crown.level:
		return
	var outward := crown.direction(thread.lobe, thread.side)
	var motion := outward * _rng.randf_range(0.36, 0.66) + crown.bias * 0.78
	var lift := lerpf(0.36, 0.15, thread.lean) - 0.32 * maxf(0.0, outward.dot(crown.bias))
	var velocity := Vector3(motion.x, lift, motion.y)
	var bead := thread.bead_radius(crown.age)
	_drops.append(Drop.new(start, velocity, bead))
	if thread.satellite and _drops.size() < MAX_DROPS:
		var side := Vector3(-outward.y, 0.0, outward.x) * signf(thread.side)
		var at := crown.thread_point(thread, 0.64)
		var satellite := thread.satellite_radius(crown.age)
		_drops.append(Drop.new(at, velocity * 0.72 + side * 0.24, satellite))
		if thread.double_bead and _drops.size() < MAX_DROPS:
			var lower := crown.thread_point(thread, 0.40)
			_drops.append(Drop.new(lower, velocity * 0.34 + side * 0.26, satellite * 0.62))


func _release_wash(crown: Crown) -> void:
	var strength := crown.strength
	var count := roundi(lerpf(5.0, 9.0, strength))
	for i in count:
		if _drops.size() >= MAX_DROPS:
			break
		var angle := TAU * i / count + _rng.randf_range(-0.22, 0.22) + 0.29
		var outward := Vector2.from_angle(angle)
		var start := crown.center + outward * crown.radius * _rng.randf_range(0.92, 1.44)
		var motion := outward * _rng.randf_range(0.20, 0.52) * (0.82 + strength * 0.35)
		motion += crown.bias * _rng.randf_range(0.12, 0.34)
		var lift := _rng.randf_range(0.11, 0.26)
		var size := _rng.randf_range(0.019, 0.032)
		if i == 0:
			size = lerpf(0.027, 0.041, strength)
		_drops.append(Drop.new(
				Vector3(start.x, _level + 0.014, start.y),
				Vector3(motion.x, lift, motion.y), size, true))
		if i % 2 == 0 and _drops.size() < MAX_DROPS:
			var micro := _rng.randf_range(0.011, 0.019)
			var cluster := crown.center + outward * crown.radius * _rng.randf_range(0.94, 1.50)
			_drops.append(Drop.new(
					Vector3(cluster.x, _level + 0.018, cluster.y),
					Vector3(motion.x * 1.24, lift * 1.40, motion.y * 1.24), micro, true))
	for i in 3:
		if _drops.size() >= MAX_DROPS:
			break
		var churn_angle := _rng.randf_range(0.0, TAU)
		var churn := crown.center + (Vector2.from_angle(churn_angle)
				* crown.radius * _rng.randf_range(0.94, 1.28))
		_drops.append(Drop.new(
				Vector3(churn.x, _level + 0.010, churn.y),
				Vector3(_rng.randf_range(-0.16, 0.16), _rng.randf_range(0.10, 0.24),
						_rng.randf_range(-0.16, 0.16)),
				_rng.randf_range(0.010, 0.017), true))


func _release_exit(crown: Crown) -> void:
	for i in 5:
		if _drops.size() >= MAX_DROPS:
			break
		var angle := TAU * i / 5.0 + 0.22
		if crown.bias.length_squared() > 0.0064:
			angle = (-crown.bias).angle() + lerpf(-1.25, 1.25, i / 4.0)
		var lobe := posmod(roundi(angle * Crown.LOBES / TAU), Crown.LOBES)
		var at := crown.point(lobe, _rng.randf_range(-0.25, 0.25), 1.0)
		var outward := Vector2.from_angle(angle) * _rng.randf_range(0.51, 0.90)
		var motion := Vector3(outward.x, _rng.randf_range(0.58, 1.02), outward.y)
		_drops.append(Drop.new(at, motion, _rng.randf_range(0.025, 0.047)))


func clear_push() -> void:
	_geometry_dirty = true
	_bow = null
	_fold_phase = 0.0
	_fans.clear()
	_travel_to_fan = 0.08
	_spin_angle = 0.0
	_rising_bank = Vector2.ZERO
	crest.clear()
	_released_bows.clear()


func update_push(
		delta: float, at: Vector2, radius: float, motion: Vector2, level: float,
		spray_scale := 1.0) -> Crown:
	_geometry_dirty = true
	# Keep the waterline moving with the body even as the lip loses lift.
	var speed := motion.length() * spray_scale
	var drive := smoothstep(0.42, 2.45, speed) if _crowns.is_empty() else 0.0
	var heading := motion.normalized()
	var released: Crown
	if _bow != null and _bow.strength > 0.15:
		var alignment := heading.dot(_bow.bias)
		var unloaded := drive * maxf(0.0, alignment) < 0.56 * _bow.strength
		# A crest can run out of support on a bend even if every individual
		# heading change is small. A sustained fast push also overturns it.
		var crossed := alignment < 0.92 or at.distance_to(_bow.center) > 0.68 * _bow.radius
		if unloaded or crossed or _bow.break_distance >= 1.95 * _bow.radius:
			released = _bow
			released.release_push()
			# Carry the passage of water through the contact into the next
			# fold. Successive crests need not break on the same shoulder.
			_fold_phase = fposmod(_fold_phase + released.break_distance * 3.0, TAU)
			for jet in released.jets:
				if jet.diameter >= 0.012:
					_release_jet(jet)
			released.jets.clear()
			_released_bows.append(released)
			_bow = null
	if _bow == null:
		if drive < 0.01:
			return released
		_bow = Crown.new(at, radius, 0.0, motion, level, false, true)
		_bow.bias = heading
		_bow.fold_phase = _fold_phase
		_bow.front_velocity = motion
	_bow.strength = move_toward(_bow.strength, drive, 3.6 * delta)
	if drive > 0.0:
		_bow.feed_front(at, radius, motion, delta, spray_scale)
	var measured := crest if _bow.age > 0.05 else PackedFloat32Array()
	var steps := maxi(1, ceili(delta * 60.0))
	_bow.rim.load_water(_bow, measured, speed, heading.angle_to(_bow.bias))
	for i in steps:
		_bow.rim.advance(delta / steps, _bow.radius)
	if not measured.is_empty() and _bow.strength > 0.45 and _bow.rim.pinch >= 0:
		_shed_rim(motion, _bow.rim.pinch)
	if _bow.strength <= 0.001:
		_bow = null
	return released


func _shed_rim(motion: Vector2, i: int) -> void:
	var rim := _bow.rim
	if _drops.size() >= MAX_DROPS or rim.positions[i].y <= 0.08:
		return
	_level = _bow.level
	var outward := _bow.bias.rotated(i * Crown.Rim.SPACING - Crown.Rim.HALF_ARC)
	var start := _bow.bow_point(outward, 1.0)
	var v := rim.velocities[i].limit_length(1.6)
	var drift := motion * 0.78 + outward * (0.68 + v.x) + outward.orthogonal() * v.z
	var launch := Vector3(drift.x, 0.92 + maxf(0.0, v.y), drift.y)
	var bead := Drop.new(start, launch, clampf(rim.positions[i].y * 0.10, 0.013, 0.032))
	bead.from_bow = true
	_drops.append(bead)
	rim.velocities[i] -= Vector3(0.18, 0.32, 0.0)


func _spray_fine_drops(jet: Crown.BowJet) -> void:
	# A few small drops strip off each rising jet before the heavier end
	# breaks away. Spread follows the local jet rather than the steering input.
	_level = _bow.level
	var speed := sqrt(2.0 * GRAVITY * maxf(0.0, jet.root.y - _level))
	var radial := Vector2(jet.span.x, jet.span.z).normalized()
	for i in (5 if speed > 2.25 else 3):
		if _drops.size() >= MAX_DROPS:
			break
		var scatter := radial.rotated(_rng.randf_range(-0.74, 0.74))
		var drift := _bow.front_velocity * 0.50 + scatter * speed * _rng.randf_range(0.26, 0.66)
		var launch := Vector3(drift.x, speed * _rng.randf_range(0.46, 0.88), drift.y)
		var drop := Drop.new(jet.point(0.7), launch, _rng.randf_range(0.011, 0.028))
		drop.from_bow = true
		_drops.append(drop)


func _release_jet(jet: Crown.BowJet) -> void:
	if _drops.size() >= MAX_DROPS or jet.diameter < 0.004:
		return
	_level = _bow.level
	var head := maxf(0.0, jet.root.y - _level)
	var tangent := (jet.span - jet.curve).normalized()
	var carry := Vector3(_bow.front_velocity.x, 0.0, _bow.front_velocity.y)
	var launch := carry * 0.48 + tangent * sqrt(2.0 * GRAVITY * head) * 0.63
	var bead := Drop.new(jet.point(1.0), launch, jet.diameter)
	bead.from_bow = true
	_drops.append(bead)
	if jet.diameter > 0.027 and _drops.size() < MAX_DROPS:
		var satellite := Drop.new(jet.point(0.57), launch * 0.71 + Vector3.UP * 0.57, jet.diameter * 0.38)
		satellite.from_bow = true
		_drops.append(satellite)


func sides(at: Vector2, radius: float, motion: Vector2, level: float) -> void:
	# Only the initial contact uses a burst. Developed jets shed independently.
	if _bow != null and not _bow.jets.is_empty():
		return
	_geometry_dirty = true
	_level = level
	var forward := motion.normalized()
	for sign_value: float in [-1.0, 1.0]:
		for i in 3:
			if _drops.size() >= MAX_DROPS:
				return
			var outward := forward.rotated(sign_value * _rng.randf_range(0.22, 1.20))
			var root := at + radius * outward
			var start := Vector3(root.x, level + 0.018, root.y)
			if _bow != null:
				var angle := _bow.shoulder_angle(sign_value) + sign_value * i * 0.11
				if i == 2:
					angle = _bow.wing_angle(sign_value)
				outward = _bow.bias.rotated(angle)
				start = _bow.bow_point(outward, 1.0)
				start.y = maxf(start.y, level + 0.018)
			var velocity := outward * _rng.randf_range(0.62, 1.32) + motion * (0.62 if i == 0 else 0.24)
			var size := radius * 0.10 if i == 0 else _rng.randf_range(0.018, 0.031)
			_drops.append(Drop.new(start, Vector3(velocity.x, _rng.randf_range(0.8, 1.84), velocity.y),
					size))
			_drops.back().from_bow = true


func _spray_landing(sheet: Crown, point: Vector3, direction: Vector2, fall: float) -> void:
	# Only a falling sheet can splash back. Individual beads return their
	# momentum to the field without recursively emitting more droplets.
	var load_factor := sheet.launch_strength * smoothstep(1.0, 3.0, fall)
	var count := roundi(7.0 * load_factor)
	_level = sheet.level
	var carry := sheet.bias * sheet.carry_speed
	for i in count:
		if _drops.size() >= MAX_DROPS:
			break
		var fan := direction.rotated(_rng.randf_range(-1.28, 1.28))
		var drift := carry + fan * fall * _rng.randf_range(0.15, 0.53)
		var launch := Vector3(drift.x, fall * _rng.randf_range(0.29, 0.62), drift.y)
		var size := _rng.randf_range(0.012, 0.034) * sqrt(load_factor)
		var drop := Drop.new(Vector3(point.x, sheet.level, point.z), launch, size)
		drop.from_bow = true
		_drops.append(drop)


func spin_water(
		delta: float, at: Vector2, radius: float, motion: Vector2, spin: Vector3, level: float) -> void:
	# spin is angular velocity times the contact radius, in m/s. Rolling
	# lifts one bank. Yaw sweeps successive launch sites around the rim.
	var speed := minf(3.4, spin.length())
	var feed := speed * smoothstep(0.42, 1.16, speed)
	var up_bank := Vector2(spin.z, -spin.x)
	var rolling := up_bank.length() > absf(spin.y) and feed > 0.0
	if rolling and up_bank.dot(_rising_bank) <= 0.0:
		_peel_next = false
		_travel_to_fan = 0.055
	_rising_bank = up_bank.normalized() if rolling else Vector2.ZERO
	if feed <= 0.0:
		_travel_to_fan = 0.08
		return
	_travel_to_fan -= feed * delta
	if _travel_to_fan > 0.0:
		return
	_geometry_dirty = true
	_level = level
	if rolling:
		_roll_splash(at, radius, motion, spin, minf(3.4, up_bank.length()))
		return
	_travel_to_fan += _spin_rng.randf_range(0.19, 0.31)
	_spin_angle = wrapf(_spin_angle - signf(spin.y) * _spin_rng.randf_range(1.55, 2.45), -PI, PI)
	var normal := Vector2.from_angle(_spin_angle)
	if motion.length() > 0.55:
		# Keep the rotating fans outside the forward bow. Alternate banks
		# according to the advancing phase of the skin.
		var side := 1.0 if normal.y >= 0.0 else -1.0
		normal = motion.normalized().rotated(side * _spin_rng.randf_range(1.65, 2.69))
	var fan := SpinFan.new()
	fan.center = at
	fan.radius = radius + 0.026 + 0.035 * smoothstep(0.6, 2.2, up_bank.length())
	fan.level = level
	fan.normal = normal
	fan.carry = motion * 0.74
	fan.swirl = clampf(spin.y, -3.4, 3.4) * 0.64
	fan.lift = clampf(0.60 + 0.61 * speed + 0.12 * up_bank.dot(normal), 0.65, 2.45)
	fan.phase = _spin_rng.randf_range(0.0, TAU)
	_fans.append(fan)


func _roll_splash(at: Vector2, radius: float, motion: Vector2, spin: Vector3, speed: float) -> void:
	# Start with the descending side. The opposite sheet needs some more
	# travel to draw water up the skin before its free edge can break away.
	var fan := SpinFan.new()
	fan.kind = SpinFan.Kind.PEEL if _peel_next else SpinFan.Kind.IMPACT
	var bank := _rising_bank if _peel_next else -_rising_bank
	var angle := _spin_rng.randf_range(-0.62, 0.62)
	# The bow occupies the forward arc. Spread a forward stroke around
	# the shoulders and let a rear stroke escape the closing wake.
	var overlap := smoothstep(0.45, 1.5, motion.dot(bank))
	angle += signf(angle) * overlap * (0.80 - 0.32 * absf(angle))
	fan.normal = bank.rotated(angle)
	fan.center = at
	fan.radius = radius + 0.055
	fan.level = _level
	fan.carry = motion * (0.87 if _peel_next else 0.58)
	fan.swirl = clampf(spin.y, -3.4, 3.4) * 0.64
	fan.phase = _spin_rng.randf_range(0.0, TAU)
	if _peel_next:
		fan.lift = minf(2.58, 0.78 + 0.75 * speed)
		_travel_to_fan += radius * _spin_rng.randf_range(0.54, 0.81)
	else:
		fan.lift = minf(1.93, 0.64 + 0.54 * speed)
		_travel_to_fan += radius * _spin_rng.randf_range(0.34, 0.55)
	_peel_next = not _peel_next
	_fans.append(fan)


func _advance_spin(delta: float) -> void:
	for i in range(_fans.size() - 1, -1, -1):
		var fan := _fans[i]
		if fan.age == 0.0 and returns.size() < 4:
			var site := fan.lip(0.0)
			var kick := fan.launch(0.0) * 8.0
			returns.append(Vector4(site.x, site.z, kick.x, kick.z))
		fan.age += delta
		if fan.age >= fan.lifetime():
			_fans.remove_at(i)
		elif not fan.sprayed and fan.age >= (0.34 if fan.kind == SpinFan.Kind.PEEL else 0.16) * fan.lifetime():
			fan.sprayed = true
			var impact := fan.kind == SpinFan.Kind.IMPACT
			for j in roundi((4.9 if impact else 2.7) * fan.lift):
				# Leave room in the shared batch for the bow and its end beads.
				if _drops.size() >= MAX_DROPS - 24:
					break
				var u := _spin_rng.randf_range(-0.53, 0.53)
				var v := fan.launch(u)
				if fan.kind == SpinFan.Kind.PEEL:
					v.y -= GRAVITY * fan.age
				elif impact:
					v += Vector3.UP * _spin_rng.randf_range(0.08, 0.53)
				v.y *= _spin_rng.randf_range(0.70, 1.20)
				v *= _spin_rng.randf_range(0.74, 1.15)
				var bead := Drop.new(fan.lip(u), v, _spin_rng.randf_range(0.013, 0.037))
				bead.from_spin = true
				_drops.append(bead)


func advance(delta: float) -> void:
	_geometry_dirty = true
	for i in range(_released_bows.size() - 1, -1, -1):
		var sheet := _released_bows[i]
		sheet.drift_push(delta)
		for j in range(sheet.rim.falling_tips.size() - 1, -1, -1):
			var tip := sheet.rim.falling_tips[j]
			if sheet.rim.positions[tip].y > 0.024:
				continue
			sheet.rim.falling_tips.remove_at(j)
			var dir := sheet.bias.rotated(tip * Crown.Rim.SPACING - Crown.Rim.HALF_ARC)
			var point := sheet.bow_point(dir, 1.0)
			var fall := maxf(0.0, -sheet.rim.velocities[tip].y)
			var impulse := dir * (sheet.spread_speed + 1.5 * fall) + sheet.bias * sheet.carry_speed
			impulse *= 2.6 * sheet.launch_strength
			returns.append(Vector4(point.x, point.z, impulse.x, impulse.y))
			_spray_landing(sheet, point, dir, fall)
		if sheet.rim.landed() or sheet.strength < 0.025:
			_released_bows.remove_at(i)
	if _bow != null:
		_bow.age += delta
		for jet in _bow.jets:
			if jet.fill >= 1.0:
				_release_jet(jet)
				jet.fill = 0.0
				jet.sprayed = false
		_bow.update_jets(delta)
		for jet in _bow.jets:
			if not jet.sprayed and jet.fill > 0.19 and jet.root.y > _bow.level + 0.16:
				_spray_fine_drops(jet)
				jet.sprayed = true
	var existing := _drops.size()
	_advance_spin(delta)
	# Spin drops are already on the new lip. Integrate them from next tick.
	for i in range(existing - 1, -1, -1):
		var drop := _drops[i]
		drop.age += delta
		if boundary.is_valid():
			if _advance_island(drop, delta):
				_drops.remove_at(i)
			continue
		drop.position += drop.velocity * delta - Vector3.UP * (0.5 * GRAVITY * delta * delta)
		drop.velocity.y -= GRAVITY * delta
		# Spray from a tall bow may still be airborne at the entry mist cutoff.
		var returns_to_lake := drop.from_bow or drop.from_spin
		if drop.position.y <= _level or (not returns_to_lake and drop.age >= MAX_AGE):
			if returns_to_lake and drop.position.y <= _level and returns.size() < 4:
				var impulse := Vector2(drop.velocity.x, drop.velocity.z) * drop.diameter * 90.0
				returns.append(Vector4(drop.position.x, drop.position.z, impulse.x, impulse.y))
			_drops.remove_at(i)
	for i in range(_crowns.size() - 1, -1, -1):
		var crown := _crowns[i]
		var before := crown.age
		crown.age += delta
		if crown.leaving:
			if before < EXIT_RELEASE and crown.age >= EXIT_RELEASE:
				_release_exit(crown)
		else:
			if before < LARGE_RELEASE and crown.age >= LARGE_RELEASE:
				_release(crown, true)
			if before < SMALL_RELEASE and crown.age >= SMALL_RELEASE:
				_release(crown, false)
			if before < WASH_RELEASE and crown.age >= WASH_RELEASE:
				_release_wash(crown)
			for thread in crown.lip_threads:
				if before < thread.release_age and crown.age >= thread.release_age:
					_release_thread(crown, thread)
		if crown.age >= crown.lifetime:
			_crowns.remove_at(i)


func _advance_island(drop: Drop, delta: float) -> bool:
	if drop.probe < 0:
		drop.probe = next_probe
		next_probe += 1
	var surface: Dictionary = boundary.call(drop.position, drop.probe)
	var valid := not surface.is_empty()
	if valid:
		if not surface.wet:
			return true
		drop.surface_y = surface.height
		if drop.bubble:
			drop.velocity = surface.flow + Vector3.UP * sqrt(GRAVITY * drop.diameter)
	var before := drop.position
	drop.position += drop.velocity * delta
	if drop.bubble:
		return drop.age >= 2.0 or (valid and drop.position.y >= drop.surface_y)
	drop.position.y -= 0.5 * GRAVITY * delta * delta
	drop.velocity.y -= GRAVITY * delta
	if valid and drop.position.y <= drop.surface_y:
		if drop.diameter >= 0.04 and drop.velocity.y < 0.0:
			var t := clampf((before.y - drop.surface_y) / maxf(0.000001, before.y - drop.position.y), 0, 1)
			var hit := before.lerp(drop.position, t)
			hit.y = drop.surface_y
			impacts.append({"position": hit, "velocity": drop.velocity, "radius": drop.diameter,
					"query_id": surface.key, "secondary": true, "_Weight": drop.diameter, "_BoostLargeWaves": true})
		return true
	return drop.age >= MAX_AGE


func entrain(at: Vector2, radius: float, height: float, flow: Vector3) -> void:
	for i in 8:
		if _drops.size() >= MAX_DROPS:
			break
		var point := at + radius * Vector2.from_angle(TAU * i / 8.0)
		var depth := _rng.randf_range(0.12, 0.52) * radius
		var bubble := Drop.new(Vector3(point.x, height - depth, point.y), flow, _rng.randf_range(0.014, 0.032))
		bubble.bubble = true
		bubble.surface_y = height
		_drops.append(bubble)
	_geometry_dirty = true


func break_crest(at: Vector3, velocity: Vector3) -> void:
	if _drops.size() >= MAX_DROPS - 24:
		return
	_drops.append(Drop.new(at, velocity, 0.018))
	_geometry_dirty = true


func draw() -> void:
	if _mesh == null:
		return
	# Water can move between physics steps even when the spray geometry is unchanged.
	if _geometry_dirty:
		_draw_crowns()
	if _crown_mesh.mesh != null:
		for parameter in (ISLAND_PARAMETERS if boundary.is_valid() else SHEET_WATER_FRAME_PARAMETERS):
			var value: Variant = _surface.get_shader_parameter(parameter)
			if value != null:
				_sheet.set_shader_parameter(parameter, value)
	if not _geometry_dirty:
		return
	_geometry_dirty = false
	for i in _drops.size():
		var drop := _drops[i]
		var height := drop.surface_y if is_finite(drop.surface_y) else _level
		var distance := drop.position.y - height
		var size := drop.diameter * smoothstep(0.0, 0.055, -distance if drop.bubble else distance)
		var direction := drop.velocity.normalized()
		var stretch := size * (1.25 + 0.65 * clampf(drop.velocity.length() / 2.0, 0.0, 1.0))
		var shape := _drop_basis(direction, size, stretch)
		if drop.bubble:
			shape = Basis.from_scale(Vector3.ONE * size)
		_mesh.set_instance_transform(i, Transform3D(shape, drop.position))
	var drawn := _drops.size()
	if _bow != null:
		for jet in _bow.jets:
			if drawn >= MAX_DROPS:
				break
			if jet.diameter < 0.004:
				continue
			var axis := (jet.span - jet.curve).normalized()
			var shape := _drop_basis(axis, jet.diameter, jet.diameter * 1.18)
			_mesh.set_instance_transform(drawn, Transform3D(shape, jet.point(1.0)))
			drawn += 1
	for crown in _crowns:
		for thread in crown.lip_threads:
			if drawn >= MAX_DROPS:
				break
			if thread.attached(crown.age):
				var size := thread.bead_radius(crown.age)
				var center := crown.thread_point(thread, 1.0)
				var axis := (center - crown.thread_point(thread, 0.68)).normalized()
				var shape := _drop_basis(axis, size, size * lerpf(0.70, 1.47, thread.extension(crown.age)))
				_mesh.set_instance_transform(drawn, Transform3D(shape, center))
				drawn += 1
				if thread.satellite and drawn < MAX_DROPS:
					var bead := thread.satellite_radius(crown.age)
					var at := crown.thread_point(thread, 0.64)
					_mesh.set_instance_transform(drawn, Transform3D(Basis.from_scale(
							Vector3(bead, bead * 1.1, bead)), at))
					drawn += 1
					if thread.double_bead and drawn < MAX_DROPS:
						var lower := bead * 0.62
						_mesh.set_instance_transform(drawn, Transform3D(Basis.from_scale(
								Vector3(lower, lower, lower)),
								crown.thread_point(thread, 0.40)))
						drawn += 1
	_mesh.visible_instance_count = drawn


func _drop_basis(direction: Vector3, width: float, length_m: float) -> Basis:
	var axis := Vector3.FORWARD if absf(direction.y) > 0.9 else Vector3.UP
	var right := direction.cross(axis).normalized()
	return Basis(right * width, direction * length_m, right.cross(direction) * width)


func _draw_crowns() -> void:
	if _crowns.is_empty() and _bow == null and _released_bows.is_empty() and _fans.is_empty():
		_crown_mesh.mesh = null
		return
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var bases := PackedVector2Array()
	for crown in _crowns:
		crown.append_mesh(vertices, normals, colors, uvs, indices)
		if boundary.is_valid():
			for i in range(bases.size(), vertices.size()):
				bases.append(Vector2(crown.level, 0))
	for sheet in _released_bows:
		sheet.append_mesh(vertices, normals, colors, uvs, indices)
	for fan in _fans:
		fan.append_mesh(vertices, normals, colors, uvs, indices)
	if _bow != null:
		_bow.append_mesh(vertices, normals, colors, uvs, indices)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	if not bases.is_empty() and bases.size() == vertices.size():
		arrays[Mesh.ARRAY_TEX_UV2] = bases
	arrays[Mesh.ARRAY_INDEX] = indices
	var sheet := ArrayMesh.new()
	sheet.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_crown_mesh.mesh = sheet


func active_count() -> int:
	return _drops.size()
