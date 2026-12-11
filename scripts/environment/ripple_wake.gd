extends RefCounted

## Emits overlapping wake samples from a body moving horizontally in water.
var _emit: Callable
var _interval: float
var _min_speed: float
var _radius: float
var _amplitude: float
var _elapsed := 0.0


func _init(field: Node, config: Dictionary, emit_sample := Callable()) -> void:
	_emit = emit_sample if emit_sample.is_valid() else Callable(field, "add_wake")
	_interval = maxf(float(config.get("interval_s", 0.1)), 0.01)
	_min_speed = float(config.get("min_speed_mps", 0.15))
	_radius = float(config.get("radius_m", 0.12))
	_amplitude = float(config.get("amplitude", 0.35))


func step(delta: float, at: Vector2, velocity: Vector2, afloat: bool) -> void:
	if not afloat or velocity.length_squared() <= _min_speed * _min_speed:
		_elapsed = 0.0
		return
	_elapsed += delta
	while _elapsed + 1e-9 >= _interval:
		_elapsed = maxf(0.0, _elapsed - _interval)
		_emit.call(at - velocity * _elapsed, velocity, _radius, _amplitude)
