extends SceneTree

const Graphics := preload("res://scripts/render/game_graphics.gd")
const Rig := preload("res://scripts/render/islet_sunset.gd")
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	print("PASS_", label, "=", ok)
	failed = failed or not ok


func _choose(button: OptionButton, index: int) -> void:
	button.select(index)
	button.item_selected.emit(index)


func _run() -> void:
	var scratch := DirAccess.create_temp("slime-graphics")
	if not scratch:
		quit(1)
		return
	var path := scratch.get_current_dir().path_join("graphics.cfg")
	var view := SubViewport.new()
	view.size = Vector2i(3840, 2160)
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(view)
	var rig := Rig.new()
	view.add_child(rig)
	var sun := DirectionalLight3D.new()
	rig._sun = sun
	rig.add_child(sun)
	var row := Graphics.new()
	view.add_child(row)
	row.profile_path = path
	row.setup(rig)
	_check("graphics_defaults", view.msaa_3d == Viewport.MSAA_4X and view.scaling_3d_scale == 1.0
			and sun.shadow_enabled and sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			and sun.directional_shadow_max_distance == 30.0 and not FileAccess.file_exists(path))
	var scale := row.get_node("RenderScale") as OptionButton
	var shadows := row.get_node("Shadows") as OptionButton
	_choose(scale, 2)
	_check("internal_resolution", view.size == Vector2i(3840, 2160) and scale.text.contains("2560×1440")
			and is_equal_approx(view.scaling_3d_scale, 2.0 / 3.0))
	view.size = Vector2i(1920, 1080)
	_check("resize_label", scale.text.contains("1280×720"))
	_choose(row.get_node("MSAA"), Viewport.MSAA_2X)
	_choose(shadows, Rig.Shadows.OFF)
	_check("shadows_off", not sun.shadow_enabled and view.msaa_3d == Viewport.MSAA_2X)
	_choose(shadows, Rig.Shadows.LOW)
	_check("low_shadows", sun.shadow_enabled and sun.directional_shadow_max_distance == 18.0
			and is_equal_approx(sun.directional_shadow_split_1 * sun.directional_shadow_max_distance, 8.1))
	_choose(shadows, Rig.Shadows.HIGH)
	_check("original_shadows", sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			and sun.directional_shadow_max_distance == 30.0 and is_equal_approx(sun.directional_shadow_split_1, 0.1))
	row.free()
	_check("restore_viewport", view.msaa_3d == Viewport.MSAA_DISABLED and view.scaling_3d_scale == 1.0)
	row = Graphics.new()
	view.add_child(row)
	row.profile_path = path
	row.setup(rig)
	_check("reload_graphics", view.msaa_3d == Viewport.MSAA_2X and is_equal_approx(view.scaling_3d_scale, 2.0 / 3.0)
			and row.get_node("Shadows").selected == Rig.Shadows.HIGH)
	view.free()
	quit(int(failed))
