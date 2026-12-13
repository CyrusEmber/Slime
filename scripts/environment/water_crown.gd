extends RefCounted

## The crown and draining sheet share their silhouette with the drop launch points.
const LIFETIME := 0.31
const EXIT_LIFETIME := 0.29
const LOBES := 8
const ARC_STEPS := 12
const RISE_STEPS := 8
const NECK_SEGMENTS := 8
const NECK_ROWS := 6
const Rim := preload("res://scripts/environment/water_rim.gd")

# Only the regular mesh samples have fixed angles. Off-grid contact and
# droplet queries still evaluate their exact rise.
static var _rise_sines := PackedFloat64Array()
static var _ring_cosines := PackedFloat64Array()
static var _ring_sines := PackedFloat64Array()


static func _static_init() -> void:
	for row in RISE_STEPS + 1:
		var rise := float(row) / RISE_STEPS
		_rise_sines.append(sin(PI * rise))
	for col in NECK_SEGMENTS:
		var angle := TAU * col / NECK_SEGMENTS
		_ring_cosines.append(cos(angle))
		_ring_sines.append(sin(angle))


class BowJet:
	var fill := 0.0
	var sprayed := false
	var root: Vector3
	var span: Vector3
	var curve: Vector3
	var diameter: float

	func point(t: float) -> Vector3:
		return root + span * t + curve * (t * (1.0 - t))


class LipThread:
	var lobe: int
	var side: float
	var pool_age: float
	var release_age: float
	var length_m: float
	var diameter: float
	var lean: float
	var satellite: bool
	var double_bead: bool

	func _init(index: int, count: int, body_radius: float) -> void:
		lobe = floori(float(index) * LOBES / count)
		side = break_side(lobe) + 0.14 * sin(index * 2.39 + 0.45)
		release_age = tongue_release_age(lobe) + 0.010 * side
		pool_age = release_age - lerpf(0.086, 0.120, fposmod(index * 0.318 + 0.6, 1.0))
		length_m = body_radius * lerpf(0.180, 0.400, fposmod(index * 0.414 + 0.52, 1.0))
		diameter = body_radius * lerpf(0.072, 0.126, fposmod(index * 0.732 + 0.2, 1.0))
		lean = 0.33 + 0.25 * sin(index * 2.13 + 0.68)
		satellite = true
		double_bead = index % 3 == 0

	static func tongue_release_age(sector: int) -> float:
		return 0.144 + 0.058 * fposmod(sector * 0.618 + 0.07, 1.0)

	static func break_side(sector: int) -> float:
		return 0.21 * sin(2.39 * sector)

	func bead_growth(age: float) -> float:
		return smoothstep(pool_age, pool_age + 0.031, age)

	func extension(age: float) -> float:
		return smoothstep(pool_age + 0.010, release_age - 0.008, age)

	func pinch(age: float) -> float:
		return smoothstep(release_age - 0.024, release_age, age)

	func attached(age: float) -> bool:
		return age < release_age and bead_growth(age) > 0.10

	func recoil(age: float) -> float:
		return 1.0 - smoothstep(release_age, release_age + 0.036, age)

	func bead_radius(age: float) -> float:
		return diameter * 0.52 * bead_growth(age) * lerpf(0.54, 1.0, extension(age))

	func satellite_radius(age: float) -> float:
		return diameter * 0.26 * bead_growth(age) * lerpf(0.46, 1.0, extension(age))

var center: Vector2
var radius: float
var level: float
var strength: float
var bias: Vector2
var age := 0.0
var leaving: bool
var pushing: bool
var launch_strength := 0.0
var front_velocity := Vector2.ZERO
var fold_phase := 0.0
var break_distance := 0.0
var carry_speed := 0.0
var spread_speed := 0.0
var rim: Rim
var drift_time := 0.0
var lifetime: float
var jets: Array[BowJet] = []
var lip_threads: Array[LipThread] = []


