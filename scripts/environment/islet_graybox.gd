extends Node3D

const PropsGen = preload("res://scripts/gen/props.gd")
const IsletAssets = preload("res://scripts/environment/islet_assets.gd")
const MaterialLibrary = preload("res://scripts/materials/material_library.gd")
const MeshBatch = preload("res://scripts/environment/mesh_batch.gd")
const IslandProps = preload("res://scripts/environment/island_props.gd")
const REEFS := [Vector2(3.67, -0.46), Vector2(2.02, -2.52)]
const REEF_OFFSETS := [Vector2.ZERO, Vector2(0.62, 0.20), Vector2(-0.41, -0.36)]
const HEADLANDS := [Vector2(-4.65, -4.70), Vector2(-6.32, -5.03)]
const ORIGIN := Vector2(-3.2, 2.8)
const RADII := Vector2(7.3, 5.5)
const LAKE_RADII := RADII * 0.5
const TERRACE_OFFSET := Vector2(-3.4, 0.0)
const TERRACE_HALF := Vector2(6.4, 6.0)
const SEGMENTS := 96
# Radius relative to the waterline, elevation in metres and dry bed colour.
const RINGS := [
	[0.0, 1.05, "#73824e"], [0.33, 0.94, "#8c9456"], [0.55, 0.82, "#beab7c"],
	[0.78, 0.52, "#e0c298"], [0.93, 0.19, "#ebcaa1"],
	[0.985, 0.045, "#c29275"], [1.0, 0.0, "#b87f68"],
	[1.10, -0.23, "#b5af91"], [1.33, -0.54, "#859b91"],
	# Continue the submerged beach grade offshore instead of levelling out at 2 m.
	[2.0, -1.55, "#597e80"], [3.5, -3.80, "#526f76"],
	[5.0, -6.05, "#526f76"], [7.0, -9.05, "#526f76"]
]

var _island_scale := 1.0
var _stretch := Vector2.ONE
var _terrace: Vector3
var _material_library := MaterialLibrary.new()
var inspection_props: IslandProps
var water_load: Node
var _coastline := PackedVector2Array()


func build_environment(environment: Dictionary, layout: Dictionary) -> bool:
	var ids: Array[String] = ["islet_sand", "beach_sedge", "beach_stone", "beach_bark",
			"beach_frond", "beach_shell"]
	ids.append_array(["outpost_wood", "outpost_masonry"])
	if "pcg_plan" in self:
		ids.append_array(["valley_ground", "valley_cover"])
	if has_node("WestTerrace"):
		ids.append_array(["island_wood", "island_stone", "kiln_clay", "river_bank",
				"armor_metal", "armor_leather", "armor_cloth", "slime_rock", "slime_gel"])
	if not _prepare_land(environment, ids):
		return false
	var sand := _material_library.get_material("islet_sand")
	_island_scale = 2.0
	environment = environment.duplicate(true)
	for group in [environment.grass_patches, environment.flower_groups_xz,
			environment.land_stones_xz, [environment.palm_xz]]:
		for anchor: Array in group:
			var pos := scale_point(Vector2(anchor[0], anchor[1]))
			anchor[0] = pos.x
			anchor[1] = pos.y
	_build_land(environment, sand)
	if layout.has("plan"):
		layout.plan.generate(height_at, environment.water.level)
		if layout.has("scheduler"):
			_prepare_regions(layout.plan, layout.scheduler)
	await _build_crest(float(environment.water.level), layout.get("scheduler"))
	if layout.has("scheduler"):
		await layout.scheduler.phase()
		await layout.scheduler.publish_trees(_material_library)
	var props := IslandProps.new()
	if layout.is_empty():
		inspection_props = props
	return props.build(self, environment, _material_library, layout)


func _prepare_regions(plan: RefCounted, scheduler: Node) -> void:
	# Surveyed heights and building seeds are final. Overlap recipes with
	# island decoration, water and the player, leaving all nodes on this thread.
	for site in plan.buildings:
		if site.kind == "kingdom" and site.full_size:
			var center: Vector3 = site.center
			var end_z := center.z + IslandProps.Kingdom.Surface.BRIDGE_START + IslandProps.Kingdom.Surface.BRIDGE_RUN
			scheduler.prepare_capital(site, center.y + IslandProps.Kingdom.Surface.LIFT - height_at(center.x, end_z) + 0.06)
			break
	if plan.valley:
		var work := preload("res://scripts/pcg/valley_work.gd").new()
		work.begin(plan, scheduler)


