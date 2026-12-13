extends SceneTree

const Ripples := preload("res://scripts/environment/water_ripples.gd")
const Wake := preload("res://scripts/environment/ripple_wake.gd")


func _initialize() -> void:
	var field := Ripples.new()
	field.configure({}, func(at: Vector2) -> bool: return at.y <= 0.0)
	field.add_impact(Vector2.ZERO, 0.5, 1.0, 0.6)
	field.add_impact(Vector2.UP * -2.0, 0.5, 1.0, 3.6)
	var quiet := field._waves.is_empty()
	field.add_impact(Vector2.ZERO, 0.5, 1.0, 1.2)
	field.add_impact(Vector2.ZERO, 0.5, 1.0, 3.6)
	var small := field._waves[0]
	var large := field._waves[1]
	var ratio := large.amplitude / small.amplitude
	var scales := absf(ratio / 3.0 - 1.0) < 0.15 and large.velocity.x > small.velocity.x

	# Recenter for ten seconds with the source kept in the overlap each time.
	var anchored := true
	var fixed := Vector2(1.0, -2.0)
	for frame in 600:
		field.follow(Vector2(sin(frame * 0.02) * 5.0, cos(frame * 0.02) * 3.0))
		if frame % 30 == 0:
			field.add_impact(fixed, 0.5, 1.0, 2.0)
		field.step(Ripples.STEP)
		var area := field.rect()
		var corner := Vector2(area.x, area.y)
		for wave in field._waves:
			var uv := (wave.center - corner) / area.z
			anchored = anchored and uv.x > 0.0 and uv.x < 1.0
			anchored = anchored and uv.y > 0.0 and uv.y < 1.0
			if wave != small and wave != large:
				anchored = anchored and wave.center == fixed
	field.step(2.0)
	var expires := field._waves.is_empty()

	var emitter := Wake.new(field, {})
	for frame in 60:
		emitter.step(Ripples.STEP, fixed, Vector2(0.6, 0.0), false)
		emitter.step(Ripples.STEP, fixed, Vector2(0.05, 0.0), true)
	var wake_quiet := field._waves.is_empty()
	for frame in 60:
		emitter.step(Ripples.STEP, fixed, Vector2(0.6, 0.0), true)
		field.step(Ripples.STEP)
	var wake_count := field._waves.size()
	var wake_ok := wake_quiet and wake_count == 10
	for wave in field._waves:
		wake_ok = wake_ok and wave.velocity.is_equal_approx(Vector2(0.6, 0.0))

	field.step(2.0)
	field.follow(Vector2.ZERO)
	field.set_rain(60.0)
	field.step(2.0)
	var rain_count := field._waves.size()
	var rain_ok := rain_count > 0
	for wave in field._waves:
		rain_ok = rain_ok and wave.kind == Ripples.Kind.RAIN and wave.center.y <= 0.0
	field.set_rain(0.0)
	field.step(2.0)
	rain_ok = rain_ok and field._waves.is_empty()
	var return_ok := _check_return(field)

	print("impact_amplitude_ratio=%.3f wake_samples=%d live_rain_drops=%d" % [
		ratio, wake_count, rain_count,
	])
	print("PASS_impact=", quiet and scales)
	print("PASS_anchored=", anchored and expires)
	print("PASS_wake=", wake_ok)
	print("PASS_rain=", rain_ok)
	print("PASS_following_current=", return_ok)
	field.free()
	quit(0 if quiet and scales and anchored and expires and wake_ok and rain_ok and return_ok else 1)


func _check_return(field: Ripples) -> bool:
	var heading := Vector2(0.6, -0.8)
	field._drive = Vector4(0.0, 0.0, 0.4, 1.0)
	field._last_motion = heading * 2.2
	for tick in 30:
		if not field._following_current().is_zero_approx():
			return false
	field._last_motion = Vector2.ZERO
	field._drive.w = 0.0
	var current := field._following_current()
	if current.dot(heading) < 0.5 or absf(current.cross(heading)) > 0.001:
		return false
	for tick in 90:
		current = field._following_current()
	if not current.is_zero_approx():
		return false
	# Losing contact instead of slowing down must not create a return on re-entry.
	field._last_motion = heading * 2.2
	field._drive.w = 1.0
	for tick in 30:
		field._following_current()
	field._drive = Vector4.ZERO
	field._last_motion = Vector2.ZERO
	field._following_current()
	field._drive.z = 0.4
	return field._following_current().is_zero_approx()
