extends RefCounted

## Per-view inputs. Mesh receivers use Forward+ scene colour and depth directly.
const CAPACITY := 4
const MAX_INPUTS := 32  # One visited bit per contributor.
const GROUP := &"optical_layers"
const AIR_GROUP := &"air_attachments"
const LIT_AIR_GROUP := &"air_shadow_receivers"
const AIR_MASK := 1 << 19
# Keep the view warm for bobbing near the waterline. Ambient effects can
# remain registered for the whole world, even when this view is dry.
const AIR_IDLE_MS := 10000
const AIR_WATERLINE_MS := 500
const AIR_AWAY_MS := 1500
const AIR_AWAY_SQ := 64.0 * 64.0
const IDLE_SIZE := Vector2i(2, 2)  # Minimum target, never submitted for a draw.
const WARM_SIZE := Vector2i(128, 72)
var _air_view: SubViewport
var _air_camera: Camera3D
var _air_depth: RefCounted
var _air_unlit := false
var _allow_unlit := true
var _release_idle := OS.get_environment("SLIME_AIR_RELEASE") != "0"
var _keep_waterline := OS.get_environment("SLIME_AIR_WATERLINE") != "0"
var _air_last_use := 0
var overflow := 0
var _data := PackedVector4Array()


# The material holds animation parameters. The resolver draws the curved
# surface, so its proxy must never also draw a flat rectangle.
static func lens_error(mesh: MeshInstance3D) -> String:
	if not mesh.mesh:
		return "missing lens coverage mesh"
	var material := mesh.material_override as ShaderMaterial
	if not material or not material.shader:
		return "missing lens shader"
	var radius = material.get_shader_parameter("radius")
	if not radius is float or not is_finite(radius) or radius <= 0.0:
		return "missing positive radius for " + material.shader.resource_path
	return ""


static func register_lens(mesh: MeshInstance3D) -> bool:
	var error := lens_error(mesh)
	if not error.is_empty():
		push_error(str(mesh) + ": " + error)
		return false
	var material := mesh.material_override as ShaderMaterial
	var defaults := {"motion": Vector4.ZERO, "eyes": Vector2.ZERO, "look": Vector3.FORWARD,
			"pulse": 0.0, "roll": 0.0, "arc": 0.0, "breath": 1.0, "magnification": 1.0}
	for key in defaults:
		if material.get_shader_parameter(key) == null:
			material.set_shader_parameter(key, defaults[key])
	mesh.set_meta(&"optical_fallback_layers", mesh.layers)
	mesh.layers = 0
	mesh.add_to_group(GROUP)
	return true


## A receiver opts out only if its material never reads a shadow map.
static func register_air(geometry: GeometryInstance3D, unshaded := false) -> void:
	geometry.layers = AIR_MASK
	geometry.add_to_group(AIR_GROUP)
	if not unshaded:
		geometry.add_to_group(LIT_AIR_GROUP)


# Transparent attachments cannot be read from the opaque screen copy.
# Keep the opaque depth for particle testing and plume ray termination.
class ClearAir extends CompositorEffect:
	func _init() -> void:
		effect_callback_type = EFFECT_CALLBACK_TYPE_PRE_TRANSPARENT

	func _render_callback(_type: int, data: RenderData) -> void:
		var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
		var rd := RenderingServer.get_rendering_device()
		var framebuffer := rd.framebuffer_create([buffers.get_color_layer(0)])
		rd.draw_list_begin(framebuffer, RenderingDevice.DRAW_CLEAR_COLOR_0, PackedColorArray([Color.TRANSPARENT]))
		rd.draw_list_end()
		rd.free_rid(framebuffer)


