extends Node3D
## Keep gameplay state and the anchor independent of the optional debug mesh.
const GROUP := &"overhead_text"
const ENABLED := &"debug_overhead"

var label: Label3D
var text := "":
	set(value):
		text = value
		if label:
			label.text = value
var modulate := Color.WHITE:
	set(value):
		modulate = value
		if label:
			label.modulate = value
var outline_modulate := Color.BLACK:
	set(value):
		outline_modulate = value
		if label:
			label.outline_modulate = value
var font_size := 32
var outline_size := 12
var pixel_size := 0.005
var visibility_range_end := 0.0


func _enter_tree() -> void:
	add_to_group(GROUP)
	var host := get_parent()
	while host:
		if host.has_meta(ENABLED):
			# Some generators finish styling the anchor after add_child().
			_sync.call_deferred(host)
			break
		host = host.get_parent()


func _sync(host: Node) -> void:
	if is_instance_valid(host) and host.has_meta(ENABLED) and host.is_ancestor_of(self):
		request_debug(host)


func request_debug(host: Node) -> void:
	var scheduler := host.get_node_or_null("WorldLoad")
	if not host.has_meta(ENABLED):
		set_debug(false)
	elif scheduler:
		scheduler.queue_setup(_create_if_enabled.bind(host))
	else:
		set_debug(true)


func _create_if_enabled(host: Node) -> void:
	if is_instance_valid(host) and host.has_meta(ENABLED) and host.is_ancestor_of(self):
		set_debug(true)


func set_debug(enabled: bool) -> void:
	if not enabled:
		if label:
			remove_child(label)
			label.queue_free()
			label = null
		return
	if label or not is_inside_tree():
		return
	label = Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.text = text
	label.font_size = font_size
	label.outline_size = outline_size
	label.modulate = modulate
	label.outline_modulate = outline_modulate
	label.pixel_size = pixel_size
	label.visibility_range_end = visibility_range_end
	add_child(label)
