extends Node
## One bed job per playable world. The worker owns its detached terrain sampler.
signal bed_ready

const Field := preload("res://scripts/pcg/valley_field.gd")

class Terrain extends "res://scripts/environment/islet_graybox.gd":
	var field: Field

	func height_at(x: float, z: float) -> float:
		var island := super.height_at(x, z)
		if field and field.RECT.has_point(Vector2(x, z)):
			var h := field.height(Vector2(x, z))
			return h if island <= bed_floor() else maxf(island, h)
		return island


class BedJob:
	var stretch: Vector2
	var terrace: Vector3
	var island_scale: float
	var extent: Vector2
	var field: Field
	var elapsed_ms := 0
	var cache_folder := ""
	var cache_hit := false
	var terrain_seed := 0

	# Eager tests need a complete bed before the next physics frame. Detached
	# samplers share only the read-only field and write disjoint row blocks.
	func sample_strips() -> Image:
		var side := roundi(extent.x / 0.125)
		var strips: Array[PackedFloat32Array] = []
		strips.resize(mini(8, side))
		var job := WorkerThreadPool.add_group_task(_strip.bind(strips, side), strips.size(),
				-1, false, "Eager bed")
		WorkerThreadPool.wait_for_group_task_completion(job)
		var pixels := PackedFloat32Array()
		for strip in strips:
			pixels.append_array(strip)
		return Image.create_from_data(side, side, false, Image.FORMAT_RF, pixels.to_byte_array())

	func _strip(index: int, strips: Array[PackedFloat32Array], side: int) -> void:
		var terrain := _sampler()
		var center := terrain.bed_center()
		var first := side * index / strips.size()
		var end := side * (index + 1) / strips.size()
		var pixels := PackedFloat32Array()
		pixels.resize(side * (end - first))
		for row in range(first, end):
			var z := ((row + 0.5) / side - 0.5) * extent.y + center.y
			for col in side:
				var x := ((col + 0.5) / side - 0.5) * extent.x + center.x
				pixels[(row - first) * side + col] = terrain.height_at(x, z)
		strips[index] = pixels
		terrain.free()

	func _sampler() -> Terrain:
		var terrain := Terrain.new()
		terrain._stretch = stretch
		terrain._terrace = terrace
		terrain._island_scale = island_scale
		terrain.field = field
		return terrain

	func run() -> Image:
		var start := Time.get_ticks_msec()
		# Cache the original bed only. Reef overlays still run after Crest reads it.
		var side := roundi(extent.x / 0.125)
		var source := PackedByteArray()
		if field and not cache_folder.is_empty():
			source = field.heights.to_byte_array()
		# Bump this revision when the sampling or shoreline equations change.
		var cache := preload("res://scripts/gen/world_cache.gd").new(cache_folder, "bed",
				[3, terrain_seed, extent, side, Image.FORMAT_RF, stretch, terrace, island_scale,
				Terrain.RINGS, Terrain.ORIGIN, Terrain.RADII, Terrain.LAKE_RADII,
				Terrain.TERRACE_OFFSET, Terrain.TERRACE_HALF, Field.ORIGIN, Field.PITCH], source)
		var pixels := cache.read(side * side * 4)
		if not pixels.is_empty():
			cache_hit = true
			elapsed_ms = Time.get_ticks_msec() - start
			return Image.create_from_data(side, side, false, Image.FORMAT_RF, pixels)
		var terrain := _sampler()
		var image := terrain.bed_image(extent)
		terrain.free()
		if not cache_folder.is_empty():
			cache.store(image.get_data())
		elapsed_ms = Time.get_ticks_msec() - start
		return image


var reefs := PackedVector3Array()
var _job := BedJob.new()
var _thread := Thread.new()
var _surface: ShaderMaterial
var requested_ms := 0
var published_ms := 0
var cache_folder := ""
var cache_hit := false
var _destination: Vector3
var _owner: Node3D
var support_frame := -1
var support_valid := false
var support_depth := 0.0
var support_renewals := 0


func needs_water(at: Vector3) -> bool:
	var island := get_parent()
	var sea := island.get_node("Water/Sea")
	var valley = island.pcg_plan.valley
	# A high city landing is safe. Never skip a query down at water level.
	var bounds: Rect2 = island.course.colony.kingdom_bounds
	if bounds.has_point(Vector2(at.x, at.z)) \
			and at.y > sea.contacts.level + sea.crest_preview.reported_displacement.y + 0.5:
		return false
	if not valley or not valley.mainland or valley.mainland.cave.is_empty():
		return true
	var frame: Transform3D = valley.mainland.cave.frame
	var local := frame.affine_inverse() * at
	return absf(local.x) > 4.0 or local.z < 2.0 or local.z > 10.0 \
			or at.y <= valley.field.water_level or at.y > valley.field.water_level + 4.0


func request_support(at: Vector3, body: Node3D) -> void:
	_destination = at
	support_renewals = 0
	support_frame = -1
	support_valid = false
	support_depth = 0.0
	var sea := get_parent().get_node("Water/Sea")
	_owner = sea.contacts.target if is_instance_valid(sea.contacts.target) else body
	sea.crest_preview.forget_body(_owner)


func support_ready(can_release := true) -> bool:
	var sea := get_parent().get_node("Water/Sea")
	var preview: RefCounted = sea.crest_preview
	if not preview.ready:
		return false
	var point := Vector2(_destination.x, _destination.z)
	var sample: Dictionary = sea.sample(_owner, point, preview.floating_box._ObjectWidth * 0.5)
	# A dry bank is a completed reply too. A negative tick means no reply yet.
	if sample.tick >= 0:
		# sample() renews the probe registration. Keep doing that until
		# play resumes, even if a nearby model takes many frames to read.
		if not can_release:
			support_renewals += 1
			return false
		support_frame = Engine.get_physics_frames()
		support_valid = sample.valid
		support_depth = sample.depth
		_owner = null
		return true
	# The title viewport owns the camera and the playable tree is still paused.
	preview.view_center = point
	preview.step(1.0 / Engine.physics_ticks_per_second, null)
	return false


func begin(island: Node3D, surface: ShaderMaterial, extent: Vector2) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_surface = surface
	_job.stretch = island._stretch
	_job.terrace = island._terrace
	_job.island_scale = island._island_scale
	_job.extent = extent
	_job.cache_folder = cache_folder
	if island.pcg_plan.valley:
		_job.terrain_seed = island.pcg_plan.valley.terrain_seed
		_job.field = Field.new()
		_job.field.heights = island.pcg_plan.valley.field.heights.duplicate()
	requested_ms = Time.get_ticks_msec()
	if _thread.start(_job.run) != OK:
		_publish(island.bed_image(extent))


func pending() -> bool:
	return _thread.is_started()


func _process(_delta: float) -> void:
	publish_if_finished()


func publish_if_finished() -> void:
	if pending() and not _thread.is_alive():
		var image: Image = _thread.wait_to_finish()
		if not image:
			image = get_parent().bed_image(_job.extent)
		_publish(image)


func _publish(image: Image) -> void:
	cache_hit = _job.cache_hit
	var texture := ImageTexture.create_from_image(image)
	_surface.set_shader_parameter("bed_height", texture)
	# Crest takes the unmodified depth snapshot before the visual reef overlay.
	bed_ready.emit()
	if not reefs.is_empty():
		get_parent().rasterize_bed(texture, reefs, _job.extent.x, get_parent().bed_center())
		reefs.clear()
	published_ms = Time.get_ticks_msec()
	_job.field = null
	set_process(false)


func _exit_tree() -> void:
	if pending():
		_thread.wait_to_finish()
