extends SceneTree

const Quality := preload("res://scripts/render/frame_quality.gd")
var _ok := true
var _controller := Quality.new()


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, result: bool) -> void:
	print("PASS_", label, "=", result)
	_ok = _ok and result


func _feed(ms: float, count: int) -> Array:
	var transitions := []
	for i in count:
		if _controller.sample(ms):
			transitions.append([i + 1, snappedf(_controller.scale(), 0.001), _controller.samples()])
	return transitions


func _run() -> void:
	var tick_rate := Engine.physics_ticks_per_second
	var clock := Engine.time_scale
	var msaa := Viewport.MSAA_4X
	_controller.configure(Quality.Mode.BOTH, 1.0, msaa, 2160, true, false)
	for i in 40:
		_feed(18.0 if i % 2 else 15.0, Quality.WINDOW)
	_check("hysteresis", _controller.changes == 0 and _controller.scale() == 1.0)
	_feed(10000.0, 1)
	_feed(15.0, 59)
	_check("outlier", _controller.changes == 0)
	_controller.forget_load()
	var overload := _feed(24.0, 600)
	var interval := Quality.SETTLE + Quality.WINDOW * Quality.DOWN
	_check("steps", overload.size() == 4 and overload.front()[0] == interval and overload.back()[0] == interval * 4)
	_check("floor", is_equal_approx(_controller.scale(), 2.0 / 3.0) and _controller.samples() == Viewport.MSAA_2X)
	# End on a full measurement window, including the previous settling time.
	_check("stable", _feed(15, 615).is_empty())
	var recovery := _feed(8.0, 1050)
	_check("recover", recovery.size() == 4 and recovery.front()[0] == Quality.UP * Quality.WINDOW
			and _controller.scale() == 1.0 and _controller.samples() == msaa)
	print("QUALITY overload=", overload, " recovery=", recovery)
	_controller.configure(Quality.Mode.RESOLUTION, 0.75, msaa, 1080, true, false)
	_check("resolution_only", _feed(32, 1200).size() == 1 and _controller.samples() == msaa)
	_controller.configure(Quality.Mode.RESOLUTION, 1.0, msaa, 720, true, false)
	_check("low_resolution", _feed(32, 1200).is_empty() and _controller.scale() == 1.0)
	_controller.configure(Quality.Mode.QUALITY, 1.0, msaa, 2160, true, false)
	_check("quality_only", _feed(32, 1200).size() == 1 and _controller.scale() == 1.0)
	_controller.configure(Quality.Mode.BOTH, 0.5, Viewport.MSAA_DISABLED, 2160, true, false)
	_check("manual_floor", _feed(32, 900).is_empty() and _controller.scale() == 0.5
			and _controller.samples() == Viewport.MSAA_DISABLED)
	_controller.configure(Quality.Mode.TEMPORAL_AUTO, 1.0, msaa, 2160, true, false)
	_check("temporal", _controller.temporal and _controller.scale() == 0.75 and _feed(28, 600).size() == 2)
	_controller.configure(Quality.Mode.TEMPORAL, 0.67, msaa, 2160, false, false)
	_check("unsupported", not _controller.temporal and _controller.scale() == 1.0 and not _controller.automatic)
	_controller.configure(Quality.Mode.TEMPORAL_AUTO, 1.0, msaa, 2160, true, true)
	_check("fixed_4k", not _controller.temporal and _feed(32, 1200).is_empty() and _controller.scale() == 1.0)
	_controller.configure(Quality.Mode.BOTH, 0.75, msaa, 2160, true, false)
	_feed(28.0, 130)
	_feed(NAN, 80)
	_feed(0.0, 100)
	_check("no_timestamps", not _controller.automatic and _controller.scale() == 0.75 and _controller.samples() == msaa)
	_check("physics", Engine.physics_ticks_per_second == tick_rate and Engine.time_scale == clock)
	print("PASS_frame_quality=", _ok)
	quit(0 if _ok else 1)
