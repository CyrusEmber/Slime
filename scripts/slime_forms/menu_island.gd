extends TextureRect

## Only the observer and its own live island advance while the playable world is paused.
const Coast := preload("res://scripts/slime_forms/ember_coast.gd")
const Family := preload("res://scripts/slime_forms/ember_family.gd")
const SHADE := preload("res://assets/shaders/title/shade.gdshader")
var view := SubViewport.new()
var coast := Coast.new()
var family := Family.new()
var _camera := Camera3D.new()
var _parent_view: Viewport
var _disabled := false


func _ready() -> void:
	name = "EmberIsland"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	process_mode = Node.PROCESS_MODE_ALWAYS
	view.world_3d = World3D.new()
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.gui_disable_input = true
	view.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	add_child(view)
	texture = view.get_texture()
	_parent_view = get_viewport()
	_disabled = _parent_view.disable_3d
	_parent_view.disable_3d = true
	view.add_child(_camera)
	_camera.position = Coast.CENTER + Vector3(-1.03, 1.03, 3.66)
	_camera.rotation.x = -0.056
	_camera.near = 0.14
	_camera.far = 500.0
	_camera.make_current()
	resized.connect(_fit)
	_fit()
	view.add_child(coast)
	coast.build(_camera)
	view.add_child(family)
	family.build(Coast.CENTER, coast.air.air)
	var shade := ColorRect.new()
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fade := ShaderMaterial.new()
	fade.shader = SHADE
	shade.material = fade
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _exit_tree() -> void:
	if is_instance_valid(_parent_view):
		_parent_view.disable_3d = _disabled


func _fit() -> void:
	var frame := size if size.x >= 2 and size.y >= 2 else get_viewport_rect().size
	view.size = Vector2i(frame)
	var narrow := frame.aspect() < 16.0 / 9.0
	_camera.keep_aspect = Camera3D.KEEP_WIDTH if narrow else Camera3D.KEEP_HEIGHT
	_camera.fov = 68.62 if narrow else 42.0
