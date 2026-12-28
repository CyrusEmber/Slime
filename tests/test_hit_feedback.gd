extends "res://tests/slime_physics_fixture.gd"

const Burst := preload("res://scripts/slime_forms/impact_burst.gd")


func _run() -> void:
	var feedback := preload("res://scripts/slime_forms/hit_feedback.gd").new()
	root.add_child(feedback)
	var form := WaterForm.new()
	form.setup(Profiles.load_form("primitive"), Vector3.UP * 5.0, Vector3.ZERO, 1.0, {})
	root.add_child(form)
	var slime: SoftBody3D = form.get_node("Slime")
	var target := Node3D.new()
	root.add_child(target)
	var other := Node3D.new()
	root.add_child(other)
	var events := []
	feedback.hit.connect(func(kind, source, victim, point, direction, magnitude):
		events.append([kind, source, victim, point, direction, magnitude]))
	await _ticks(5)
	var point: Vector3 = slime.body_center()
	var surface: PackedVector3Array = slime.body_surface_points()
	slime.apply_central_impulse(Vector3.RIGHT * slime.total_mass * 3.0)
	feedback.report(&"pounce", slime, target, point, Vector3.RIGHT, 2.3)
	_check(events == [[&"pounce", slime, target, point, Vector3.RIGHT, 2.3]], "one_contact")
	var burst := feedback.get_child(0) as Burst
	_check(feedback.get_child_count() == 1 and burst.global_position == point
			and -burst.global_basis.z == Vector3.RIGHT and burst.get_child_count() > 0, "pounce_burst")
	await _ticks(1)
	_check(not target.can_process() and other.can_process(), "participants_only")
	feedback.report(&"pounce", slime, target, point, Vector3.RIGHT, 0.2)
	await _ticks(1)
	target.free()
	await _ticks(2)
	_check(surface == slime.body_surface_points() and feedback.is_stopped(slime), "four_ticks")
	await _ticks(1)
	_check(not feedback.is_stopped(slime) and slime.is_physics_processing(), "overlap_expires")
	_check(slime.body_center().x > point.x + 0.03, "impulse_preserved")
	_check(burst.global_position == point and burst.can_process(), "burst_stays_at_contact")
	await _ticks(24)
	_check(feedback.get_child_count() == 0, "burst_expires")
	feedback.report(&"marble", slime, other, point, Vector3.RIGHT, 1.0)
	await _ticks(1)
	_check(not feedback.is_stopped(slime) and other.can_process(), "projectile_no_hold")
	_check(feedback.get_child_count() == 0, "no_primitive_burst_on_marble")
	feedback.report(&"arrow_counter", slime, other, point, Vector3.UP, 0.5)
	await _ticks(1)
	var arrow := feedback.get_child(0) as Burst
	_check(feedback.get_child_count() == 1 and not feedback.is_stopped(slime) and not feedback.is_stopped(other)
			and arrow.kind == &"arrow_counter" and arrow._glint.light_energy > 0.0
			and arrow._drops.visible_instance_count > 0, "arrow_flash_without_hold")
	feedback.report(&"counter", slime, other, point, Vector3.RIGHT, 1.0)
	await _ticks(1)
	_check(feedback.get_child_count() == 2 and feedback.is_stopped(slime), "melee_flash_with_hold")
	feedback.free()
	_check(slime.is_physics_processing() and other.can_process(), "teardown_restores")
	_case_done(1 if _failed else 0)
