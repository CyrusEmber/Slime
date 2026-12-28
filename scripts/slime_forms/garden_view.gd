extends Node3D

const Survival := preload("res://scripts/environment/survival_finish.gd")
const Harvest := preload("res://scripts/environment/harvest_lod.gd")
const SOIL := Color("79503b")
const SOIL_RADII := Vector3(0.54, 0.08, 0.46)

var _pool := Node3D.new()
var _nest := Node3D.new()
var _bed := Node3D.new()
var _sac := Node3D.new()
var _liquid: MeshInstance3D
var _contents: Array[MeshInstance3D] = []
var _detail := Harvest.Batch.new(self)


func _ready() -> void:
	set_process(not _detail.members.is_empty())


func _process(_delta: float) -> void:
	_detail.update(get_viewport().get_camera_3d())


func setup(den: Vector3, bowl: Vector3, bed: Vector3, structures: Dictionary) -> void:
	_nest.set_meta("model_id", structures.gel_nest.model_id)
	_pool.set_meta("model_id", structures.nutrient_pool.model_id)
	_sac.set_meta("model_id", structures.storage_sac.model_id)
	_bed.set_meta("model_id", structures.mycelium_bed.model_id)
	var lining := Color(structures.gel_nest.color)
	var pool_tint := Color(structures.nutrient_pool.color)
	var sac_tint := Color(structures.storage_sac.color)
	add_child(_nest)
	_nest.hide()
	for i in 13:
		var offset := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 13.0)
		var size := 0.18 + 0.035 * (i % 3)
		_shape(_nest, den + offset * 0.97, Vector3(size, size * 0.65, size), lining)
	_nest.add_child(_pool)
	var pool := bowl
	_liquid = _shape(_pool, pool + Vector3.UP * 0.105, Vector3.ONE, Color("ff8b32"))
	for i in 10:
		var offset := Vector3(0.49, 0.1, 0).rotated(Vector3.UP, TAU * i / 10.0)
		_shape(_pool, pool + offset, Vector3(0.18, 0.13, 0.18), pool_tint)
	_nest.add_child(_sac)
	_sac.position = den + Vector3(1.06, 0, 0.82)
	_shape(_sac, Vector3.UP * 0.32, Vector3(0.44, 0.48, 0.44), sac_tint)
	for i in 5:
		var offset := Vector3(0.22, 0.73, 0).rotated(Vector3.UP, TAU * i / 5.0)
		_shape(_sac, offset, Vector3(0.15, 0.09, 0.15), sac_tint)
	_nest.add_child(_bed)
	_bed.position = bed
	_shape(_bed, Vector3.ZERO, Vector3(0.71, 0.14, 0.54), Color(structures.mycelium_bed.color))
	for i in 7:
		var offset := Vector3(0.24, 0.11, 0).rotated(Vector3.UP, TAU * i / 7.0)
		var thread := _shape(_bed, offset, Vector3(0.27, 0.021, 0.035), Color("f6e7c4"))
		thread.rotation.y = TAU * i / 7.0 + 0.25


func _wild_angle(at: Vector3) -> float:
	return (hash(Vector2(at.x, at.z)) % 360) * TAU / 360.0


func patch(plant: Dictionary, at: Vector3, title: String, wild := false) -> Node3D:
	var plot := Node3D.new()
	plot.position = at
	add_child(plot)
	plot.set_meta("model_id", plant.model_id)
	var crop := Harvest.new()
	crop.setup_model(plant.plant_model)
	Survival.mark(crop.base, "harvest")
	for item in crop.items:
		Survival.mark(item, "harvest")
	crop.batch = _detail
	plot.add_child(crop)
	if wild:
		crop.rotation.y = _wild_angle(at)
	if plant.shape == "bush":
		# Only the real fruit can be eaten, collected or claimed by the rabbit.
		crop.name = "Bush"
		crop.scale = Vector3.ONE * (0.31 if title.is_empty() else 0.28)
		for socket in crop.items:
			socket.hide()
		return plot
	crop.name = "Heads"
	crop.scale = Vector3.ONE * (0.24 if plant.shape == "cluster" else 0.32)
	if wild:
		crop.position.y = -0.015
	else:
		_shape(plot, Vector3.ZERO, SOIL_RADII, SOIL)
		crop.position = Vector3(0, 0.025, -SOIL_RADII.z * 0.5)
	var sign := preload("res://scripts/ui/overhead_text.gd").new()
	sign.name = "Harvest"
	sign.text = title
	sign.position.y = maxf(0.93, crop.base.mesh.get_aabb().end.y * crop.scale.y + 0.14)
	sign.pixel_size = 0.003
	sign.visibility_range_end = 8.5
	plot.add_child(sign)
	return plot