func _prepare_land(environment: Dictionary, ids: Array[String]) -> bool:
	if not _material_library.load_config(MaterialLibrary.CONFIG_PATH, ids):
		return false
	var stretch: Array = environment["west"]["stretch"]
	_stretch = Vector2(stretch[0], stretch[1])
	var den: Array = environment.west.den_origin
	_terrace = Vector3(den[0], den[1], den[2])
	return true


func _build_palm(environment: Dictionary) -> void:
	var palms := PropsGen.build_palms(self, {"palm_pos": [environment["palm_xz"]]}, 824, IsletAssets.palm_frond)
	var palm: Node3D = palms.get_child(0)
	palm.scale = Vector3.ONE * 0.34
	palm.get_node("Crown").scale = Vector3(0.82, 0.80, 0.82)
	var leaf_material := StandardMaterial3D.new()
	leaf_material.vertex_color_use_as_albedo = true
	leaf_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	for frond in palm.get_node("Crown").get_children():
		frond.material_override = leaf_material
		frond.rotation.x *= 0.48
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color("876c51")
	bark.cull_mode = BaseMaterial3D.CULL_DISABLED
	palm.get_node("Trunk").material_override = bark
	for part: MeshInstance3D in palm.find_children("*", "MeshInstance3D", true, false):
		part.layers |= IslandProps.SHORE_MASK
	add_child(palms)
	palm.get_node("Trunk").create_convex_collision()
	palm.get_node("Trunk").get_child(-1).collision_layer = PhysicsLayers.SOLID_WORLD

func _coast_radius(angle: float) -> float:
	return 1.0 + 0.10 * cos(3 * angle + 0.5) + 0.055 * sin(5 * angle - 0.2) + 0.025 * cos(8 * angle)

# Stretch only the western shore. Invert the same mapping for the bed and spawn queries.
func _west_scale(x: float) -> float:
	return lerpf(1.0, _stretch.y, smoothstep(0.0, 10.0, ORIGIN.x - x))


func _expand(point: Vector2) -> Vector2:
	if point.x < ORIGIN.x:
		point.x = ORIGIN.x + (point.x - ORIGIN.x) * _stretch.x
		point.y = ORIGIN.y + (point.y - ORIGIN.y) * _west_scale(point.x)
	return scale_point(point)


func scale_point(point: Vector2) -> Vector2:
	if _island_scale == 1.0:
		return point
	return ORIGIN + (point - ORIGIN) * _island_scale


func _terrace_distance(x: float, z: float) -> float:
	return maxf(absf(x - _terrace.x - TERRACE_OFFSET.x) - TERRACE_HALF.x,
			absf(z - _terrace.z - TERRACE_OFFSET.y) - TERRACE_HALF.y)


func _ground_height(x: float, z: float, ground: float) -> float:
	if _island_scale > 1.0:
		var radius := ((Vector2(x, z) - ORIGIN) / LAKE_RADII).length()
		if radius < 1.5:
			# Parabolic basin meets the waterline at radius one. Ease into dry sand.
			if radius < 1.0:
				return 1.35 * (radius * radius - 1.0)
			var bank := (radius - 1.0) * 2.7
			return lerpf(bank, ground, smoothstep(1.0, 1.5, radius))
		# Ease the outer beach through sea level for both the mesh and depth probe.
		ground *= lerpf(0.50, 1.0, smoothstep(0.19, 0.54, absf(ground)))
	var apron := 1.0 - smoothstep(1.15, 2.65, _terrace_distance(x, z))
	return lerpf(ground, _terrace.y, apron)


## Normalized radius along the generated outer coast. The shoreline is 1.0.
func coast_radius_ratio(x: float, z: float) -> float:
	var point := (Vector2(x, z) - ORIGIN) / _island_scale
	if point.x < 0.0:
		var west_x := x if _island_scale == 1.0 else ORIGIN.x + point.x
		point /= Vector2(_stretch.x, _west_scale(west_x))
	point /= RADII
	return point.length() / _coast_radius(point.angle())


## Distance in metres to the outer waterline, excluding the inland lake.
func coast_distance(point: Vector2) -> float:
	var best := INF
	for i in _coastline.size():
		var closest := Geometry2D.get_closest_point_to_segment(point, _coastline[i - 1], _coastline[i])
		best = minf(best, point.distance_squared_to(closest))
	return sqrt(best)


