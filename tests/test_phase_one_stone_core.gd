extends SceneTree

const StoneCore := preload("res://scripts/slime_forms/stone_core.gd")
const StoneProfilePath := "res://data/slime_forms/stone.json"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var profile: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(StoneProfilePath))
	var visual: Dictionary = profile.visual
	var blink: Dictionary = visual.blink.duplicate()
	var impact: Dictionary = visual.impact.duplicate()
	blink.interval_max_s = blink.interval_min_s
	impact.cooldown_s = float(impact.compress_s) + 0.05
	var valid := StoneCore.invalid_field(visual.core, blink, impact).is_empty()
	var bad_impact: Dictionary = impact.duplicate()
	bad_impact.full_speed_mps = bad_impact.threshold_mps
	var invalid := StoneCore.invalid_field(visual.core, blink, bad_impact) == "impact.full_speed_mps"
	var initial_radius := 0.46
	var resized_radius := 0.32
	var core := StoneCore.new()
	core.setup(visual.core, blink, impact, initial_radius)
	var gel := core.get_node("Gel") as MeshInstance3D
	var material := gel.material_override as ShaderMaterial
	var gel_radius: float = initial_radius * visual.core.radius_ratio

	core._process(float(blink.interval_min_s + blink.close_s))
	var closed: float = material.get_shader_parameter("eye_open")
	core._process(float(blink.hold_s + blink.open_s) + 0.001)
	var reopened: float = material.get_shader_parameter("eye_open")
	var blink_ok := is_equal_approx(closed, blink.closed_height_ratio) and is_equal_approx(reopened, 1.0)

	core.rebound(Vector3.RIGHT, float(impact.threshold_mps) * 0.5)
	core._process(float(impact.compress_s))
	var rejects_light_contact := is_equal_approx(gel.basis.x.length(), gel_radius)
	core.rebound(Vector3.RIGHT, float(impact.full_speed_mps))
	core._process(float(impact.compress_s))
	var peak_scale := gel.basis.x.length() / gel_radius
	var axis_ok := is_equal_approx(peak_scale, 1.0 - float(impact.max_compression))
	axis_ok = axis_ok and is_equal_approx(gel.basis.y.length(), gel_radius)

	var snapshot := core.capture_state()
	core.rebound(Vector3.UP, float(impact.full_speed_mps))
	var cooldown_ok := snapshot == core.capture_state()
	var resized := StoneCore.new()
	resized.setup(visual.core, blink, impact, resized_radius)
	resized.restore_state(snapshot)
	var resized_gel := resized.get_node("Gel") as MeshInstance3D
	var resized_gel_radius: float = resized_radius * visual.core.radius_ratio
	var restore_ok := snapshot == resized.capture_state()
	restore_ok = restore_ok and is_equal_approx(resized_gel.basis.x.length() / resized_gel_radius, peak_scale)
	resized._process(float(impact.release_s))
	var overshoot := resized_gel.basis.x.length() / resized_radius
	var expected_overshoot: float = visual.core.radius_ratio * (1.0 + impact.max_compression * impact.rebound_fraction)
	var envelope_ok := is_equal_approx(overshoot, expected_overshoot) and overshoot <= StoneCore.CORE_ENVELOPE_RATIO + 0.00001
	resized._process(float(impact.settle_s) + 0.001)
	var recovery_ok := resized_gel.basis.is_equal_approx(Basis.from_scale(Vector3.ONE * resized_gel_radius))

	core.free()
	resized.free()
	print("stone_core blink_closed=%.3f blink_reopened=%.3f peak_axis_scale=%.3f envelope_ratio=%.3f state_restored=%s" % [closed, reopened, peak_scale, overshoot, str(restore_ok)])
	var passed := valid and invalid and blink_ok and rejects_light_contact and axis_ok
	passed = passed and cooldown_ok and restore_ok and envelope_ok and recovery_ok
	print("PASS_phase_one_stone_core=%s" % str(passed))
	quit(0 if passed else 1)