func _air_cold(camera: Camera3D, near_waterline: bool) -> bool:
	if not _release_idle or _air_view.size == IDLE_SIZE:
		return false
	var age := Time.get_ticks_msec() - _air_last_use
	if age < AIR_AWAY_MS:
		return false
	if camera.get_camera_transform().origin.distance_squared_to(_air_camera.global_position) > AIR_AWAY_SQ:
		return true
	# Only a real submission resets the clock. Never extend a warmup or
	# retain a mismatched target across a resolution change.
	if age < AIR_IDLE_MS:
		return false
	return not (_keep_waterline and near_waterline and age < AIR_IDLE_MS + AIR_WATERLINE_MS
			and _air_view.size != WARM_SIZE
			and _air_view.size == Vector2i(camera.get_viewport().get_visible_rect().size))


## One unpublished pass behind the loading screen. A real wet view always
## takes priority, including when loading a save at the waterline.
func warm_air(owner: Node, camera: Camera3D, surface: ShaderMaterial) -> bool:
	if _air_view or not owner.get_tree().has_group(AIR_GROUP) or not camera \
			or OS.get_environment("SLIME_AIR_WARMUP") == "0":
		return false
	_submit_air(owner, camera, surface, WARM_SIZE)
	return true


func prepare_air(owner: Node, camera: Camera3D, surface: ShaderMaterial, wet_view: bool,
		near_waterline := false) -> void:
	var active := false
	if wet_view:
		var view := camera.get_camera_transform().affine_inverse()
		for effect: GeometryInstance3D in owner.get_tree().get_nodes_in_group(AIR_GROUP):
			if effect.get_viewport() != camera.get_viewport() or not effect.is_visible_in_tree():
				continue
			if effect is MultiMeshInstance3D and effect.multimesh \
					and (effect.multimesh.visible_instance_count == 0 or effect.multimesh.instance_count == 0):
				continue
			var center := view * effect.global_position
			var extent := effect.global_basis.get_scale().abs().length()
			if -center.z + extent > camera.near:
				active = true
				break
	surface.set_shader_parameter("air_active", active)
	if not active:
		if _air_view and not owner.get_tree().has_group(AIR_GROUP):
			surface.set_shader_parameter("air_color", null)
			_air_depth = null
			_air_view.queue_free()
			_air_camera = null
			_air_view = null
			_air_unlit = false
		elif _air_view and _air_cold(camera, near_waterline):
			# Drop the large unused buffers without changing camera identity or
			# viewport order. Restore the full size before the next submission.
			_air_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
			_air_view.size = IDLE_SIZE
		return
	_submit_air(owner, camera, surface, Vector2i(camera.get_viewport().get_visible_rect().size))


func _submit_air(owner: Node, camera: Camera3D, surface: ShaderMaterial, size: Vector2i) -> void:
	_air_last_use = Time.get_ticks_msec()
	if not _air_view:
		_air_view = SubViewport.new()
		_air_view.name = "TransmittedAttachments"
		_air_view.use_hdr_2d = true
		_air_view.transparent_bg = true
		_air_view.canvas_cull_mask = 0
		_air_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		owner.add_child(_air_view)
		_air_camera = Camera3D.new()
		_air_camera.cull_mask = AIR_MASK | 1
		_air_camera.compositor = Compositor.new()
		_air_camera.compositor.compositor_effects = [ClearAir.new()]
		_air_camera.environment = Environment.new()
		_air_camera.environment.background_mode = Environment.BG_COLOR
		_air_view.add_child(_air_camera)
		# Only this camera clears opaque colour before drawing transparent
		# particles. Keep the ordinary path for screen readers and older builds.
		if ClassDB.class_exists(&"SlimeAirView") and OS.get_environment("SLIME_AIR_DEPTH") != "0":
			_air_depth = ClassDB.instantiate(&"SlimeAirView")
			_allow_unlit = OS.get_environment("SLIME_AIR_SHADOWS") != "1"
			_air_unlit = _allow_unlit and not owner.get_tree().has_group(LIT_AIR_GROUP)
			_air_depth.set_viewport(_air_view.get_viewport_rid(), _air_unlit)
		surface.set_shader_parameter("air_color", _air_view.get_texture())
	elif _air_depth and _allow_unlit:
		var unlit := not owner.get_tree().has_group(LIT_AIR_GROUP)
		if _air_unlit != unlit:
			_air_unlit = unlit
			_air_depth.set_viewport(_air_view.get_viewport_rid(), unlit)
	if _air_view.size != size:
		_air_view.size = size
	_air_camera.keep_aspect = camera.keep_aspect
	_air_camera.set_perspective(camera.fov, camera.near, camera.far)
	_air_camera.global_transform = camera.get_camera_transform()
	_air_view.render_target_update_mode = SubViewport.UPDATE_ONCE