func height_at(x: float, z: float) -> float:
	var radius := coast_radius_ratio(x, z)
	for i in range(1, RINGS.size()):
		var outer: Array = RINGS[i]
		if radius <= float(outer[0]):
			var inner: Array = RINGS[i - 1]
			return _ground_height(x, z, remap(radius, inner[0], outer[0], inner[1], outer[1]))
	return RINGS.back()[1]

func _build_land(environment: Dictionary, material: ShaderMaterial) -> void:
	_coastline.clear()
	# Sub-rings give the faceted shader planes to light; colour comes from height bands in the shader.
	var profile: Array[Vector2] = []
	for i in range(1, RINGS.size()):
		var inner: Array = RINGS[i - 1]
		var outer: Array = RINGS[i]
		var steps := 3 if float(outer[0]) <= 1.33 else 2
		if _island_scale > 1.0 and float(outer[0]) <= 0.55:
			# Resolve the inner bank even on the stretched western side.
			steps = ceili((outer[0] - inner[0]) * 160.0)
		for s in steps:
			var t := float(s) / steps
			profile.append(Vector2(lerpf(inner[0], outer[0], t), lerpf(inner[1], outer[1], t)))
	profile.append(Vector2(RINGS.back()[0], RINGS.back()[1]))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var previous := PackedVector3Array()
	var segments := int(SEGMENTS * _island_scale)
	for i in profile.size():
		var ring := profile[i]
		# Jitter never exceeds a third of the tighter neighbouring gap, or rings overtake each other.
		var gap := INF
		if i > 0:
			gap = minf(gap, absf(ring.x - profile[i - 1].x))
		if i < profile.size() - 1:
			gap = minf(gap, absf(profile[i + 1].x - ring.x))
		var sway := minf(0.35 * gap, 0.035)
		var rise := minf(0.35 * gap * 6.0, 0.022)
		var points := PackedVector3Array()
		for j in segments:
			var angle := TAU * j / segments
			var point := ORIGIN + Vector2.from_angle(angle) * RADII * _coast_radius(angle) * ring.x
			var lift := 0.0
			if i > 0 and ring.x < 6.0:
				# Smooth angular wobble: per-vertex noise would corrugate the normals into visible spokes.
				var wobble := sin(3.0 * angle + 0.7 + ring.x * 2.0) + 0.42 * sin(7.0 * angle - 1.1)
				point += Vector2.from_angle(angle) * sway * wobble
				lift = rise * (sin(5.0 * angle + 0.4) + 0.5 * sin(9.0 * angle + 2.1))
			point = _expand(point)
			if is_equal_approx(ring.x, 1.0):
				_coastline.append(point)
			points.append(Vector3(point.x, _ground_height(point.x, point.y, ring.y + lift), point.y))
		if i > 0:
			for j in segments:
				var k := (j + 1) % segments
				st.add_vertex(previous[j])
				st.add_vertex(points[j])
				st.add_vertex(points[k])
				if i > 1:
					st.add_vertex(points[k])
					st.add_vertex(previous[k])
					st.add_vertex(previous[j])
		previous = points
	st.generate_normals()
	var patches := PackedVector4Array()
	patches.resize(16)
	var patch_list: Array = environment["grass_patches"]
	for p in mini(patch_list.size(), 16):
		patches[p] = Vector4(patch_list[p][0], patch_list[p][1], patch_list[p][2], patch_list[p][3])
	var stones := PackedVector3Array()
	stones.resize(8)
	var stone_list: Array = environment["land_stones_xz"]
	for s in mini(stone_list.size(), 8):
		stones[s] = Vector3(stone_list[s][0], stone_list[s][1], 0.30)
	material.set_shader_parameter("grass_patches", patches)
	material.set_shader_parameter("patch_count", mini(patch_list.size(), 16))
	material.set_shader_parameter("stones", stones)
	material.set_shader_parameter("stone_count", mini(stone_list.size(), 8))
	material.set_shader_parameter("facet", float(environment.get("sand_facet", 1.0)))
	var land := _place_mesh(st.commit(), Vector3.ZERO, material)
	land.name = "SandPoint"
	land.layers |= IslandProps.SHORE_MASK
	material.set_shader_parameter("water_clip_y", float(environment["water"]["level"]))
	land.create_trimesh_collision()
	var ground := land.get_child(0) as StaticBody3D
	ground.collision_layer = PhysicsLayers.SOLID_WORLD
	var surfaces := preload("res://scripts/environment/terrain_surface.gd")
	ground.set_meta(&"surface_sampler", surfaces.island.bind(patches, float(environment.water.level)))

