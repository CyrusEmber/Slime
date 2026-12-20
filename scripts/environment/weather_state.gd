extends RefCounted

## Weather time advances once per physics step. No dependence on draw calls or the PCG seed.
signal flashed(point: Vector3)
signal thunder(point: Vector3)

const LIMITS := {
	"rain": Vector2(0, 1), "snow": Vector2(0, 1), "wind_speed": Vector2(0, 40),
	"heading": Vector2(0, 360), "gust": Vector2(0, 1), "cloud": Vector2(0, 1),
	"fog": Vector2(0, 1), "temperature": Vector2(-40, 50), "lightning": Vector2(0, 60),
}
const SOUND_SPEED := 343.0

var air := {}
var preset := "sunset"
var time := 0.0
var drift := Vector2.ZERO
var quick_wind := Vector2.ZERO
var slow_wind := Vector2.ZERO
var rain_time := 0.0
var held := false
var reduced_flash := false
var wetness := 0.0
var cover := 0.0
var flash_time := -10.0
var flash_point := Vector3.ZERO
var pending: Array = []
var events: Array = []
var _random := RandomNumberGenerator.new()
var _until_strike := 1.0
var _fades := {}
var _profiles := {}


static func invalid_field(fields: Dictionary) -> String:
	for key in fields:
		if not LIMITS.has(key):
			return str(key) if str(key) != "" else "(empty)"
		var value: Variant = fields[key]
		var limits: Vector2 = LIMITS[key]
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(value) or value < limits.x or value > limits.y:
			return key
	return ""


static func resolve(settings: Dictionary, id: String) -> Dictionary:
	if not settings.conditions.has(id):
		return {}
	var result: Dictionary = settings.conditions.sunset.duplicate()
	result.merge(settings.conditions[id], true)
	if id == "rainy":
		result.rain = settings.rainy.rain_intensity
	if result.size() != LIMITS.size() or invalid_field(result) != "":
		return {}
	return result


func configure(settings: Dictionary, id: String, initial_wetness: float) -> void:
	for key in settings.conditions:
		var profile := resolve(settings, key)
		if not profile.is_empty():
			_profiles[key] = profile
	wetness = initial_wetness
	_random.seed = int(settings.weather_seed)
	_until_strike = _random.randf_range(0.5, 1.5)
	select(id)


func profiles() -> Array:
	return _profiles.keys()


func select(id: String, seconds := 0.0) -> bool:
	if not _profiles.has(id):
		push_warning("Unknown weather preset '%s'." % id)
		return false
	if not adjust(_profiles[id], seconds):
		return false
	preset = id
	return true


func adjust(fields: Dictionary, seconds := 0.0, replace_blend := false) -> bool:
	var invalid := invalid_field(fields)
	if not is_finite(seconds) or seconds < 0.0:
		invalid = "duration"
	if not invalid.is_empty():
		push_warning("Invalid weather field '%s'." % invalid)
		return false
	if replace_blend:
		stop_blending()
	for key in fields:
		var end := float(fields[key])
		if seconds == 0.0:
			_fades.erase(key)
			air[key] = end
		else:
			_fades[key] = [air[key], end, seconds, 0.0]
	preset = "custom"
	return true


func stop_blending() -> void:
	_fades.clear()


func wind() -> Vector2:
	return Vector2.from_angle(deg_to_rad(air.heading)) * float(air.wind_speed)


func local_wind(point: Vector3) -> Vector3:
	var direction := wind()
	var phase := (Vector2(point.x, point.z) - drift).dot(direction.normalized())
	var gust := 0.5 + 0.5 * sin(phase * 1.65 + sin(phase * 0.73))
	return Vector3(direction.x, 0, direction.y) * (1.0 + air.gust * gust)


func strike(point: Vector3, listener: Vector3) -> void:
	if not point.is_finite() or not listener.is_finite():
		return
	flash_time = time
	flash_point = point
	var distance := listener.distance_to(point)
	pending.append([time + distance / SOUND_SPEED, point])
	events.append([time, point, distance / SOUND_SPEED])
	if events.size() > 64:
		events.pop_front()
	flashed.emit(point)


func flash_strength() -> float:
	var age := time - flash_time
	if age < 0.0 or age >= 0.42:
		return 0.0
	var initial := 1.0 - smoothstep(0.045, 0.18, age)
	var return_stroke := 0.38 * smoothstep(0.12, 0.16, age) * (1.0 - smoothstep(0.16, 0.42, age))
	return maxf(initial, return_stroke) * (0.16 if reduced_flash else 1.0)


func step(delta: float, listener: Vector3) -> void:
	if held or delta <= 0.0:
		return
	time += delta
	if not _fades.is_empty():
		for key in _fades.keys():
			var fade: Array = _fades[key]
			fade[3] += delta
			var amount: float = fade[3] / fade[2]
			if amount >= 1.0 - 1e-9:
				air[key] = fade[1]
				_fades.erase(key)
			elif key == "heading":
				air[key] = fposmod(fade[0] + wrapf(fade[1] - fade[0], -180.0, 180.0) * amount, 360.0)
			else:
				air[key] = lerpf(fade[0], fade[1], amount)
	drift += wind() * delta
	quick_wind = quick_wind.lerp(wind(), 1.0 - exp(-11.0 * delta))
	slow_wind = slow_wind.lerp(wind(), 1.0 - exp(-2.8 * delta))
	if air.rain > 0.0:
		rain_time += delta
	if air.lightning > 0.0:
		_until_strike -= delta * float(air.lightning) / 60.0
		if _until_strike <= 0.0:
			var offset := Vector2.from_angle(_random.randf_range(-PI, PI)) * _random.randf_range(48, 380)
			strike(Vector3(listener.x + offset.x, 0.0, listener.z + offset.y), listener)
			_until_strike = _random.randf_range(0.5, 1.5)
	for i in range(pending.size() - 1, -1, -1):
		if time + 1e-9 >= pending[i][0]:
			thunder.emit(pending.pop_at(i)[1])


func snapshot() -> Dictionary:
	return {
		"air": air.duplicate(), "preset": preset, "time": time, "drift": drift,
		"quick": quick_wind, "slow": slow_wind,
		"rain_time": rain_time, "held": held, "reduced_flash": reduced_flash,
		"wetness": wetness, "cover": cover, "fades": _fades.duplicate(true),
		"flash_time": flash_time, "flash_point": flash_point,
		"pending": pending.duplicate(true), "events": events.duplicate(true),
		"seed": _random.seed, "rng": _random.state, "next": _until_strike,
	}


func restore(sample: Dictionary) -> void:
	air = sample.air.duplicate()
	preset = sample.preset
	time = sample.time
	drift = sample.drift
	quick_wind = sample.quick
	slow_wind = sample.slow
	rain_time = sample.rain_time
	held = sample.held
	reduced_flash = sample.reduced_flash
	wetness = sample.wetness
	cover = sample.cover
	_fades = sample.fades.duplicate(true)
	flash_time = sample.flash_time
	flash_point = sample.flash_point
	pending = sample.pending.duplicate(true)
	events = sample.events.duplicate(true)
	_random.seed = sample.seed
	_random.state = sample.rng
	_until_strike = sample.next