func _init(
		at: Vector2, body_radius: float, speed: float, motion: Vector2, y: float,
		exiting: bool, sustained_push := false) -> void:
	center = at
	radius = body_radius
	level = y
	strength = clampf((speed - 1.35) / 2.5, 0.0, 1.0)
	bias = (motion / maxf(speed, 1.35) * 1.25).limit_length(0.80)
	leaving = exiting
	pushing = sustained_push
	if pushing:
		rim = Rim.new()
	lifetime = EXIT_LIFETIME if leaving else LIFETIME
	if not leaving and not pushing:
		var count := roundi(lerpf(7.0, 13.0, strength))
		for index in count:
			var thread := LipThread.new(index, count, radius)
			var exposure := entry_exposure(direction(thread.lobe, thread.side))
			thread.length_m *= exposure
			thread.diameter *= lerpf(0.32, 1.0, exposure)
			lip_threads.append(thread)


func direction(lobe: int, side: float) -> Vector2:
	var spacing := TAU / float(LOBES)
	var angle := spacing * (lobe + side * 0.5)
	return Vector2.from_angle(angle + 0.09 * sin(3.0 * angle + 0.45))


func foot_weight() -> float:
	if pushing:
		return strength
	if leaving:
		return 0.0
	return smoothstep(0.016, 0.079, age) * (1.0 - smoothstep(0.178, 0.284, age))


func thread_point(thread: LipThread, rise: float, recoiling: bool = false) -> Vector3:
	var lip := point(thread.lobe, thread.side, 1.0)
	var outward := direction(thread.lobe, thread.side)
	var across := Vector2(-outward.y, outward.x)
	var grown := lerpf(0.16, 1.0, thread.extension(age)) * thread.bead_growth(age)
	if recoiling:
		grown *= 0.55 * thread.recoil(age)
	var reach := thread.length_m * grown * rise
	var bend := outward * (0.12 + thread.lean * rise) + across * (thread.side * sin(PI * rise * 0.8))
	var lift := (0.98 - thread.lean * 0.23)
	return lip + reach * Vector3(bend.x, lift, bend.y)


func point(lobe: int, side: float, rise: float) -> Vector3:
	var outward := direction(lobe, side)
	if pushing:
		return bow_point(outward, rise)
	return _crown_point(lobe, side, rise, outward, sin(PI * rise))


