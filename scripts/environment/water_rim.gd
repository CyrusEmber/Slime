extends RefCounted

## Connected rim particles in a basis aligned with the moving waterline.
## Each offset stores radial extension, vertical lift and tangential drift.
const COUNT := 97
const HALF_ARC := 2.32
const SPACING := 2.0 * HALF_ARC / (COUNT - 1)
const GRAVITY := 9.81

var positions := PackedVector3Array()
var velocities := PackedVector3Array()
var strain := PackedFloat32Array()
var pinch := -1
var breaking_load := 0.0
var crest_driven := false
var falling_tips := PackedInt32Array()
var _forces := PackedVector3Array()
var _drive := PackedVector3Array()
var _released := false


func _init() -> void:
	positions.resize(COUNT)
	velocities.resize(COUNT)
	_forces.resize(COUNT)
	_drive.resize(COUNT)
	strain.resize(COUNT)


func offset(angle: float) -> Vector3:
	var index := clampf((angle + HALF_ARC) / SPACING, 0.0, COUNT - 1)
	# A quadratic B-spline rounds the liquid edge without overshooting the
	# particles. Droplets launch from this same curve.
	var i := roundi(index)
	var f := index - i
	var a := 0.5 * (0.5 - f) * (0.5 - f)
	var b := 0.5 * (0.5 + f) * (0.5 + f)
	return (positions[maxi(0, i - 1)] * a + positions[i] * (1.0 - a - b)
			+ positions[mini(i + 1, COUNT - 1)] * b)


func peak_angle(target: float) -> float:
	# A weighted peak moves continuously even as neighbouring particles
	# exchange height. Localise it to the feeding shoulder or wing.
	var sum := 0.0
	var weight := 0.0
	for j in range(-3, 4):
		var height := offset(target + j * SPACING).y
		var w := exp(36.0 * height - 0.25 * j * j)
		sum += j * w
		weight += w
	return target + SPACING * sum / weight


func render_samples() -> PackedFloat32Array:
	# Add samples either side of a tight bend. They grow out of the
	# central point continuously as the bend develops.
	var samples := PackedFloat32Array([0.0])
	for i in range(1, COUNT - 1):
		var bend := positions[i] - (positions[i - 1] + positions[i + 1]) * 0.5
		var spread := smoothstep(0.009, 0.025, bend.length()) / 3.0
		if spread > 0.01:
			samples.append(i - spread)
		samples.append(i)
		if spread > 0.01:
			samples.append(i + spread)
	samples.append(COUNT - 1)
	return samples


func _sample(crest: PackedFloat32Array, angle: float) -> Vector4:
	var index := (angle + HALF_ARC) / (2.0 * HALF_ARC) * (crest.size() / 4.0 - 1.0)
	var k := clampi(int(index), 0, (crest.size() >> 2) - 2) * 4
	var a := Vector4(crest[k], crest[k + 1], crest[k + 2], crest[k + 3])
	var b := Vector4(crest[k + 4], crest[k + 5], crest[k + 6], crest[k + 7])
	return a.lerp(b, clampf(index - k * 0.25, 0.0, 1.0))


func load_water(bow, crest: PackedFloat32Array, speed: float, axis_offset: float) -> void:
	pinch = -1
	breaking_load = 0.0
	# On the Crest path incident kinetic head bounds the local run-up.
	# A flat or pending sample cannot launch a sheet.
	var head := minf(speed * speed / (2.0 * GRAVITY), bow.radius * 0.64)
	if crest_driven and crest.is_empty():
		_drive.fill(Vector3.ZERO)
		return
	var surge := smoothstep(1.15, 2.10, speed)
	for i in COUNT:
		var angle := i * SPACING - HALF_ARC
		var side := 1.0 if angle >= 0.0 else -1.0
		var front := smoothstep(-0.66, 0.28, cos(angle))
		var normal: Vector2 = bow.bias.rotated(angle)
		var flow := Vector4.ZERO
		var breaking := 0.75
		if not crest.is_empty():
			flow = _sample(crest, angle + axis_offset)
			breaking = smoothstep(0.08, 0.55, flow.w)
		if absf(angle) < 0.90:
			breaking_load = maxf(breaking_load, breaking)
		var current := Vector2(flow.y, flow.z)
		var load_factor: float = front * sqrt(bow.strength) * smoothstep(0.0, 0.48, bow.strength)
		var phase: float = 14.0 * absf(angle) - bow.age * 11.0 + bow.fold_phase + 1.3 * sin(5.0 * angle)
		var fingers := pow(0.5 + 0.5 * sin(phase), 4.0)
		if crest_driven:
			_drive[i] = load_factor * _crest_offset(flow, normal, angle, head, breaking, fingers)
			continue
		var lift := head * (0.61 + 0.39 * breaking) + maxf(0.0, flow.x)
		# The resting root sits below the surface. Lift it with the measured
		# pile-up at the nose so a small bow clears the displaced surface.
		var support := clampf(flow.x, 0.0, 0.04) * maxf(0.0, cos(angle))
		# Redirect flow toward the shoulders. A faster shoulder feeds longer
		# jets while the flanks carry low returning folds across the waterline.
		var gap: float = angle - bow.shoulder_angle(side)
		var flank: float = angle - bow.wing_angle(side)
		var balance: float = 0.83 - 0.23 * side * sin(2.8 * bow.age + 0.4 + bow.fold_phase)
		var shoulder := balance * (0.53 * exp(-7.0 * gap * gap) + 0.86 * exp(-106.0 * gap * gap))
		var wing := (1.50 - balance) * (0.48 * exp(-5.0 * flank * flank) + 0.82 * exp(-115.0 * flank * flank))
		# A rolled tip carries part of the lifted water beyond the sheet.
		var rise := lift * (0.69 + 0.75 * shoulder + 0.82 * wing + 0.33 * fingers) + support
		var reach := lift * (0.90 + 0.75 * shoulder + 0.40 * wing + 0.21 * fingers)
		# Lift the whole shoulder under load. Spread the side lobes farther
		# than the centre so the front still has a low saddle.
		var fan := balance * exp(-7.0 * gap * gap) + (1.50 - balance) * exp(-5.0 * flank * flank)
		var spill := lift * surge * (0.32 * fan + 0.16 * absf(sin(angle)))
		rise += spill * (0.70 + 0.55 * fingers)
		reach += spill * (1.18 + 0.32 * fingers)
		var drift := 0.11 * current.dot(normal.orthogonal()) + 0.09 * side * wing
		_drive[i] = load_factor * Vector3(reach, rise, drift)