func _soil_height(at: Vector3) -> float:
	var unit := at / SOIL_RADII
	return SOIL_RADII.y * sqrt(maxf(0.0, 1.0 - unit.x * unit.x - unit.z * unit.z))


func seat_pickup(pickup: Node3D, at: Vector3, ground := Callable()) -> void:
	# Move only the mesh. The interaction anchor stays at picking height.
	var view := pickup.get_child(1) as MeshInstance3D
	var offset := pickup.position - at
	if ground.is_valid():
		var foot := Vector2(offset.x, 0.18).rotated(-_wild_angle(at))
		var y: float = ground.call(Vector2(at.x, at.z) + foot)
		view.position = Vector3(foot.x, y - at.y - view.mesh.get_aabb().position.y, foot.y) - offset
		return
	view.position.z = SOIL_RADII.z * 0.27
	offset.z += view.position.z
	view.position.y = _soil_height(offset) - offset.y - view.mesh.get_aabb().position.y


func growth(plot: Node3D, fraction: float, cluster: bool) -> void:
	var crop := plot.get_node_or_null("Heads") as Harvest
	if crop == null:
		return
	crop.visible = fraction > 0.0
	if not cluster:
		crop.scale.y = crop.scale.x * lerpf(0.15, 1.0, fraction)
		return
	for i in crop.items.size():
		var sprout := crop.items[i]
		var start := 0.55 * i / crop.items.size()
		sprout.visible = fraction > start
		var progress := clampf((fraction - start) / (1.0 - start), 0.05, 1.0)
		sprout.scale = crop._model.anchors[i].basis.get_scale() * progress


func update_home(installed: Dictionary, storage: Array, points: int, limit: int, tint: Color) -> void:
	_nest.visible = installed.has("gel_nest")
	_bed.visible = installed.has("mycelium_bed")
	_pool.visible = installed.has("nutrient_pool")
	_sac.visible = installed.has("storage_sac")
	_sac.scale = Vector3.ONE * (0.85 + storage.size() * 0.08)
	_liquid.visible = points > 0
	_liquid.scale = Vector3(0.34, 0.045 + 0.14 * points / limit, 0.34)
	Survival.tint(_liquid, tint)
	while _contents.size() > storage.size():
		_contents.pop_back().queue_free()
	for i in storage.size():
		if i >= _contents.size():
			var part := MeshInstance3D.new()
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			part.position = Vector3(0.18, 0.3 + 0.07 * i, 0).rotated(Vector3.UP, i * TAU / 3.0)
			_sac.add_child(part)
			_contents.append(part)
		Survival.display(_contents[i], storage[i].get_child(1).mesh)
		_contents[i].visible = not storage[i].visible


func _shape(host: Node3D, at: Vector3, radii: Vector3, tint: Color) -> MeshInstance3D:
	var model := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	var surface := StandardMaterial3D.new()
	surface.albedo_color = tint
	if tint.a < 1.0:
		surface.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		surface.roughness = 0.19
		surface.rim_enabled = true
	model.mesh = mesh
	model.material_override = surface
	model.position = at
	model.scale = radii
	if tint.a >= 1.0:
		Survival.paint(model, "outpost_masonry" if tint == SOIL else "camp_gel", tint)
	host.add_child(model)
	return model
