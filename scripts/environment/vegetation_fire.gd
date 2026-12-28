extends MultiMeshInstance3D

## One volume batch for the tips, plus one surface batch per tuft or palm variant.
const Optics := preload("res://scripts/environment/optical_layers.gd")
const GroundScorch := preload("res://scripts/environment/ground_scorch.gd")
const FlameSites := preload("res://scripts/environment/flame_sites.gd")

var _material := ShaderMaterial.new()
var _surface := ShaderMaterial.new()
var _surfaces: Dictionary[ArrayMesh, MultiMeshInstance3D] = {}
var _scorch: GroundScorch
var _sites: FlameSites


func _init(ground: ShaderMaterial, plants: Dictionary, sites: FlameSites,
		rise_seconds: float, fade_seconds: float, tree_step: float) -> void:
	name = "VegetationFire"
	_scorch = GroundScorch.new(ground, plants)
	_sites = sites
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.use_colors = true
	multimesh.mesh = BoxMesh.new()
	_material.shader = preload("res://assets/shaders/environment/vegetation_fire.gdshader")
	# Resolve the shared noise once when the fire batch is created. A second
	# preload through the island's vegetation tree keeps the Crest scripts alive.
	var flames := load("res://scripts/slime_forms/flames.gd") as GDScript
	_material.set_shader_parameter("fire_noise", flames.fire_noise())
	_material.set_shader_parameter("rise_seconds", rise_seconds)
	_material.set_shader_parameter("fade_seconds", fade_seconds)
	for role in sites.wind:
		_material.set_shader_parameter(role + "_wind", sites.wind[role])
	_surface.shader = preload("res://assets/shaders/environment/fire_surface.gdshader")
	_surface.set_shader_parameter("tree_step", tree_step)
	for key in ["fire_noise", "grass_wind", "trunk_wind", "crown_wind", "rise_seconds", "fade_seconds"]:
		_surface.set_shader_parameter(key, _material.get_shader_parameter(key))
	material_override = _material
	extra_cull_margin = 0.24
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Optics.register_air(self, true)


func _add_surface(plant: RefCounted) -> void:
	# A tuft has one batch. A palm has trunk then crown. Both end in foliage.
	var foliage: RefCounted = plant.batches[-1]
	var source: ArrayMesh = foliage.levels[0]
	var sheet := _sites.surfaces[source]
	if not _surfaces.has(source):
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.use_custom_data = true
		instances.mesh = sheet
		instances.instance_count = sheet.copies
		instances.visible_instance_count = 0
		var node := MultiMeshInstance3D.new()
		node.multimesh = instances
		node.material_override = _surface
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.extra_cull_margin = 1.0
		Optics.register_air(node, true)
		add_child(node)
		_surfaces[source] = node
	var multi := _surfaces[source].multimesh
	var slot := multi.visible_instance_count
	multi.set_instance_transform(slot, foliage.transforms[plant.indices[-1]])
	multi.set_instance_custom_data(slot, Color(plant.started, plant.lifetime, plant.first_zone, sheet.joint_height))
	multi.visible_instance_count = slot + 1


func draw(burning: Dictionary, clock: float, changed: bool) -> void:
	_scorch.draw(burning, clock, changed)
	visible = not burning.is_empty()
	var count := 0
	if changed:
		for node in _surfaces.values():
			node.multimesh.visible_instance_count = 0
		for plant in burning:
			_add_surface(plant)
			for batch in plant.batches:
				count += _sites.tips[batch.levels[0]].size()
		# An empty but visible MultiMesh still submits a draw on Forward+.
		for node in _surfaces.values():
			node.visible = node.multimesh.visible_instance_count > 0
	if not visible:
		return
	_material.set_shader_parameter("fire_time", clock)
	_surface.set_shader_parameter("fire_time", clock)
	if not changed:
		return
	if count > multimesh.instance_count:
		multimesh.instance_count = nearest_po2(count)
	var slot := 0
	for plant in burning:
		for part in plant.batches.size():
			var batch: RefCounted = plant.batches[part]
			var placement: Transform3D = batch.transforms[plant.indices[part]]
			for site: FlameSites.Site in _sites.tips[batch.levels[0]]:
				var delay: float = plant.delay(site.zone)
				var size := Vector3(0.30, 0.53, 0.30)
				if plant.palm:
					size = Vector3(0.44, 0.78, 0.44) if site.zone == 4 else Vector3(0.36, 0.68, 0.36)
				size *= placement.basis.x.length()
				var foot := placement * site.point
				var center := foot + Vector3.UP * size.y * 0.45
				multimesh.set_instance_transform(slot, Transform3D(Basis.from_scale(size), center))
				# Pass the original plant origin and local vertex coordinates for wind.
				var radius := Vector2(site.point.x, site.point.z).length()
				multimesh.set_instance_color(slot, Color(placement.origin.x, placement.origin.z, site.point.y, radius))
				multimesh.set_instance_custom_data(slot, Color(plant.started + delay,
						plant.lifetime - delay, site.reach, site.leaflet))
				slot += 1
	multimesh.visible_instance_count = count
