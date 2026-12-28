extends SceneTree
## Forward+ GPU regression. Compare the native cube path with cached depth.

const ROOM_MASK := (1 << 20) - 1
const NATIVE_MASK := 0xffffffff

var lamp := OmniLight3D.new()
var moving := MeshInstance3D.new()
var wall := MeshInstance3D.new()
var failed := false
var draws := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)


func _box(node: MeshInstance3D, size: Vector3, at: Vector3) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.position = at
	root.add_child(node)


func _capture(mask: int) -> Image:
	if lamp.shadow_caster_mask != mask:
		lamp.shadow_caster_mask = mask
	for i in 6:
		# Exercise the same invalidation used by the deforming GelSkin.
		moving.custom_aabb = moving.mesh.get_aabb().grow(0.01 + (i % 2) * 0.001)
		await RenderingServer.frame_post_draw
	draws = RenderingServer.viewport_get_render_info(
		root.get_viewport_rid(),
		RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,
		RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME
	)
	return root.get_texture().get_image()


func _run() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0, 6, 6)
	camera.look_at(Vector3.ZERO)
	lamp.position = Vector3(0, 4, -1)
	lamp.omni_range = 10.0
	lamp.light_energy = 5.0
	lamp.shadow_enabled = true
	root.add_child(lamp)
	_box(MeshInstance3D.new(), Vector3(10, 0.2, 10), Vector3(0, -0.1, 0))
	_box(wall, Vector3(0.6, 1.6, 1), Vector3(-1, 0.8, 0))
	_box(moving, Vector3.ONE, Vector3(1, 0.8, 0))
	moving.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	var reference := await _capture(NATIVE_MASK)
	var native_draws := draws
	var first := await _capture(ROOM_MASK)
	print("Local shadow draws ", native_draws, " -> ", draws)
	_check(draws > 0 and draws < native_draws, "expected only live draws")
	_check(first.get_data() == reference.get_data(), "initial shadow differs")
	moving.position.z = 1.5
	var second := await _capture(ROOM_MASK)
	_check(first.get_data() != second.get_data(), "live shadow did not move")
	# Change one static transform without changing the caster list or lamp.
	wall.position.x -= 1.0
	var third := await _capture(ROOM_MASK)
	lamp.position.x += 0.65
	var fourth := await _capture(ROOM_MASK)
	var expected := await _capture(NATIVE_MASK)
	_check(fourth.get_data() == expected.get_data(), "stale depth after lamp movement")
	lamp.position.x -= 0.65
	expected = await _capture(NATIVE_MASK)
	_check(third.get_data() == expected.get_data(), "stale static depth or live trail")
	wall.position.x += 1.0
	expected = await _capture(NATIVE_MASK)
	_check(second.get_data() == expected.get_data(), "moving shadow differs from native")
	# Removing a shutter changes membership even when every transform is stable.
	await _capture(ROOM_MASK)
	wall.hide()
	var opened := await _capture(ROOM_MASK)
	expected = await _capture(NATIVE_MASK)
	_check(opened.get_data() == expected.get_data(), "closed shadow left in the aperture")
	wall.show()
	lamp.omni_range = 8.0
	var resized := await _capture(ROOM_MASK)
	expected = await _capture(NATIVE_MASK)
	_check(resized.get_data() == expected.get_data(), "stale projection after range change")
	# Animated resident pieces may use a fixed culling box. Moving an
	# individual instance leaves the shared mesh and root transform unchanged.
	var resident := MultiMeshInstance3D.new()
	var batch := MultiMesh.new()
	batch.mesh = moving.mesh
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.instance_count = 2
	batch.custom_aabb = AABB(Vector3(-5, -1, -5), Vector3(10, 5, 10))
	batch.set_instance_transform(0, Transform3D(Basis.IDENTITY, Vector3(-2.5, 1, 2)))
	batch.set_instance_transform(1, Transform3D(Basis.IDENTITY, Vector3(2.5, 1, 2)))
	resident.multimesh = batch
	resident.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	root.add_child(resident)
	var original := await _capture(ROOM_MASK)
	batch.set_instance_transform(0, Transform3D(Basis.IDENTITY, Vector3(-2.5, 1, -1)))
	var shifted := await _capture(ROOM_MASK)
	expected = await _capture(NATIVE_MASK)
	_check(original.get_data() != expected.get_data(), "missing moving instance control")
	_check(shifted.get_data() == expected.get_data(), "stale resident shadow under fixed bounds")
	batch.visible_instance_count = 1
	shifted = await _capture(ROOM_MASK)
	expected = await _capture(NATIVE_MASK)
	_check(shifted.get_data() == expected.get_data(), "stale visible slots")
	resident.free()
	# Exercise overflow across more lights than there are depth cubes.
	var extra: Array[OmniLight3D] = []
	for i in 4:
		var other := lamp.duplicate() as OmniLight3D
		other.position.x += 0.25 * (i + 1)
		other.light_energy = 0.35
		root.add_child(other)
		extra.append(other)
	expected = await _capture(NATIVE_MASK)
	for other in extra:
		other.shadow_caster_mask = ROOM_MASK
	var overflow := await _capture(ROOM_MASK)
	_check(overflow.get_data() == expected.get_data(), "shadow mismatch on depth cache overflow")
	print("Local shadow comparison passed ", not failed)
	quit(1 if failed else 0)
