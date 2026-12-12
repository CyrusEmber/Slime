extends SceneTree

## Exercise the generated playable scene and drop its actual Jolt rigid body.
const PLAYABLE := preload("res://scenes/play_test.tscn")
const REVIEW := preload("res://scenes/pcg_test.tscn")
var log_body: RigidBody3D
var spawn: Vector3
var elapsed := 0.0
var last_unsettled := 0.0
var max_drift := 0.0
var rest_pitch := 0.0
var level: float


func _initialize() -> void:
	_setup.call_deferred()


func _setup() -> void:
	var review := REVIEW.instantiate()
	root.add_child(review)
	var review_clean := not review.has_node("Driftwood")
	review.free()
	var entry := PLAYABLE.instantiate()
	var scene := entry.get_node("Islet")
	root.add_child(entry)
	log_body = scene.get_node_or_null("Driftwood") as RigidBody3D
	if log_body == null or not review_clean:
		push_error("Expected one rigid log in the playable scene and none in the review scene.")
		quit(1)
		return
	# Ripple rendering and emitter updates are irrelevant to log buoyancy.
	scene.get_node("Ripples").set_process(false)
	level = root.get_node("WaterSettings").water["level"]
	spawn = log_body.global_position
	if scene.height_at(spawn.x, spawn.z) >= level - log_body.RADIUS:
		push_error("Log spawned on the bed.")
		quit(1)
		return
	log_body.position.y = level + 0.3
	log_body.rotation = Vector3(deg_to_rad(18.0), 0.0, deg_to_rad(6.0))


func _physics_process(delta: float) -> bool:
	if log_body == null:
		return false
	elapsed += delta
	var pitch := absf(rad_to_deg(asin(clampf(log_body.global_basis.z.y, -1.0, 1.0))))
	if log_body.linear_velocity.length() >= 0.05 or log_body.angular_velocity.length() >= 0.1:
		last_unsettled = elapsed
	if elapsed >= 2.0:
		var offset := log_body.global_position - spawn
		max_drift = maxf(max_drift, Vector2(offset.x, offset.z).length())
		rest_pitch = maxf(rest_pitch, pitch)
	if elapsed < 12.0:
		return false
	var y := log_body.global_position.y - level
	var ok: bool = last_unsettled <= 2.0 and rest_pitch < 35.0 and max_drift < 0.5 and absf(y) < log_body.RADIUS
	print("last_unsettled_s=%.3f max_rest_pitch_deg=%.2f drift_m=%.3f surface_offset_m=%.3f" % [last_unsettled, rest_pitch, max_drift, y])
	print("PASS_driftwood=", ok)
	quit(0 if ok else 1)
	return true
