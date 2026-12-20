extends RefCounted

## The schedule only issues atmospheric targets. WeatherState owns interpolation and events.
const WeatherState := preload("res://scripts/environment/weather_state.gd")

var automatic := false
var phase := ""
var deadline := 0.0
var _random := RandomNumberGenerator.new()
var _routes := {}
var _targets := {}


func configure(settings: Dictionary, sequence_seed: int) -> bool:
	if not settings.get("weather_routes") is Dictionary:
		return false
	var routes: Dictionary = settings.weather_routes
	var targets := {}
	for id in settings.conditions:
		if not routes.has(id):
			return false
	for id in routes:
		if not routes[id] is Dictionary or not routes[id].get("stay") is Array \
				or not routes[id].get("next") is Dictionary or not routes[id].get("air", {}) is Dictionary:
			return false
		var route: Dictionary = routes[id]
		var stay: Array = route.stay
		if stay.size() != 2 or not _positive(stay[0]) or not _positive(stay[1]) \
				or stay[1] < stay[0] or not _positive(route.get("blend")):
			return false
		var total := 0.0
		for to in route.next:
			var weight: Variant = route.next[to]
			if not routes.has(to) or (weight != 0 and not _positive(weight)):
				return false
			total += weight
		if total <= 0.0:
			return false
		var base: String = id if settings.conditions.has(id) else "sunset"
		var target := WeatherState.resolve(settings, base)
		target.merge(route.get("air", {}), true)
		if target.size() != WeatherState.LIMITS.size() or WeatherState.invalid_field(target) != "":
			return false
		targets[id] = target
	_routes = routes
	_targets = targets
	_random.seed = sequence_seed
	return true


static func _positive(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(value) and value > 0


func sequence_seed() -> int:
	return _random.seed


func start(state: WeatherState) -> void:
	automatic = true
	phase = state.preset
	deadline = state.time


func resume(state: WeatherState) -> void:
	automatic = true
	var air := state.air
	if air.snow > 0.0:
		_blend(state, "flurries")
	elif air.rain > 0.0 or air.lightning > 0.0:
		_blend(state, "lifting")
	elif air.temperature < 0.0:
		_blend(state, "cold_clear")
	elif air.cloud > 0.5:
		_blend(state, "cloudy")
	else:
		_blend(state, "sunset")


func step(state: WeatherState) -> void:
	if not automatic or state.held or state.time + 1e-8 < deadline:
		return
	var choices: Dictionary = _routes[phase].next
	var total := 0.0
	for weight in choices.values():
		total += weight
	var draw := _random.randf() * total
	for id in choices:
		if choices[id] <= 0:
			continue
		draw -= choices[id]
		if draw <= 0.0:
			_blend(state, id)
			return


func _blend(state: WeatherState, id: String) -> void:
	var route: Dictionary = _routes[id]
	var target: Dictionary = _targets[id]
	# No new strikes in recovery. Already airborne thunder keeps its delay.
	if target.lightning == 0 and state.air.lightning > 0:
		state.adjust({"lightning": 0.0})
	state.adjust(target, route.blend)
	if state.profiles().has(id):
		state.preset = id
	phase = id
	deadline = state.time + route.blend + _random.randf_range(route.stay[0], route.stay[1])


func snapshot() -> Dictionary:
	return {"auto": automatic, "phase": phase, "deadline": deadline, "rng": _random.state}


func restore(data: Dictionary) -> void:
	automatic = data.auto
	phase = data.phase
	deadline = data.deadline
	_random.state = data.rng
