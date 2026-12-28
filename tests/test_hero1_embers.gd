extends "res://tests/batch_case.gd"

## Exercise the real particle emitters without the character GLBs.
const Vespers := preload("res://scripts/hero1/hero1_vespers.gd")
const Sunset := preload("res://scripts/hero1/hero1_sunset.gd")


class Wearer extends Node3D:
	var sword := Node3D.new()
	var wearable := preload("res://scripts/hero1/hero1_necklace.gd").new()

	func _init() -> void:
		var torso := Node3D.new()
		torso.name = "Torso"
		add_child(torso)
		torso.add_child(sword)
		add_child(wearable)


func _initialize() -> void:
	var before := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var actor := Wearer.new()
	var rejected := not actor.wearable.fit(Node3D.new())
	Vespers.add_ash(actor.sword)
	var swing := Sunset.new(actor, false)
	swing._start_trail()
	var ok := _check(actor.sword)
	actor.free()
	if not rejected or Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) > before:
		push_error("Failed necklace fitting left orphan nodes")
		_case_done(1)
		return
	if not ok:
		push_error("Expected separate blade mist, world-space ash and a single burst")
	else:
		print("PASS_hero1_embers=true")
	_case_done(0 if ok else 1)


func _check(sword: Node3D) -> bool:
	var mist := sword.get_node_or_null("BladeMist") as GPUParticles3D
	var idle := sword.get_node_or_null("Ash") as GPUParticles3D
	var burst := sword.get_node_or_null("ShedAsh") as GPUParticles3D
	if not mist or not idle or not burst or not mist.local_coords or not mist.emitting:
		return false
	var haze := mist.material_override as ShaderMaterial
	if not haze or not haze.get_shader_parameter("fire_noise") or mist.amount >= idle.amount \
			or not mist.process_material.get_shader_parameter("mist"):
		return false
	for chips: GPUParticles3D in [idle, burst]:
		if chips.local_coords or chips.amount % 2 != 0 or chips.process_material.get_shader_parameter("mist"):
			return false
	return idle.amount == 320 and burst.amount == 410 and burst.one_shot and not idle.one_shot \
			and not idle.process_material.get_shader_parameter("sweep") \
			and burst.process_material.get_shader_parameter("sweep")