func _crown_point(lobe: int, side: float, rise: float, outward: Vector2, arc: float) -> Vector3:
	var lead := outward.dot(bias)
	var petal := pow(0.5 + 0.5 * cos(side * PI), 3.0)
	var uneven := 0.78 + 0.22 * sin(lobe * 2.4 + 1.0)
	var spread := smoothstep(0.014, 0.21, age)
	var rollout := smoothstep(0.045, 0.168, age)
	var fall := smoothstep(0.168, 0.266, age)
	var lift := smoothstep(0.032, 0.154, age) * (1.0 - fall)
	var foot := 0.89 + spread * (0.16 + 0.05 * lead)
	var wall := (0.24 + 0.08 * rollout) * (1.0 + 0.11 * lead)
	var curl := (0.21 * rollout + 0.08 * fall + 0.12 * petal * lift) * (1.0 + 0.18 * lead)
	var wall_lift := smoothstep(0.011, 0.092, age) * (1.0 - fall)
	var lip := 0.232 * wall_lift + lerpf(0.22, 0.35, strength) * petal * uneven * lift
	lip *= 1.0 + 0.19 * lead
	var fold := (0.028 + 0.036 * petal) * rollout * lift
	var angle := outward.angle()
	var lip_sweep := 0.0
	if not leaving:
		var push := smoothstep(0.022, 0.085, age) * (1.0 - smoothstep(0.101, 0.158, age))
		wall += push * (0.06 + 0.035 * petal) * (1.0 + 0.18 * lead)
		lip -= push * (0.047 - 0.022 * petal)
		# A broad sheet narrows and leans to one side on its way up. The
		# released sectors drain while their neighbours are still stretching.
		var shear := 0.51 * sin(2.1 * lobe + 0.8)
		var across := side + shear * rise * (1.0 - side * side)
		var tongue := pow(maxf(0.0, cos(across * PI * 0.5)), lerpf(1.2, 3.4, rise))
		var release := LipThread.tongue_release_age(lobe)
		var drain := smoothstep(release, release + 0.036, age)
		var height := 0.52 + 0.28 * cos(2.55 * lobe - 0.8) + 0.13 * sin(1.3 * lobe)
		var membrane := smoothstep(0.055, 0.140, age)
		var notch := 1.0 - smoothstep(0.05, 0.55, absf(side - LipThread.break_side(lobe)))
		var tip_height := tongue * height * (1.0 - drain * (0.28 + 0.64 * notch))
		# Draw a fold diagonally up each sheet. Its tip reaches the lip
		# off-centre, leaving a sloping shoulder alongside the bead neck.
		var fold_line := sin(2.8 * lobe + 0.4) * (0.70 - 0.95 * rise)
		var ridge := exp(-16.0 * pow(side - fold_line, 2.0)) * (1.0 - side * side)
		tip_height += ridge * 0.18 * (1.0 - drain)
		lip_sweep = membrane * lift * tongue * rise * rise * (0.18 + 0.28 * sin(1.77 * lobe))
		var valley := 0.11 + 0.033 * sin(5.0 * angle + 0.6)
		var rim_height := (valley + tip_height * (0.68 + 0.32 * strength)) * lift
		lip = lerpf(lip, rim_height * (1.0 + 0.34 * lead), membrane)
		curl += membrane * lift * (0.12 * tongue + 0.16 * ridge - 0.21)
	if leaving:
		petal = pow(0.5 + 0.5 * cos(side * PI), 2.15)
		uneven = 0.83 + 0.17 * sin(lobe * 2.4 + 1.0)
		spread = smoothstep(0.0, 0.19, age)
		fall = smoothstep(0.060, 0.186, age)
		lift = smoothstep(0.0, 0.046, age) * (1.0 - fall)
		foot = 0.73 + spread * 0.12
		wall = 0.12 + 0.16 * fall
		curl = -0.32 + 0.26 * fall
		lip = (0.043 + lerpf(0.17, 0.27, strength) * petal * uneven)
		lip *= lift * (1.0 - 0.65 * lead)
		fold = 0.018 * lift * (1.0 + petal)
	var thickening := foot_weight()
	if not leaving:
		thickening *= 1.0 - 0.76 * smoothstep(0.050, 0.145, age)
	var roll := thickening * smoothstep(0.037, 0.126, age)
	var roll_arc := 0.76 + 0.15 * sin(3.0 * angle + 0.6) + 0.09 * sin(7.0 * angle)
	var foot_fan := 0.07 * lift * (1.0 - rise) * sin(4.0 * angle + 1.0)
	var skirt := 1.0 - smoothstep(0.055, 0.60, rise)
	var apron_profile := 0.45 + 0.075 * sin(4.0 * angle - 0.6) + 0.036 * sin(9.0 * angle)
	var flare := thickening * skirt * apron_profile
	var folds := 0.043 * sin(9.0 * angle + rise * 2.0 + age * 4.2)
	folds += 0.019 * sin(17.0 * angle - 3.1 * rise)
	var pleat := thickening * arc * folds
	var rolled_wall := roll * roll_arc * arc * 0.135
	var distance := radius * (foot + foot_fan + flare + pleat
			+ wall * smoothstep(0.0, 1.0, rise) + curl * pow(rise, 3.6) + rolled_wall)
	var xz := center + outward * distance
	if not leaving:
		xz += radius * (bias * (0.075 * rollout * rise * lift) + outward.orthogonal() * lip_sweep)
	# During collapse the shoulder stays briefly buoyed while the lip falls.
	var shoulder := arc * lift * (0.025 + 0.067 * fall)
	var skirt_m := lerpf(-0.024, -0.021, thickening)
	var belly := sin(PI * clampf(rise / 0.68, 0.0, 1.0)) * thickening * 0.164
	belly *= 0.86 + 0.14 * sin(angle * 5.0 + 0.7)
	belly += roll * roll_arc * sin(PI * pow(rise, 0.77)) * 0.173
	var crown_y := lerpf(skirt_m, radius * lip, smoothstep(0.0, 0.94, rise)) + radius * belly
	var rolled_edge := fold * smoothstep(0.76, 1.0, rise)
	var y := level + crown_y + radius * (shoulder - rolled_edge - 0.060 * fall * pow(rise, 4.0))
	# Lateral entry piles water ahead of the contact patch and drains the lee
	# side into the wake. During exit the stretched water is on the trailing side.
	var exposure := entry_exposure(-outward if leaving else outward)
	y = lerpf(level - 0.035, y, exposure)
	if not leaving:
		var front := maxf(0.0, lead) * lift
		y += radius * front * (0.21 * rise + 0.29 * arc)
	return Vector3(xz.x, y, xz.y)


