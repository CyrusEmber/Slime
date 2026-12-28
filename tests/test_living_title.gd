extends SceneTree

## Observe decisions without choosing a mood, destination or activity for any actor.
const WorldLoad := preload("res://scripts/gen/world_load.gd")
const Island := preload("res://scripts/slime_forms/menu_island.gd")


func _initialize() -> void:
	_observe.call_deferred()


func _observe() -> void:
	var scheduler := WorldLoad.new()
	root.add_child(scheduler)
	scheduler.open("user://title_test_%d" % OS.get_process_id())
	var menu := scheduler.menu
	var title: Island = menu.get_node("EmberIsland")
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
	var original_fps := Engine.max_fps
	menu.show_page(menu.Page.NEW)
	menu._select(0)
	await process_frame
	await process_frame
	var loading: bool = not is_instance_valid(title) and paused and root.disable_3d \
			and Engine.max_fps == original_fps \
			and menu.page == menu.Page.LOADING and menu._status.is_visible_in_tree() \
			and menu.find_children("*", "Button", true, false).is_empty()
	var language := root.get_node("Language")
	language.set_language("en", false)
	await process_frame
	var english: String = menu._status.text
	language.set_language("zh_CN", false)
	await process_frame
	loading = loading and english.contains("Island") and menu._status.text != english
	menu.retry(true)
	loading = loading and Engine.max_fps == original_fps and menu.has_node("EmberIsland") and menu.can_process() \
			and menu.page == menu.Page.HOME and menu._status.visible
	menu.busy()
	scheduler.queue_free()
	await process_frame
	await process_frame
	passed = passed and loading and not root.disable_3d and Engine.max_fps == original_fps
	print("PASS_living_title=", passed)
	quit(0 if passed else 1)
