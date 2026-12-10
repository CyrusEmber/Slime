extends SceneTree

## Check ripple amplitude scaling and decay in the headless field.

const Ripples = preload("res://scripts/environment/water_ripples.gd")
const RES := 64
const EXTENT := 16.0

func _initialize() -> void:
	print("=== TEST: ripple field ===")
	var low := _run(0.0033)
	var high := _run(0.0100)
	var ratio := high / maxf(low, 1e-12)
	print("peak_low=%.6f peak_high=%.6f ratio=%.3f" % [low, high, ratio])
	var ok_ratio := absf(ratio - 3.0) / 3.0 < 0.15
	print("PASS_ratio=%s (3:1 within 15%%)" % str(ok_ratio))

	var decayed := _run_decay()
	print("decay_peak_late=%.6f" % decayed)
	var ok_decay := decayed < 0.05
	print("PASS_decay=%s (late peak < 0.05)" % str(ok_decay))

	quit(0 if ok_ratio and ok_decay else 1)

func _make() -> Node:
	var field := Ripples.new()
	field.configure({"resolution": RES, "extent_m": EXTENT, "damping": 0.985, "speed": 1.35})
	field.follow(Vector2.ZERO)
	field.add_source(Vector2.ZERO, 0.4, 1.0)
	return field

func _run(amplitude: float) -> float:
	var field := Ripples.new()
	field.configure({"resolution": RES, "extent_m": EXTENT, "damping": 0.985, "speed": 1.35})
	field.follow(Vector2.ZERO)
	field.add_source(Vector2.ZERO, 0.4, amplitude)
	for i in 12:
		field.call("_step")
	var peak := float(field.call("peak"))
	field.free()
	return peak

func _run_decay() -> float:
	var field := _make()
	field.call("_step")
	var first := float(field.call("peak"))
	for i in 299:
		field.call("_step")
	var late := float(field.call("peak"))
	field.free()
	print("decay_first=%.6f decay_late=%.6f" % [first, late])
	return late
