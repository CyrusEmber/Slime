extends RefCounted

## The crown and draining sheet share their silhouette with the drop launch points.
const LIFETIME := 0.31
const EXIT_LIFETIME := 0.29
const LOBES := 8
const ARC_STEPS := 12
const RISE_STEPS := 8
const NECK_SEGMENTS := 8
const NECK_ROWS := 6
# Gaps between material strips on the forward face, indexed around the bow.
const BOW_SLITS := [40, 50, 62]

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
var last_push_release := 0.0
var lifetime: float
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
	var pleat := thickening * sin(PI * rise) * folds
	var rolled_wall := roll * roll_arc * sin(PI * rise) * 0.135
	var distance := radius * (foot + foot_fan + flare + pleat
			+ wall * smoothstep(0.0, 1.0, rise) + curl * pow(rise, 3.6) + rolled_wall)
	var xz := center + outward * distance
	if not leaving:
		xz += radius * (bias * (0.075 * rollout * rise * lift) + outward.orthogonal() * lip_sweep)
	# During collapse the shoulder stays briefly buoyed while the lip falls.
	var shoulder := sin(PI * rise) * lift * (0.025 + 0.067 * fall)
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
		y += radius * front * (0.21 * rise + 0.29 * sin(PI * rise))
	return Vector3(xz.x, y, xz.y)


func entry_exposure(outward: Vector2) -> float:
	var weight := smoothstep(0.06, 0.65, bias.length())
	return lerpf(1.0, smoothstep(-0.32, 0.52, outward.dot(bias.normalized())), weight)


func shoulder_angle(side: float) -> float:
	return side * (0.55 + 0.19 * sin(4.0 * age + 1.4 * side))


func bow_point(outward: Vector2, rise: float) -> Vector3:
	var angle := bias.angle_to(outward)
	var front := smoothstep(-0.84, 0.55, cos(angle))
	var phase := 8.5 * angle + 1.6 * sin(3.0 * angle - age * 2.0) - age * 4.6
	var folds := 0.5 + 0.5 * sin(phase + 2.2 * rise)
	var loaded_side := 0.5 + 0.5 * sin(2.4 * age)
	var neck_width := lerpf(2.5, 95.0, rise * rise)
	var left_gap := angle - shoulder_angle(-1.0) + 0.23 * (1.0 - rise)
	var right_gap := angle - shoulder_angle(1.0) - 0.23 * (1.0 - rise)
	var shoulder := lerpf(0.72, 0.95, loaded_side) * exp(-left_gap * left_gap * neck_width)
	shoulder += lerpf(0.95, 0.72, loaded_side) * exp(-right_gap * right_gap * neck_width)
	var wing_gap := absf(angle) - 1.48 - 0.12 * sin(3.8 * age + angle) - 0.23 * (1.0 - rise)
	var wing_load := lerpf(0.16, 1.0, loaded_side if angle > 0.0 else 1.0 - loaded_side)
	var wing := wing_load * exp(-wing_gap * wing_gap * lerpf(2.5, 26.0, rise))
	var tongue := shoulder + 0.55 * wing + 0.26 * pow(folds, 5.0)
	# The low ramp begins at the submerged skin and runs out to the breaking face.
	# Gather each shoulder into a narrower neck as the columns rise.
	var spread := 0.98 + front * strength * (0.30 + 0.42 * rise + 0.33 * tongue * rise * rise)
	var roll := sin(PI * rise)
	var pleat := sin(16.0 * angle + 2.1 * sin(3.2 * angle) - 3.3 * rise + age * 3.6)
	spread += strength * front * roll * (0.11 + 0.10 * folds + 0.085 * pleat)
	var xz := center + outward * radius * spread
	xz += bias * radius * strength * front * (0.32 * tongue * rise * rise)
	xz += outward.orthogonal() * radius * strength * front * (0.075 * roll * pleat)
	var height := (0.23 + 0.23 * folds + 0.60 * tongue) * rise * rise
	# Water escaping sideways rolls up across the loaded flank before it
	# drains aft. Its broader midsection supports the tapered lateral tip.
	height += wing * rise * (0.66 + 0.24 * roll)
	var y := level - 0.022 + radius * strength * front * (height + 0.14 * roll)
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
	var columns := LOBES * ARC_STEPS
	var start := vertices.size()
	for row in RISE_STEPS + 1:
		var rise := float(row) / RISE_STEPS
		for column in columns:
			@warning_ignore("integer_division")
			var lobe := column / ARC_STEPS
			var side := 2.0 * (column % ARC_STEPS) / ARC_STEPS - 1.0
			var angle := direction(lobe, side).angle()
			var position: Vector3
			if pushing:
				var spacing := TAU / columns
				var azimuth := column * spacing - PI
				# Adjacent strips separate only between two shared endpoints. Pull
				# their edges apart at mid-height to leave a tapered, open window.
				for seam: int in BOW_SLITS:
					if row >= 3 and row <= 7 and (column == seam or column == seam + 1):
						var t := (row - 3.0) / 4.0
						var opening := sin(PI * t) * strength * 0.093
						azimuth += (opening - 0.5 * spacing) * signf(column - seam - 0.5)
				azimuth += 0.12 * sin(3.0 * azimuth + 0.5 * age) * rise
				angle = bias.angle() + azimuth
				position = bow_point(Vector2.from_angle(angle), rise)
			else:
				position = point(lobe, side, rise)
			var glint := 0.56 + 0.31 * sin(19.0 * angle + sin(8.0 * angle + 1.5))
			var coverage := 1.0
			if leaving:
				var trailing := -Vector2.from_angle(angle).dot(bias)
				coverage = lerpf(0.48, 1.0, smoothstep(-0.28, 0.30, trailing))
			vertices.append(position)
			# The sheet shader reads cross-section height, glints and lip strength.
			colors.append(Color(rise, glint, lip_strength, opacity * coverage))
			uvs.append(Vector2(root_strength, 0.0))
	for row in RISE_STEPS + 1:
		var row_start := start + row * columns
		for column in columns:
			var i := row_start + column
			var next := row_start + (column + 1) % columns
			var around := vertices[next] - vertices[row_start + posmod(column - 1, columns)]
			var up_sheet := vertices[start + mini(row + 1, RISE_STEPS) * columns + column]
			up_sheet -= vertices[start + maxi(row - 1, 0) * columns + column]
			normals.append(up_sheet.cross(around).normalized())
			var open_slit := pushing and row >= 3 and row < 7 and column in BOW_SLITS
			if row < RISE_STEPS and not open_slit:
				indices.append_array([i, next, i + columns, next, next + columns, i + columns])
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
		for col in NECK_SEGMENTS:
			var angle := TAU * col / NECK_SEGMENTS
			var normal := cross_a * cos(angle) + cross_b * sin(angle)
			vertices.append(stem + normal * tube_radius)
			normals.append(normal)
			colors.append(Color(1.0, 0.72 + 0.16 * rise, 0.80, growth))
			uvs.append(Vector2(0.0, 1.0))
			if row < NECK_ROWS:
				var i := start + row * NECK_SEGMENTS + col
				var next := start + row * NECK_SEGMENTS + (col + 1) % NECK_SEGMENTS
				indices.append_array([i, next, i + NECK_SEGMENTS,
						next, next + NECK_SEGMENTS, i + NECK_SEGMENTS])