func bind(camera: Camera3D, targets: Array) -> int:
	var entries: Array[Dictionary] = []
	var view := camera.get_camera_transform().affine_inverse()
	var projection := camera.get_camera_projection()
	for node: Node3D in camera.get_tree().get_nodes_in_group(GROUP):
		if not node.is_visible_in_tree() or node.get_viewport() != camera.get_viewport() or node.is_queued_for_deletion():
			continue
		var center := view * node.global_position
		var row: PackedVector4Array
		if node is MeshInstance3D:
			row = _lens(node.material_override, center, view.basis)
		else:
			row = node.optical_field(view)
		if row.is_empty():
			continue
		center = Vector3(row[0].x, row[0].y, row[0].z)
		if center.z >= -0.0001:
			continue
		var padding: float = row[0].w * (3.0 if row[3].z > 0.0 else 1.5)
		if absf(center.x) > -center.z / projection.x.x + padding \
				or absf(center.y) > -center.z / projection.y.y + padding:
			continue
		var depth := -center.z - (row[1].z if row[3].z < 0.0 else row[0].w)
		entries.append({"depth": depth, "row": row, "position": center, "node": node})
	entries.sort_custom(func(a, b): return a.depth < b.depth if a.depth != b.depth else a.position < b.position)
	var count := mini(entries.size(), MAX_INPUTS)
	overflow = entries.size() - count
	_data.clear()
	for i in entries.size():
		var item := entries[i]
		# Beyond the visited mask, retain the ordinary mesh representation.
		if item.node is MeshInstance3D:
			var layers: int = 0 if i < count else item.node.get_meta(&"optical_fallback_layers")
			if item.node.layers != layers:
				item.node.layers = layers
		elif item.row[3].z < 0.0:
			item.node.body_surface_material().set_shader_parameter("clear_shell", i < count)
		if i >= count:
			continue
		_data.append_array(item.row)
		# Diagnostic only. The shader decides coverage at each displaced tap.
		if i >= CAPACITY and _crowded(entries, i):
			overflow += 1
	_data.resize(4 * MAX_INPUTS)
	for material in targets:
		material.set_shader_parameter("optical_count", count)
		if count:
			material.set_shader_parameter("optical_layers", _data)
	return count


static func _crowded(entries: Array[Dictionary], index: int) -> bool:
	var center: Vector3 = entries[index].position
	var slope := Vector2(center.x, center.y) / -center.z
	var hits := 0
	for i in index:
		var sphere: Vector4 = entries[i].row[0]
		if (slope * -sphere.z).distance_squared_to(Vector2(sphere.x, sphere.y)) < sphere.w * sphere.w:
			hits += 1
			if hits == CAPACITY:
				return true
	return false


static func _lens(material: ShaderMaterial, center: Vector3, view: Basis) -> PackedVector4Array:
	var radius: float = material.get_shader_parameter("radius") * material.get_shader_parameter("breath")
	var motion: Vector4 = material.get_shader_parameter("motion")
	var axis := view * Vector3(motion.x, motion.y, motion.z)
	var gaze: Vector3 = view * material.get_shader_parameter("look")
	var eyes: Vector2 = material.get_shader_parameter("eyes")
	return PackedVector4Array([
		Vector4(center.x, center.y, center.z, radius),
		Vector4(axis.x, -axis.y, motion.w, material.get_shader_parameter("pulse")),
		Vector4(gaze.x, -gaze.y, eyes.x, eyes.y),
		Vector4(material.get_shader_parameter("roll"), material.get_shader_parameter("arc"), 0, material.get_shader_parameter("magnification")),
	])