func entry_exposure(outward: Vector2) -> float:
	var weight := smoothstep(0.06, 0.65, bias.length())
	return lerpf(1.0, smoothstep(-0.32, 0.52, outward.dot(bias.normalized())), weight)


func shoulder_angle(side: float) -> float:
	return side * (0.52 + 0.105 * sin(4.0 * age + 1.4 * side + fold_phase))


func wing_angle(side: float) -> float:
	return side * (1.44 + 0.09 * sin(3.4 * age + side + fold_phase))


func update_jets(delta: float) -> void:
	# Integrate the feed into each neck from the local pressure head.
	# A stronger shoulder fills and pinches off ahead of the other side.
	if strength <= 0.28:
		jets.clear()
		return
	if jets.is_empty():
		for i in 4:
			jets.append(BowJet.new())
	var index := 0
	for side: float in [-1.0, 1.0]:
		for wing in [false, true]:
			var target := wing_angle(side) if wing else shoulder_angle(side)
			var angle := rim.peak_angle(target)
			var outward := bias.rotated(angle)
			var jet := jets[index]
			index += 1
			jet.root = bow_point(outward, 1.0)
			var head := maxf(0.0, jet.root.y - level)
			var supply := sqrt(2.0 * Rim.GRAVITY * maxf(0.0, head - 0.08))
			jet.fill += delta * supply / maxf(radius * 1.93, 0.01)
			var pool := smoothstep(0.0, 0.58, jet.fill) * smoothstep(0.055, 0.19, head)
			var length_m := head * pool * (0.27 if wing else 0.36) * lerpf(0.50, 1.0, minf(jet.fill, 1.0))
			var along := outward * (0.62 if wing else 0.83) + bias * 0.18
			jet.span = length_m * Vector3(along.x, 0.72, along.y)
			var across := outward.orthogonal() * (0.31 * side)
			jet.curve = length_m * Vector3(across.x, 0.44, across.y)
			jet.diameter = minf(radius * 0.135, 0.023 + 0.10 * head) * pool


func feed_front(at: Vector2, footprint: float, motion: Vector2, delta: float, spray_scale: float) -> void:
	# Only the low foot of a forming wave follows the waterline. Once the
	# crest rises, its axis is fixed and the front advances in world space.
	if age < 0.075 or strength < 0.20:
		bias = motion.normalized()
		center = at
		front_velocity = motion
		radius = footprint
	else:
		var incident := maxf(0.0, motion.dot(bias))
		var driven := bias * incident
		front_velocity = front_velocity.lerp(driven, 1.0 - exp(-10.0 * delta))
		center += front_velocity * delta
		var gap := at - center
		center += bias * gap.dot(bias) * (1.0 - exp(-6.0 * delta))
		radius = lerpf(radius, footprint, 1.0 - exp(-7.0 * delta))
		# Integrate the run of supercritical flow through this particular
		# crest. A slow pressure ridge stays low and never cycles on a timer.
		var load_fraction := rim.breaking_load if rim.crest_driven else 0.45 + 0.55 * rim.breaking_load
		var feed := smoothstep(1.42, 2.08, incident * spray_scale) * load_fraction
		break_distance += incident * feed * delta
		break_distance = maxf(0.0, break_distance - 0.35 * (1.0 - feed) * delta)


func release_push() -> void:
	carry_speed = minf(1.16, 0.50 * maxf(0.0, front_velocity.dot(bias)))
	launch_strength = strength
	rim.release()
	# The deeper the released sheet, the faster its footprint widens.
	var head := rim.offset(0.0).y
	spread_speed = 0.34 * sqrt(Rim.GRAVITY * head)


func drift_push(delta: float) -> void:
	drift_time += delta
	center += bias * (carry_speed * delta)
	carry_speed *= exp(-1.6 * delta)
	radius += spread_speed * delta
	rim.advance(delta, radius)
	strength = launch_strength * (1.0 - smoothstep(0.0, 0.37, drift_time))


func bow_point(outward: Vector2, rise: float) -> Vector3:
	var angle := bias.angle_to(outward)
	return _section(outward, rim.offset(angle), _fold_phase_at(angle), rise, sin(PI * rise))


func _fold_phase_at(angle: float) -> float:
	return 19.0 * angle + 2.3 * sin(7.0 * angle) + age * 7.0


