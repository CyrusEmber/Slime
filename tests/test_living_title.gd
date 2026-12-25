extends SceneTree

## Observe decisions without choosing a mood, destination or activity for any actor.
const Island := preload("res://scripts/slime_forms/menu_island.gd")


func _initialize() -> void:
	_observe.call_deferred()


func _observe() -> void:
	paused = true
	var title := Island.new()
	root.add_child(title)
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var family := title.family
	var yard := family.nursery
	var invitations := {}
	var activities := {}
	var assembled := false
	var autonomous := true
	var ticks := Engine.physics_ticks_per_second * 60
	await physics_frame
	for tick in ticks:
		await physics_frame
		if yard.social.kind != yard.social.Kind.NONE:
			invitations[yard.social.Kind.keys()[yard.social.kind]] = true
		if yard.game == yard.Game.TOWER:
			assembled = true
		for child in family.residents:
			if not child.brain or not yard.minds.has(child):
				autonomous = false
				continue
			var mind := yard.minds[child]
			activities[yard.Activity.keys()[mind.activity]] = true
			if not child.position.is_finite() or child.adult or child.brain.blackboard.get_var(&"system") != family:
				autonomous = false
	print("Title invitations ", invitations.keys(), " activities ", activities.keys())
	var passed := autonomous and assembled and invitations.size() >= 2 and activities.has("SOCIAL") \
			and activities.has("BALL") and activities.has("NAP") and family.player == null \
			and family.residents.size() == int(family.settings.home_limit) and paused
	title.queue_free()
	await process_frame
	await process_frame
	print("PASS_living_title=", passed)
	quit(0 if passed else 1)