func bed_image(size: Vector2) -> Image:
	var side := roundi(size.x / 0.125)
	var bed := Image.create_empty(side, side, false, Image.FORMAT_RF)
	for row in bed.get_height():
		var z := ((row + 0.5) / bed.get_height() - 0.5) * size.y
		for col in bed.get_width():
			var x := ((col + 0.5) / bed.get_width() - 0.5) * size.x
			bed.set_pixel(col, row, Color(height_at(x, z), 0, 0))
	return bed


func include_reef_bed(faces: PackedVector3Array) -> void:
	# Project the fixed collision proxies into the existing bed, independent of LOD.
	if water_load and water_load.pending():
		water_load.reefs.append_array(faces)
		return
	var surface: ShaderMaterial = $Water.material_override
	var texture: ImageTexture = surface.get_shader_parameter("bed_height")
	rasterize_bed(texture, faces, surface.get_shader_parameter("water_extent"))


static func rasterize_bed(texture: ImageTexture, faces: PackedVector3Array, extent: float) -> void:
	var image := texture.get_image()
	var side := image.get_width()
	var cell := extent / side
	for i in range(0, faces.size(), 3):
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		var xz := Vector2(a.x, a.z)
		var ab := Vector2(b.x, b.z) - xz
		var ac := Vector2(c.x, c.z) - xz
		var det := ab.cross(ac)
		if absf(det) < 0.000001:
			continue
		var first := ((xz + ab.min(ac).min(Vector2.ZERO)) / cell + Vector2.ONE * (side * 0.5 - 0.5)).ceil()
		var last := ((xz + ab.max(ac).max(Vector2.ZERO)) / cell + Vector2.ONE * (side * 0.5 - 0.5)).floor()
		for row in range(maxi(0, int(first.y)), mini(side, int(last.y) + 1)):
			for col in range(maxi(0, int(first.x)), mini(side, int(last.x) + 1)):
				var p := (Vector2(col, row) + Vector2.ONE * (0.5 - side * 0.5)) * cell - xz
				var u := p.cross(ac) / det
				var v := ab.cross(p) / det
				if u >= 0 and v >= 0 and u + v <= 1:
					var y := a.y + u * (b.y - a.y) + v * (c.y - a.y)
					if y > image.get_pixel(col, row).r:
						image.set_pixel(col, row, Color(y, 0, 0))
	texture.update(image)


func _build_crest(level: float, scheduler: Node = null) -> void:
	var extent := Vector2(64, 64) * _island_scale
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/shaders/environment/crest_surface.gdshader")
	if water_load:
		water_load.begin(self, material, extent)
	else:
		material.set_shader_parameter("bed_height", ImageTexture.create_from_image(bed_image(extent)))
	material.set_shader_parameter("water_extent", extent.x)
	if _island_scale > 1.0:
		material.set_shader_parameter("crest_lake", Vector4(ORIGIN.x, ORIGIN.y, LAKE_RADII.x, LAKE_RADII.y))
	material.set_shader_parameter("water_level", level)
	var water := _place_mesh(null, Vector3.ZERO, material)
	water.name = "Water"
	water.visible = false
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.extra_cull_margin = 2.0
	if not RenderingServer.get_rendering_device():
		return
	var contacts := preload("res://scripts/environment/crest_contacts.gd").new()
	contacts.name = "Ripples"
	add_child(contacts)
	var host := preload("res://scripts/environment/crest_host.gd").new()
	host.name = "Sea"
	host.sand_material = _material_library.get_material("islet_sand")
	for id in ["islet_sand", "beach_stone", "beach_bark", "beach_frond"]:
		host.shore_materials.append(_material_library.get_material(id))
	host.contacts = contacts
	contacts.sea = host
	contacts.level = level
	if has_node("OceanRegions"):
		$OceanRegions.populate(host, scheduler)
	if "pcg_plan" in self and self.pcg_plan and self.pcg_plan.valley:
		var field = self.pcg_plan.valley.field
		host.mainland_ground = _material_library.get_material("valley_ground")
		for id in ["valley_ground", "valley_cover", "beach_sedge"]:
			host.shore_materials.append(_material_library.get_material(id))
		host.shore_materials.append(_material_library.add_variant("valley_meadow", "beach_sedge",
				preload("res://assets/shaders/environment/meadow.gdshader")))
		var shrub := _material_library.add_variant("valley_shrub", "valley_cover",
				preload("res://assets/shaders/environment/valley_shrub.gdshader"))
		shrub.set_shader_parameter(&"leaf_ribs", preload("res://assets/textures/shrub_leaf_ribs.res"))
		host.shore_materials.append(shrub)
		for family in ["outpost_wood", "outpost_masonry"]:
			var finish := _material_library.add_variant("valley_" + family, family,
					preload("res://assets/shaders/environment/valley_structure.gdshader"))
			host.shore_materials.append(finish)
			# The kit and the original massing share water clipping, but only
			# Blender parts and furniture carry metric joinery charts.
			var kit := _material_library.add_variant("valley_kit_" + family, family, finish.shader)
			kit.set_shader_parameter("use_vertex_tint", true)
			kit.set_shader_parameter("joinery", 1.0 if family == "outpost_wood" else 2.0)
			kit.set_shader_parameter("joinery_uv", true)
			host.shore_materials.append(kit)
		host.valley_bed = {"center": field.RECT.get_center(), "width": field.WIDTH,
				"side": field.SIDE, "pixels": field.beds.duplicate(), "valley": true, "bottom": level + field.DEEP}
	water.add_child(host)


