extends "res://tests/test_build_menu.gd"

const Heat := preload("res://scripts/slime_forms/heat_field.gd")
const Flame := preload("res://tests/test_fire_damage.gd").Flame
const Social := preload("res://scripts/slime_forms/home_social.gd")
const Kind := Social.Kind

var yard: Node3D
var play: Social
var first: Node3D
var second: Node3D


func _run() -> void:
	seed(732)
	if current_scene:
		var course: Node3D = current_scene.get_node("Islet").course
		_check("empty_arrival", course.resources.carried.is_empty() and course.colony.residents.is_empty())
		course.player_state.volume_ratio = course.colony.settings.player_start_volume
	var route: Node3D = _start_at_den(current_scene, "primitive").get_node("Islet").course
	family = route.colony
	bag = route.resources
	yard = family.nursery
	play = yard.social
	await _ticks(18)
	var leader: Node3D = route.player_state
	leader.spawn("primitive", leader.checkpoint + Vector3.LEFT * 7.0)
	first = family.add_resident(family._den)
	second = family.add_resident(family._den)
	await _ticks(25)
	await _play_together()
	await _temperature()
	await _visits(leader)
	await _harvest()
	_case_done(0 if _passed else 1)


# Place individual activity clocks at the next invitation without selecting a game.
func _ready_pair(energy: float) -> void:
	play.release(yard)
	yard._invite_in = 12.0
	play._pause = 0.0
	for child in [first, second]:
		var mind = yard.minds[child]
		yard._start(mind, yard.Activity.WANDER, 5.0)
		mind.goal = mind.feet
		mind.energy = energy


func _play_together() -> void:
	_ready_pair(0.8)
	await _ticks(65)
	_check("nuzzle", play.kind == Kind.NUZZLE and first.mood == yard.Mood.COZY and second.mood == yard.Mood.COZY
			and first.position.distance_to(second.position) < first._radius + second._radius + 0.08)
	_ready_pair(0.58)
	var jumps := [-1, -1]
	for i in 100:
		await physics_frame
		for j in 2:
			var child: Node3D = family.residents[j]
			if jumps[j] < 0 and child.position.y - child._body.scale.y > family._den.y + 0.22:
				jumps[j] = i
	_check("imitate", play.kind == Kind.COPY and jumps[0] >= 0 and jumps[1] > jumps[0] + 8)
	_ready_pair(0.9)
	await _ticks(2)
	_check("cautious_greeting", play.kind == Kind.NUZZLE)
	_ready_pair(0.9)
	var swapped := false
	for i in 225:
		await physics_frame
		if play.kind == Kind.TAG and play.tags >= 2:
			swapped = true
			break
	_check("tag_swap", swapped)
	_ready_pair(0.38)
	play._pause = 0.12
	var sleeper = yard.minds[second]
	yard._start(sleeper, yard.Activity.NAP, 4.0)
	sleeper.goal = sleeper.feet
	await _ticks(80)
	_check("snuggle", play.kind == Kind.SNUGGLE and first.mood == yard.Mood.ASLEEP
			and second.mood == yard.Mood.ASLEEP and first.position.distance_to(second.position) < 0.54)


func _temperature() -> void:
	var field := Heat.new(family.catalog.oil_reaction)
	var center := Vector3(0, 1, 0)
	var flame: Vector3 = center + Vector3.RIGHT * (0.26 + first._radius + 0.09)
	field.add_flame(flame, flame, 0.26, 1.0)
	for child in [first, second]:
		field.sample(child, center, child._radius)
		_check("no_contact", field.power == 0.0)
		child.thermal.sense(field.flame_offset(child, center, child._radius + child.thermal.fire_margin))
		child.thermal.step(8.0, false, 0.016)
	_check("different_reactions", first.thermal.ai.current == &"seek_warmth"
			and second.thermal.ai.current == &"flee_fire" and second.thermal.retreat.x < 0.0)
	# Remove the synthetic perception. The scene's late heat pass must find a real source.
	second.thermal.sense(Vector3.INF)
	second.thermal.step(20.0, false, 0.2)
	var source := Flame.new()
	current_scene.get_node("Islet").add_child(source)
	source.global_position = second._body.global_position + Vector3.BACK * (0.25 + second._radius + 0.09)
	source.add_to_group(Heat.GROUP)
	var before: float = second.position.z
	await _ticks(5)
	_check("escape_interrupt", second.position.z < before and second not in yard.group and play.kind == Kind.NONE)
	source.queue_free()
	await _ticks(14)
	_check("resume", second in yard.group and second.thermal.ai.current == &"normal")
	field.add_flame(center, center, 0.26, 1.0)
	first.thermal.sense(field.flame_offset(first, center, first._radius))
	first.thermal.step(20.0, false, 0.016)
	_check("contact_escape", first.thermal.ai.current == &"flee_fire")
	var spark := Heat.new(family.catalog.oil_reaction)
	spark.add_segment(center, center, 0.05, 1.0, null, true)
	spark.sample(first, center, first._radius)
	_check("spark_contact", spark.power > 0.0 and not spark.flame_offset(first, center, first._radius).is_finite())
	await _ticks(18)


func _visits(leader: Node3D) -> void:
	_ready_pair(0.8)
	leader.spawn("primitive", leader.checkpoint)
	await _ticks(12)
	_check("welcome", play.kind == Kind.GREET and play.members.size() == 1
			and yard.visitor != null and yard.visitor not in play.members)
	if not yard.visitor:
		return
	var fallen: Node3D = yard.visitor
	var peer: Node3D = second if fallen == first else first
	yard._start(yard.minds[fallen], yard.Activity.DAZED, 0.58)
	await _ticks(54)
	_check("comfort", play.kind == Kind.COMFORT and play.partner == fallen and peer.mood == yard.Mood.COZY)
	await _ticks(42)
	_check("recover", play.kind != Kind.COMFORT and yard.minds[fallen].activity != yard.Activity.DAZED)
	leader.spawn("primitive", leader.checkpoint + Vector3.LEFT * 7.0)
	await _ticks(65)


func _harvest() -> void:
	var field: Node3D = family.foraging
	_ready_pair(0.85)
	# A saved adult can be smaller than the growth cap after a burn.
	first.adult = true
	first.thermal.step(-8.0, false, 0.016)
	_check("restored_adult", first.thermal.ai.current == &"normal")
	first.adult = false
	first.grow(family.settings.initial_limit - first.volume)
	first.thermal.step(-8.0, false, 0.016)
	_check("adult_cold", first.thermal.ai.current == &"normal")
	# Leave a normal late rabbit round to the worker.
	if field.fruit and field._available(field.fruit):
		_check("clear_crop", bag.collect_item(field.fruit))
		await _ticks(2)
	if not field._late:
		field._regrow = 0.02
		await _ticks(3)
		if field.fruit:
			_check("early_crop", bag.collect_item(field.fruit))
			await _ticks(2)
	field._regrow = 0.02
	play._pause = 0.0
	await _ticks(6)
	var fruit: Node3D = field.fruit
	_check("trail", play.kind == Kind.TRAIL and play.partner == first and play.members == [second])
	var shared := false
	for i in 690:
		await physics_frame
		if play.kind == Kind.SHARE and field.cargo == fruit and first not in play.members:
			shared = true
		if field.reserve:
			break
	_check("share", shared and is_instance_valid(fruit) and field.reserve == fruit and fruit in bag.loose
			and fruit not in bag.carried and family.outing.cargo.is_empty())