func _section(outward: Vector2, tip: Vector3, phase: float, rise: float, curl: float) -> Vector3:
	# Interpolate from the wetted root to the connected particles. Keep
	# both endpoints fixed when corrugating the interior of the sheet.
	var fold := sin(phase - 6.0 * rise)
	# Roll the base out into the receiving surface, then turn up into
	# the thin wall. The high rim and its droplet launches stay fixed.
	var foot := maxf(0.0, 1.0 - rise / 0.52)
	var apron := minf(0.16, 0.73 * tip.y) * foot * foot
	var span := radius + apron + tip.x * rise * rise + tip.y * curl * (0.14 + 0.11 * fold)
	var xz := center + outward * span + outward.orthogonal() * tip.z * rise
	var y := level - 0.022 + tip.y * rise * (1.0 + 0.14 * curl * fold)
	if rim.crest_driven:
		# Roll the upper film forward and down into its moving particle edge.
		# The root and the droplet launch point stay on the same curve.
		y += tip.y * 0.62 * rise * rise * curl
	return Vector3(xz.x, y, xz.y)


func append_mesh(
		vertices: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray,
		uvs: PackedVector2Array, indices: PackedInt32Array) -> void:
	var fade_start := 0.079 if leaving else 0.166
	var opacity := smoothstep(0.010, 0.045, age) * (1.0 - smoothstep(fade_start, lifetime, age))
	var lip_strength := 1.0 - smoothstep(fade_start, lifetime - 0.052, age)
	if pushing:
		opacity = smoothstep(0.0, 0.20, strength)
		lip_strength = strength
	var root_strength := foot_weight()
	var samples := rim.render_samples() if pushing else PackedFloat32Array()
	var columns := samples.size() if pushing else LOBES * ARC_STEPS
	var start := vertices.size()
	var end := start + columns * (RISE_STEPS + 1)
	vertices.resize(end)
	normals.resize(end)
	var write := indices.size()
	var spans := columns - 1 if pushing else columns
	indices.resize(write + 6 * spans * RISE_STEPS)
	colors.resize(end)
	uvs.resize(end)
	# Reuse the same rim sample and material coordinates up the entire
	# column. Only the sheet cross section varies with height.
	for column in columns:
		var outward: Vector2
		var tip: Vector3
		var angle: float
		var fold_phase_at_root: float
		var detail: float
		var coverage := 1.0
		var uv := Vector2(root_strength, 0.0)
		var lobe := 0
		var side := 0.0
		if pushing:
			var sample := samples[column]
			angle = sample * Rim.SPACING - Rim.HALF_ARC
			outward = bias.rotated(angle)
			tip = rim.offset(angle)
			fold_phase_at_root = _fold_phase_at(angle)
			if drift_time > 0.0:
				coverage = smoothstep(0.025, 0.18, tip.y)
			var j := floori(sample)
			var k := mini(j + 1, Rim.COUNT - 1)
			detail = lerpf(rim.strain[j], rim.strain[k], sample - j)
			# Negative UV.y encodes the bow arc, from -1 to -2.
			uv.y = -1.0 - sample / (Rim.COUNT - 1)
		else:
			@warning_ignore("integer_division")
			lobe = column / ARC_STEPS
			side = 2.0 * (column % ARC_STEPS) / ARC_STEPS - 1.0
			outward = direction(lobe, side)
			angle = outward.angle()
			detail = 0.56 + 0.31 * sin(19.0 * angle + sin(8.0 * angle + 1.5))
			if leaving:
				coverage = lerpf(0.48, 1.0, smoothstep(-0.28, 0.30, -outward.dot(bias)))
		var drain := 0.53 * smoothstep(0.09, 0.25, drift_time)
		for row in RISE_STEPS + 1:
			var i := start + row * columns + column
			var rise := float(row) / RISE_STEPS
			if pushing:
				vertices[i] = _section(outward, tip, fold_phase_at_root, rise, _rise_sines[row])
			else:
				vertices[i] = _crown_point(lobe, side, rise, outward, _rise_sines[row])
			colors[i] = Color(rise, detail, lip_strength, opacity * coverage * (1.0 - drain * rise))
			uvs[i] = uv
	for row in RISE_STEPS + 1:
		var row_start := start + row * columns
		var row_above := start + mini(row + 1, RISE_STEPS) * columns
		var row_below := start + maxi(row - 1, 0) * columns
		for column in columns:
			var i := row_start + column
			var next := row_start + (column + 1) % columns
			var around := vertices[next] - vertices[row_start + posmod(column - 1, columns)]
			var up_sheet := vertices[row_above + column]
			up_sheet -= vertices[row_below + column]
			normals[i] = up_sheet.cross(around).normalized()
			if row < RISE_STEPS and column < spans:
				indices[write] = i
				indices[write + 1] = next
				indices[write + 2] = i + columns
				indices[write + 3] = next
				indices[write + 4] = next + columns
				indices[write + 5] = i + columns
				write += 6
	for jet in jets:
		if jet.diameter < 0.004:
			continue
		var base := vertices.size()
		var cross_a := jet.span.cross(Vector3.UP).normalized()
		for row in NECK_ROWS + 1:
			var t := lerpf(-0.16, 1.0, float(row) / NECK_ROWS)
			var axis := (jet.span + jet.curve * (1.0 - 2.0 * t)).normalized()
			var cross_b := axis.cross(cross_a).normalized()
			var neck := jet.diameter * (0.095 + 0.26 * (1.0 - t) * (1.0 - t))
			neck *= 1.0 - 0.74 * smoothstep(0.73, 1.0, jet.fill) * smoothstep(0.16, 0.88, t)
			_append_ring(vertices, normals, colors, uvs, indices, base, row, jet.point(t),
					cross_b.cross(axis), cross_b, neck, strength)
	for thread in lip_threads:
		if thread.attached(age) or (age >= thread.release_age and thread.recoil(age) > 0.10):
			_append_thread(thread, vertices, normals, colors, uvs, indices)