func _crest_offset(
		flow: Vector4, normal: Vector2, angle: float, head: float,
		breaking: float, fingers: float) -> Vector3:
	# gather_rim rates each crest using elevation, outward speed and the
	# slope of its leading face. A steep face redirects more water upward.
	var pile := maxf(0.0, flow.x)
	var runup := minf(head, pile * (3.0 + 6.0 * breaking))
	var current := Vector2(flow.y, flow.z)
	var flight := sqrt(2.0 * runup / GRAVITY)
	var flank := absf(sin(angle))
	# Stretch only the breaking edge into fingers. Unbroken water stays low.
	var jet := breaking * fingers
	var rise := pile + runup * (0.64 + 0.56 * flank + 0.95 * jet)
	var reach := runup * (0.72 + 0.46 * flank + 0.58 * jet) + flight * maxf(0.0, current.dot(normal))
	return Vector3(reach, rise, flight * current.dot(normal.orthogonal()))


func advance(dt: float, radius: float) -> void:
	# Evaluate all forces before moving any vertex. Stretched edges lose
	# tension as the film opens, and close again as the rim relaxes.
	var spacing := radius * SPACING
	for i in COUNT:
		var force := Vector3.DOWN * GRAVITY
		if not _released:
			force += (_drive[i] - positions[i]) * 360.0 - velocities[i] * 24.0
		var left := maxi(i - 1, 0)
		var right := mini(i + 1, COUNT - 1)
		var tension := 310.0 if _released else 88.0
		force += (positions[left] - positions[i]) * (1.0 - strain[left]) * tension
		force += (positions[right] - positions[i]) * (1.0 - strain[i]) * tension
		_forces[i] = force
	for i in COUNT:
		velocities[i] += _forces[i] * dt
		positions[i] += velocities[i] * dt
		if positions[i].y <= 0.0:
			positions[i].y = 0.0
			# Preserve the incident velocity for the single landing tick.
			if not _released or not falling_tips.has(i):
				velocities[i].y = maxf(0.0, velocities[i].y)
	for i in COUNT - 1:
		var was_open := torn(i)
		var stretch := positions[i].distance_to(positions[i + 1]) / maxf(0.001, spacing)
		strain[i] = move_toward(strain[i], smoothstep(1.6, 3.6, stretch), dt * 12.0)
		if not _released and not was_open and torn(i):
			var tip := i if positions[i].y > positions[i + 1].y else i + 1
			if pinch < 0 or positions[tip].y > positions[pinch].y:
				pinch = tip


func torn(i: int) -> bool:
	# Leave two supporting strips between openings in the upper film.
	return i % 3 == 1 and strain[i] > 0.64


func release() -> void:
	_released = true
	# Track the main jet on each half independently until it strikes the lake.
	var middle := COUNT >> 1
	for start in [0, middle]:
		var tip: int = start
		for i in range(start, start + middle + 1):
			if positions[i].y > positions[tip].y:
				tip = i
		if positions[tip].y > 0.024 and not falling_tips.has(tip):
			falling_tips.append(tip)
	for i in COUNT:
		velocities[i] = velocities[i].limit_length(0.55)
		velocities[i].x = maxf(0.0, velocities[i].x)
		velocities[i].y = minf(0.0, velocities[i].y)


func landed() -> bool:
	for point in positions:
		if point.y > 0.024:
			return false
	return true