func _build_grass(patches: Array, material: Material) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 371
	var tuft := IsletAssets.grass_tuft(12)
	for patch in patches:
		var center := Vector2(patch[0], patch[1])
		var radii := Vector2(patch[2], patch[3])
		var transforms: Array[Transform3D] = []
		var count := int(300 * radii.x * radii.y)
		for i in count:
			var angle := rng.randf() * TAU
			var radius := sqrt(rng.randf()) * (1 + 0.16 * sin(3 * angle + 0.6) + 0.10 * cos(5 * angle))
			var point := center + radii * Vector2.from_angle(angle) * radius
			var y := height_at(point.x, point.y)
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.65, 1.25))
			transforms.append(Transform3D(basis, Vector3(point.x, y - 0.01, point.y)))
		_add_grass_batch(tuft, material, transforms)

func _add_grass_batch(tuft: Mesh, material: Material, transforms: Array[Transform3D]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = transforms.size() * 31 + 7
	var tints := PackedColorArray()
	for _index in transforms.size():
		# Per-instance tint breaks the "one tuft stamped everywhere" read.
		var warm := rng.randf_range(0.90, 1.08)
		tints.append(Color(warm * rng.randf_range(0.94, 1.04), warm * 0.98,
				warm * rng.randf_range(0.86, 0.98)))
	add_child(MeshBatch.build(tuft, material, transforms, tints))

func _build_dune_details(environment: Dictionary, clipped: ShaderMaterial) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4396
	var plumes := SurfaceTool.new()
	plumes.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sprouts: Array[Transform3D] = []
	for group: Array in environment["flower_groups_xz"]:
		for i in rng.randi_range(2, 5):
			var point := Vector2(group[0], group[1]) + Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(0.08, 0.43)
			var foot := Vector3(point.x, height_at(point.x, point.y)-0.01, point.y)
			IsletAssets.dune_plumes(plumes, foot, rng)
			sprouts.append(Transform3D(Basis(Vector3.UP, rng.randf()*TAU), foot))
	# Windblown volunteers thin out toward the wet strip.
	for i in 105:
		var angle := rng.randf()*TAU
		var point := _expand(ORIGIN + Vector2.from_angle(angle)*RADII*_coast_radius(angle)*rng.randf_range(0.46, 0.94))
		var size := rng.randf_range(0.50, 0.98)
		var basis := Basis(Vector3.UP, rng.randf()*TAU).scaled(Vector3.ONE*size)
		if _terrace_distance(point.x, point.y) > 0.15:
			sprouts.append(Transform3D(basis, Vector3(point.x, height_at(point.x, point.y)-0.01, point.y)))
	var foliage := StandardMaterial3D.new()
	foliage.vertex_color_use_as_albedo = true
	foliage.cull_mode = BaseMaterial3D.CULL_DISABLED
	_place_mesh(plumes.commit(), Vector3.ZERO, foliage)
	_add_grass_batch(IsletAssets.grass_tuft(), foliage, sprouts)

	var rock_material := StandardMaterial3D.new()
	rock_material.vertex_color_use_as_albedo = true
	for location: Array in environment["land_stones_xz"]:
		var size := rng.randf_range(0.42, 0.72)
		var pos := Vector3(location[0], height_at(location[0], location[1])-0.035, location[1])
		var rock := _place_mesh(PropsGen.make_shore_stone(rng), pos, rock_material)
		_add_mirror_rock(rock, clipped)
		rock.scale = Vector3(size, size*1.24, size)
		rock.rotation.y = rng.randf()*TAU
		rock.create_convex_collision()
		rock.get_child(-1).collision_layer = PhysicsLayers.SOLID_WORLD

	var shells := SurfaceTool.new()
	shells.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 26:
		var angle := rng.randf()*TAU
		var group := _expand(ORIGIN + Vector2.from_angle(angle)*RADII*_coast_radius(angle)*rng.randf_range(0.77, 0.95))
		for j in rng.randi_range(2, 6):
			var p := group + Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(0.03, 0.33)
			var foot := Vector3(p.x, height_at(p.x,p.y)+0.002, p.y)
			IsletAssets.add_shell(shells, foot, rng.randf_range(0.027, 0.083), rng.randf()*TAU, rng)
	_place_mesh(shells.commit(), Vector3.ZERO, foliage)

func _build_wall(clipped: ShaderMaterial) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 226
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	each_wall_stone(rng, func(center: Vector3, yaw: float, size: Vector3) -> void:
		IsletAssets.add_wall_stone(st, center, yaw, size, rng))
	var wall := _place_mesh(st.commit(), Vector3.ZERO, material)
	wall.name = "Wall"
	_add_mirror_rock(wall, clipped)
	wall.create_trimesh_collision()
	wall.get_child(-1).collision_layer = PhysicsLayers.SOLID_WORLD


func each_wall_stone(rng: RandomNumberGenerator, emit: Callable) -> void:
	for course in 3:
		var start := -10.70 + course * 0.28
		var end := -2.32 - course * 0.30
		while start < end - 0.1:
			var width := minf(rng.randf_range(0.33, 0.57), end - start)
			var x := start + width * 0.5
			var z := scale_point(Vector2(x, 0.45)).y + 0.3 * sin(x * 0.9)
			var yaw := -atan(0.27 * cos(x * 0.9)) + rng.randf_range(-0.07, 0.07)
			var size := Vector3(width + 0.012, rng.randf_range(0.15, 0.18), rng.randf_range(0.31, 0.40))
			var center := Vector3(x, height_at(x, z) + 0.055 + course * 0.133, z)
			emit.call(center, yaw, size)
			start += width

func _build_reef(clipped: ShaderMaterial) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 824
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	for center in REEFS:
		for offset in REEF_OFFSETS:
			var point: Vector2 = center + offset
			var rock := _place_mesh(PropsGen.make_shore_stone(rng), Vector3(point.x, height_at(point.x, point.y), point.y), material)
			_add_mirror_rock(rock, clipped)
			rock.rotation.y = rng.randf() * TAU
			rock.scale *= rng.randf_range(0.68, 1.05)
			rock.create_convex_collision()
			rock.get_child(-1).collision_layer = PhysicsLayers.SOLID_WORLD
	var stacks := SurfaceTool.new()
	stacks.begin(Mesh.PRIMITIVE_TRIANGLES)
	# A headland beyond the reef establishes a second depth plane in the beach view.
	for cluster in HEADLANDS:
		for i in 5:
			var radial := Vector2.from_angle(i*2.40)*sqrt(i)*0.49
			var point: Vector2 = cluster + radial
			var pos := Vector3(point.x, height_at(point.x,point.y)-0.08, point.y)
			var height := -pos.y + maxf(0.06, 0.97 - radial.length()*0.87) * rng.randf_range(0.65,1.24)
			IsletAssets.add_stack(stacks, pos, Vector2(rng.randf_range(0.43,0.77),rng.randf_range(0.34,0.61)), height, rng)
	var headland := _place_mesh(stacks.commit(), Vector3.ZERO, material)
	_add_mirror_rock(headland, clipped)
	headland.create_trimesh_collision()
	headland.get_child(-1).collision_layer = PhysicsLayers.SOLID_WORLD

# Share the mesh with the mirror. Its clipped material never enters the
# main camera or its shadow pass.
func _add_mirror_rock(source: MeshInstance3D, material: ShaderMaterial) -> void:
	var mirror := MeshInstance3D.new()
	mirror.mesh = source.mesh
	mirror.material_override = material
	mirror.layers = IslandProps.SHORE_MASK
	mirror.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	source.add_child(mirror)


func _place_mesh(mesh: Mesh, pos: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = pos
	add_child(node)
	return node
