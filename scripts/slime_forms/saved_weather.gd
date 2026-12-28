extends RefCounted

## JSON keeps wind vectors as pairs and 64-bit random states as decimal strings.
const WeatherState := preload("res://scripts/environment/weather_state.gd")


static func capture(weather: Node) -> Dictionary:
	var state: Dictionary = weather.state.snapshot()
	var schedule: Dictionary = weather.schedule.snapshot()
	schedule.rng = str(schedule.rng)
	var surfaces: Dictionary = weather.surfaces.snapshot()
	# Moving surface IDs and pending thunder belong to the old scene.
	surfaces.erase("moving")
	return {
		"minutes": weather._live_minutes, "air": state.air, "preset": state.preset,
		"fades": state.fades, "time": state.time, "rain_time": state.rain_time,
		"drift": [state.drift.x, state.drift.y], "quick": [state.quick.x, state.quick.y],
		"slow": [state.slow.x, state.slow.y], "next": state.next, "rng": str(state.rng),
		"schedule": schedule, "surfaces": surfaces,
	}


static func _numbers(values: Variant, count: int) -> bool:
	if not values is Array or values.size() != count:
		return false
	for value in values:
		if typeof(value) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(value):
			return false
	return true


static func _valid_deposit(value: Variant) -> bool:
	# Older saves predate the fourth field, absorbed water.
	return _numbers(value, 4) or _numbers(value, 3)


static func valid(weather: Node, data: Variant) -> bool:
	if not data is Dictionary or not data.get("air") is Dictionary \
			or data.air.size() != WeatherState.LIMITS.size() or WeatherState.invalid_field(data.air) != "" \
			or not data.get("preset") is String or not data.get("fades") is Dictionary:
		return false
	if not _numbers([data.get("minutes"), data.get("time"), data.get("rain_time"), data.get("next")], 4) \
			or data.minutes < 0 or data.minutes >= 1440 or data.time < 0:
		return false
	for key in ["quick", "slow", "drift"]:
		if not _numbers(data.get(key), 2):
			return false
	for key in data.fades:
		var row: Variant = data.fades[key]
		if not _numbers(row, 4) or row[2] <= 0 or row[3] < 0 \
				or WeatherState.invalid_field({key: row[0]}) != "" or WeatherState.invalid_field({key: row[1]}) != "":
			return false
	var plan: Variant = data.get("schedule")
	if not plan is Dictionary or not plan.get("auto") is bool or not plan.get("phase") is String \
			or not _numbers([plan.get("deadline")], 1) or (plan.auto and not weather.schedule._routes.has(plan.phase)):
		return false
	for row in [plan, data]:
		if not row.get("rng") is String or not row.rng.is_valid_int():
			return false
	var surfaces: Variant = data.get("surfaces")
	if not surfaces is Dictionary or not _valid_deposit(surfaces.get("reference")) \
			or not _numbers([surfaces.get("sheen")], 1) or not surfaces.get("fixed") is Dictionary:
		return false
	for sample in surfaces.fixed.values():
		if not _valid_deposit(sample):
			return false
	return true


static func restore(weather: Node, data: Dictionary) -> void:
	var sample: Dictionary = weather.state.snapshot()
	for key in ["air", "time", "preset", "fades", "rain_time", "next"]:
		sample[key] = data[key]
	for key in ["quick", "slow", "drift"]:
		sample[key] = Vector2(data[key][0], data[key][1])
	sample.rng = int(data.rng)
	sample.wetness = data.surfaces.reference[0]
	sample.cover = data.surfaces.reference[1]
	weather.state.restore(sample)
	var schedule: Dictionary = data.schedule.duplicate()
	schedule.rng = int(schedule.rng)
	weather.schedule.restore(schedule)
	var surfaces: Dictionary = data.surfaces.duplicate(true)
	surfaces.moving = {}
	surfaces.fixed.merge(weather.surfaces.snapshot().fixed)
	weather.surfaces.restore(surfaces)
	weather._live_minutes = data.minutes
	weather.publish()
