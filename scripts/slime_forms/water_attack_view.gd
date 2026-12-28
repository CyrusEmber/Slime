extends Node3D

## Only the attack samples drive these effects. No collision or damage in the view.
class AimRing extends Node2D:
	var on_target := false
	var recovery := 0.0

	func _draw() -> void:
		var tint := Color("ffdc9d") if on_target else Color("d5f7ff")
		draw_arc(Vector2.ZERO, 9, 0, TAU, 32, Color("172f39bb"), 4.0, true)
		draw_arc(Vector2.ZERO, 9, -PI / 2, TAU * (1.0 - recovery) - PI / 2, 32, tint, 2.0, true)
		draw_circle(Vector2.ZERO, 2.0, tint)


var aim := AimRing.new()
var _stream := MeshInstance3D.new()
var _tube := ImmediateMesh.new()
var _water := StandardMaterial3D.new()
var _foam := StandardMaterial3D.new()
var _ball := SphereMesh.new()
var _spray := ShaderMaterial.new()
var _tip: MeshInstance3D
var _last_drop := -1


func setup(hud: CanvasLayer) -> void:
	hud.add_child(aim)
	_spray.shader = preload("res://assets/shaders/environment/rock_droplet.gdshader")
	_water.albedo_color = Color("52a3fa")
	_water.roughness = 0.12
	_water.rim_enabled = true
	_water.rim = 0.36
	_water.emission_enabled = true
	_water.emission = Color("135fa3")
	_foam.albedo_color = Color("d5f7ff")
	_foam.emission_enabled = true
	_foam.emission = Color("78bfeb")
	_ball.radius = 1.0
	_ball.height = 2.0
	_ball.radial_segments = 18
	_ball.rings = 10
	_stream.mesh = _tube
	add_child(_stream)
	_tip = _drop(self, 0.11)
	stop_whip()


func _drop(host: Node3D, radius: float, foam := false) -> MeshInstance3D:
	var drop := MeshInstance3D.new()
	drop.mesh = _ball
	drop.material_override = _foam if foam else _water
	drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drop.scale = Vector3.ONE * radius
	host.add_child(drop)
	return drop


func _fragment(host: Node3D, radius: float, direction: Vector3) -> MeshInstance3D:
	var bead := _drop(host, radius)
	bead.material_override = _spray
	var up := Vector3.RIGHT if direction == Vector3.DOWN else Vector3.UP
	bead.basis = Basis.looking_at(direction, up).scaled_local(Vector3(0.84, 0.84, 1.42) * radius)
	return bead


func marble(direction: Vector3) -> Node3D:
	var orb := Node3D.new()
	add_child(orb)
	_drop(orb, 0.135)
	_drop(orb, 0.038, true).position = Vector3.UP * 0.092 - direction * 0.09
	for i in 4:
		var bead := _drop(orb, 0.074 - 0.016 * i, i % 2 == 1)
		bead.position = -direction * (0.16 + i * 0.115)
	return orb


func splash(at: Vector3) -> void:
	var spray := Node3D.new()
	add_child(spray)
	spray.global_position = at
	var tween := spray.create_tween().set_parallel()
	for i in 9:
		var axis := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 9.0)
		var end := axis * (0.29 + 0.08 * (i % 3)) + Vector3.UP * (0.15 + 0.19 * (i % 4))
		var bead := _fragment(spray, 0.012 + 0.011 * (i % 3), end)
		tween.tween_property(bead, "position", end, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(bead, "scale", Vector3.ZERO, 0.29).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(spray.queue_free)


func stop_whip() -> void:
	_stream.hide()
	_tip.hide()
	_last_drop = -1


func whip(start: Vector3, end: Vector3, phase: float) -> void:
	_stream.show()
	_tip.show()
	_tip.global_position = end
	_stream.global_position = start
	var reach := end - start
	# Shed small beads along the sweep so a fast strike still reads as an arc.
	var sample := floori(phase * 15.0)
	if sample != _last_drop and reach.length() > 0.95:
		_last_drop = sample
		var bead := _fragment(self, 0.015 + 0.006 * (sample % 3), Vector3.DOWN)
		bead.global_position = start.lerp(end, 0.92)
		var fade := bead.create_tween()
		fade.tween_property(bead, "position:y", bead.position.y - 0.13, 0.16)
		fade.parallel().tween_property(bead, "scale", Vector3.ZERO, 0.16)
		fade.tween_callback(bead.queue_free)
	var side := Vector3.UP.cross(reach).normalized()
	var bend := minf(1.0, reach.length()) * (Vector3.UP * 0.18 + side * (0.47 - phase * 0.94))
	_tube.clear_surfaces()
	# Rings taper from the gel to the rounded tip as the strand stretches.
	for i in 12:
		_tube.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _water)
		for j in 11:
			var angle := j * TAU / 10.0
			var normal := cos(angle) * Vector3.UP + sin(angle) * side
			for k in 2:
				var t := (i + 1 - k) / 12.0
				var center := reach * t + bend * sin(PI * t)
				var radius := 0.068 + 0.14 * pow(1.0 - t, 2) + 0.035 * pow(t, 6)
				_tube.surface_set_normal(normal)
				_tube.surface_add_vertex(center + normal * radius)
		_tube.surface_end()