func _append_thread(
		thread: LipThread, vertices: PackedVector3Array, normals: PackedVector3Array,
		colors: PackedColorArray, uvs: PackedVector2Array, indices: PackedInt32Array) -> void:
	var start := vertices.size()
	var recoiling := age >= thread.release_age
	var growth := thread.recoil(age) if recoiling else thread.bead_growth(age)
	for row in NECK_ROWS + 1:
		var rise := float(row) / NECK_ROWS
		var stem := thread_point(thread, rise, recoiling)
		var prev := thread_point(thread, maxf(0.0, rise - 0.10), recoiling)
		var next_point := thread_point(thread, minf(1.0, rise + 0.10), recoiling)
		var tangent := (next_point - prev).normalized()
		var cross_a := tangent.cross(Vector3.RIGHT).normalized()
		var cross_b := tangent.cross(cross_a)
		var pinch_weight := smoothstep(0.26, 0.90, rise) * thread.pinch(age)
		var tube_radius := thread.diameter * lerpf(0.44, 0.17, rise) * growth
		tube_radius *= 1.0 - pinch_weight * 0.88
		_append_ring(vertices, normals, colors, uvs, indices, start, row, stem, cross_a,
				cross_b, tube_radius, growth)


func _append_ring(
		vertices: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray,
		uvs: PackedVector2Array, indices: PackedInt32Array, start: int, row: int,
		stem: Vector3, cross_a: Vector3, cross_b: Vector3, tube_radius: float, growth: float) -> void:
	var rise := float(row) / NECK_ROWS
	if row == 0:
		var end := start + (NECK_ROWS + 1) * NECK_SEGMENTS
		vertices.resize(end)
		normals.resize(end)
		colors.resize(end)
		uvs.resize(end)
		indices.resize(indices.size() + 6 * NECK_ROWS * NECK_SEGMENTS)
	var write := indices.size() - 6 * (NECK_ROWS - row) * NECK_SEGMENTS
	for col in NECK_SEGMENTS:
		var i := start + row * NECK_SEGMENTS + col
		var normal := cross_a * _ring_cosines[col] + cross_b * _ring_sines[col]
		vertices[i] = stem + normal * tube_radius
		normals[i] = normal
		colors[i] = Color(1.0, 0.72 + 0.16 * rise, 0.80, growth)
		uvs[i] = Vector2(0.0, -3.0 if pushing else 1.0)
		if row < NECK_ROWS:
			var next := start + row * NECK_SEGMENTS + (col + 1) % NECK_SEGMENTS
			indices[write] = i
			indices[write + 1] = next
			indices[write + 2] = i + NECK_SEGMENTS
			indices[write + 3] = next
			indices[write + 4] = next + NECK_SEGMENTS
			indices[write + 5] = i + NECK_SEGMENTS
			write += 6
