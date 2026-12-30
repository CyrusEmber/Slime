extends RefCounted

const Plan := preload("res://scripts/pcg/valley_plan.gd")
const Field := Plan.Field
const Ecology := preload("res://scripts/pcg/mainland/ecology.gd")
const TREES := ["oak", "pine", "willow", "shore_pine"]
const Flora := preload("res://scripts/pcg/valley_flora.gd")
const Batch := preload("res://scripts/environment/mesh_batch.gd")
const Clearance := preload("res://scripts/pcg/meadow_clearance.gd")
const MEADOW_TILE := 16
const MEADOW_STEPS := 20
const ROOT_SIZE := 512
const PATCH_TILES := 3
const BLOCK_SIDE := MEADOW_TILE * 5
const PATCH_SIDE := BLOCK_SIDE * PATCH_TILES

var counts := {}
var habitats := {}
var harvest := {}
var _candidates := {}
var _recipes := {}
var _keys := {}
var _material: ShaderMaterial
var _grass: ShaderMaterial
var _floor_mesh: ArrayMesh
var _contacts: Array[Texture2D] = []
var _quality := 2
var _floor_instances: MultiMesh
var _patches: Array[MultiMesh] = []
var _batches := {}
var _base_shaders := {}
var _patch_shaders := {}
var _positions := PackedVector2Array()
var _shadow_instances: MultiMesh
var _clumps: NoiseTexture2D
var _terrain_layers: Texture2DArray
var _meadow_material: ShaderMaterial
var _library: RefCounted
var _prepared := {}
var _prepared_meadow := {}
var _clearance: Clearance
var reef_tiles := {}
var _rock_sources := {}
var _rock_texture: ImageTexture


func rock_at(at: Vector2) -> bool:
	return _clearance != null and Plan.BOUNDS.has_point(at) and _clearance.clearance(at) <= 0.15


func prepare(plan: RefCounted) -> void:
	_candidates = forage(plan)
	_refresh_rocks(plan, {})
	for z in Plan.COUNT:
		for x in Plan.COUNT:
			var key := Vector2i(x, z)
			var bounds := Plan.cell_bounds(key)
			if not bounds.intersects(Field.RECT):
				continue
			var masks := _masks(plan, bounds)
			_prepared_meadow[key] = _meadow_tiles(plan.valley, bounds.position, masks)
			# Mainland canopy exclusion still needs the final crown meshes.
			if plan.valley.mainland:
				continue
			var kinds := {}
			var groups := placements(plan.valley, key, bounds.position, masks, kinds, ["canopy", "understory"])
			_prepared[key] = [groups, kinds]


func sync(plan: RefCounted, cells: Dictionary, library: RefCounted, physics: bool, dirty: Dictionary,
		scheduler: Node = null) -> void:
	_library = library
	if _recipes.is_empty():
		_recipes = Flora.recipes()
	_material = library.get_material("valley_cover")
	_grass = library.get_material("beach_sedge")
	counts.clear()
	habitats.clear()
	var world: Plan = plan.valley
	if _prepared.is_empty() and _prepared_meadow.is_empty():
		_candidates = forage(plan)
		_refresh_rocks(plan, dirty)
	if not _rock_texture:
		_rock_texture = ImageTexture.create_from_image(Image.create_empty(1, 1, false, Image.FORMAT_RG8))
	var keys := cells.keys()
	if scheduler:
		keys.sort_custom(func(a, b):
			return scheduler.nearer(Plan.cell_bounds(a).get_center(), Plan.cell_bounds(b).get_center()))
	var batch_start := Time.get_ticks_usec()
	var shrubs := PackedVector3Array()
	var rebuilt := false
	for key: Vector2i in keys:
		var bounds := Plan.cell_bounds(key)
		if not bounds.intersects(Field.RECT):
			continue
		var masks := _masks(plan, bounds)
		var cell: Node3D = cells[key]
		var host := cell.get_node_or_null("Cover") as Node3D
		if not host or dirty.has(key) or _keys.get(key) != masks:
			if host:
				host.free()
			_keys[key] = masks
			host = Node3D.new()
			host.name = "Cover"
			cell.add_child(host)
			_cell(world, host, key, bounds.position, masks, physics, scheduler)
			rebuilt = true
			if scheduler and scheduler.batch_due(batch_start):
				await scheduler.phase()
				batch_start = Time.get_ticks_usec()
		shrubs.append_array(host.get_meta("shrub_roots"))
		for species: String in host.get_meta("counts"):
			counts[species] = counts.get(species, 0) + host.get_meta("counts")[species]
		for id: int in host.get_meta("habitats"):
			habitats[id] = habitats.get(id, 0) + host.get_meta("habitats")[id]
	if rebuilt:
		# Taper individual blades near roots instead of removing 0.8 m cells.
		for at: Vector2 in _candidates:
			shrubs.append(Vector3(at.x, at.y, 0.36))
		_rock_texture.set_image(_clearance.meadow_image(shrubs))
	_resolve_fungi(cells)


func _resolve_fungi(cells: Dictionary) -> void:
	# Use the final canopy, including trees relocated around buildings.
	# Keep the original verge slot and all gameplay clearance checks.
	harvest = _candidates.duplicate()
	for at: Vector2 in harvest:
		if harvest[at] == "fungi" and not under_crown(cells, at):
			harvest[at] = "near"


func under_crown(cells: Dictionary, at: Vector2) -> bool:
	var key := Plan.cell_at(at)
	for z in range(key.y - 1, key.y + 2):
		for x in range(key.x - 1, key.x + 2):
			var cell: Node3D = cells.get(Vector2i(x, z))
			if not cell or not cell.has_node("Cover"):
				continue
			for crown: Rect2 in cell.get_node("Cover").get_meta("crowns"):
				if ((at - crown.get_center()) / (crown.size * 0.5)).length_squared() <= 1.0:
					return true
	return false


## Mask only overlapping cells. PCG patches replace natural cover of the
## requested class. They do not shift RNG draws anywhere else in the cell.
func _masks(plan: RefCounted, bounds: Rect2) -> Array[Dictionary]:
	var masks: Array[Dictionary] = []
	for at: Vector2 in _candidates:
		if bounds.grow(2.5).has_point(at):
			masks.append({"plot": at, "fungi": _candidates[at] == "fungi"})
	for reserve: Rect2 in plan.valley.routes.reservations:
		if reserve.intersects(bounds):
			var mask := {"lot": reserve}
			if plan.valley.mainland:
				mask.merge(plan.valley.routes.meadow_masks.get(reserve, {}))
			masks.append(mask)
	for site: Dictionary in plan.buildings:
		var lot: Rect2 = site.bounds.grow(1.1)
		if lot.intersects(bounds):
			masks.append({"lot": lot})
	for zone: Dictionary in plan.regions:
		var result: Dictionary = plan.results[zone.id]
		var kind: String = result.kind
		if kind not in ["all", "grove", "flowers", "rocks"]:
			continue
		var at := Vector2(zone.x, zone.z)
		var r := Vector2(zone.rx, zone.rz)
		if Rect2(at - r, 2 * r).intersects(bounds):
			masks.append({"at": at, "r": r, "kind": kind})
	return masks


## Resolve rocks first so deferred verges and neighboring cells see the same
## footprints. The worker can run this pass without loading tree resources.
func _refresh_rocks(plan: RefCounted, dirty: Dictionary) -> void:
	var changed := false
	for z in Plan.COUNT:
		for x in Plan.COUNT:
			var key := Vector2i(x, z)
			var bounds := Plan.cell_bounds(key)
			if not bounds.intersects(Field.RECT):
				continue
			var masks := _masks(plan, bounds)
			if _keys.get(key) == masks and not dirty.has(key):
				continue
			var groups := placements(plan.valley, key, bounds.position, masks, {}, ["canopy"], true)
			var rocks := {}
			for id in Flora.STONES:
				rocks[id] = groups[id]
			if _rock_sources.get(key) == rocks:
				continue
			_rock_sources[key] = rocks
			changed = true
			# A rock can extend across a cell edge, including diagonals.
			for dz in range(-1, 2):
				for dx in range(-1, 2):
					_keys.erase(key + Vector2i(dx, dz))
	if not changed and _clearance:
		return
	_clearance = Clearance.new()
	var faces := PackedVector3Array()
	for id in Flora.STONES:
		var mesh: ArrayMesh = _recipes[id].mesh
		var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var triangles := mesh.get_faces()
		for key: Vector2i in _rock_sources:
			var corner := Plan.cell_bounds(key).position
			for pose: Transform3D in _rock_sources[key][id]:
				var transform := pose.translated(Vector3(corner.x, 0, corner.y))
				_clearance.stamp(vertices, transform)
				var bounds := transform * mesh.get_aabb()
				var level: float = plan.valley.field.water_level
				if bounds.position.y <= level + 1.0 and bounds.end.y >= level - 2.0:
					faces.append_array(transform * triangles)
	reef_tiles = preload("res://scripts/environment/reef_bed.gd").build(faces)


func placements(world: Plan, key: Vector2i, corner: Vector2, masks: Array[Dictionary], kinds: Dictionary,
		layers := ["canopy", "understory", "verge"], rocks_only := false) -> Dictionary:
	var field := world.field
	var trees := Batch.tree_recipes(_library) if world.mainland and not rocks_only else null
	var groups := {}
	for species in TREES:
		groups[species] = [] as Array[Transform3D]
	var patches := world.meadow_patches
	for id: String in _recipes:
		groups[id] = [] as Array[Transform3D]
	for layer in layers:
		var rng := world.stream(layer, key)
		var canopy: bool = layer == "canopy"
		var verge: bool = layer == "verge"
		var steps := 16 if canopy else 32
		if verge:
			steps = 80
		var step := float(Plan.CELL) / steps
		for row in steps:
			for col in steps:
				var pos := Vector2(col + rng.randf_range(0.12, 0.88), row + rng.randf_range(0.12, 0.88)) * step
				var chance := rng.randf()
				var variety := rng.randf()
				var yaw := rng.randf() * TAU
				var at := corner + pos
				if not Field.RECT.has_point(at):
					continue
				if verge and (field.track[Field.nearest(at)] > 0.01 or not _near_lane(field, at, 2.8)):
					continue
				var height := field.height(at)
				var y := height - field.water_level
				if y < -0.33 or world.reserved(at, not canopy):
					continue
				var habitat := field.habitat(at)
				var density := field.vegetation[Field.nearest(at)]
				var gradient := field.gradient(at)
				var grade := gradient.length()
				var species := ""
				var scale := 1.0
				if canopy:
					if habitat == Field.Habitat.UPLAND:
						var bare := smoothstep(0.36, 1.28, grade) + smoothstep(13, 25, y)
						var seam := 0.5 + 0.5 * sin(at.x * 0.39 + at.y * 0.12 + y * 0.81)
						if chance < (0.19 + 0.45 * seam) * clampf(bare, 0.14, 1.0):
							species = Flora.STONES[clampi(int(variety * 3.0), 0, 2)]
							scale = 0.92 + 1.35 * seam + 0.28 * sin(yaw)
						elif grade < 0.82 and y < 22 and chance < 0.31 + 0.59 * density:
							species = "pine"
							scale = lerpf(0.69, 1.34, variety) * (1.0 - smoothstep(16, 30, y) * 0.6)
					elif y > 0.52 and grade < 0.39 and chance < smoothstep(0.32, 0.96, density) * 0.92:
						species = "pine" if variety < 0.18 + 0.41 * smoothstep(2, 9, y) else "oak"
						scale = 0.76 + 0.52 * density + 0.29 * sin(yaw)
					elif chance > 0.92 and y < 9.0:
						species = "rock"
						scale = 0.39 + variety * 0.97
				elif not verge and habitat in [Field.Habitat.MARSH, Field.Habitat.REEDBED] and chance < 0.79:
					species = "reed"
					scale = 1.29 + 1.27 * variety
				elif y >= 0.14 and grade < 0.65:
					var patch := patches.get_noise_2dv(at)
					if not verge and chance < 0.065 and y > 0.57:
						species = "hedge" if variety < 0.55 else "thicket"
						scale = 0.89 + 0.74 * variety
					elif chance < (0.78 if verge else 0.48 + 0.24 * density) + patch * 0.58:
						var flowers := patch + 0.28 * variety > (0.30 if verge else 0.51)
						if flowers and y > 0.52:
							species = "bloom"
						elif not verge and habitat == Field.Habitat.WOODS and patch > -0.08 and variety > 0.49:
							species = "fern"
						scale = (0.78 + 0.82 * variety) * (1.0 + 0.32 * patch)
				if rocks_only and species not in Flora.STONES:
					continue
				if world.mainland and canopy and not rocks_only and habitat != Field.Habitat.UPLAND \
						and y > 0.52 and grade < 0.39 and species != "rock":
					var mix := Ecology.new(field, at, y, density)
					if species.is_empty():
						# A sparse windbreak can extend beyond the ordinary woodland mask.
						if y < 0.85 or chance >= 0.13 * mix.coast:
							continue
						species = "pine"
						scale = lerpf(0.72, 1.0, variety)
					else:
						if chance < 0.28 * mix.wet + 0.11 * mix.coast:
							continue
						var conifers := 0.10 + 0.84 * (mix.coast + mix.hill) - 0.08 * mix.woods
						species = "pine" if variety < conifers else "oak"
					scale *= 1.0 - 0.26 * mix.coast - 0.12 * mix.wet
					if species == "pine" and mix.coast > 0.35:
						species = "shore_pine"
						# Local +X grows inland. Use the coastline, not transient weather.
						var inland := Vector2(
								field.ocean_margin(at + Vector2.RIGHT * 6) - field.ocean_margin(at + Vector2.LEFT * 6),
								field.ocean_margin(at + Vector2.DOWN * 6) - field.ocean_margin(at + Vector2.UP * 6))
						yaw = -inland.angle() + 0.17 * sin(yaw)
					elif species == "oak" and mix.wet > 0.36:
						species = "willow"
						var lowest := height
						var variation := 0.18 * sin(yaw)
						for dir: Vector2 in Ecology.DIRECTIONS:
							var bank := field.height(at + dir * 7.0)
							if bank < lowest:
								lowest = bank
								yaw = -dir.angle() + variation
				elif world.mainland and species in ["bloom", "hedge", "thicket"]:
					var mix := Ecology.new(field, at, y, density)
					if species == "bloom":
						if variety < mix.woods * 0.82:
							species = "fern"
						elif variety < mix.woods * 0.82 + mix.wet * 0.86 and y < 1.1:
							species = "reed"
						elif variety < 0.30 + 0.6 * (mix.coast + mix.hill) + 0.45 * mix.wet:
							continue
						scale *= 1.0 - 0.24 * mix.coast
					else:
						scale *= 1.0 - 0.32 * mix.coast - 0.18 * mix.hill
				if species.is_empty() or _excluded(at, species, masks):
					continue
				if canopy and _near_lane(field, at, scale * 1.2):
					continue
				var stone := species in Flora.STONES
				if stone and grade > 0.18:
					# Local X follows the contour and Z descends the slope.
					yaw = atan2(-gradient.x, -gradient.y) + sin(yaw) * 0.41
				var basis := Basis(Vector3.UP, yaw)
				var place := Vector3(pos.x, height, pos.y)
				if stone or species in ["hedge", "thicket", "bloom", "fern"]:
					var normal := Vector3(-gradient.x, 1, -gradient.y).normalized()
					basis = Basis(Quaternion(Vector3.UP, normal)) * basis
					place -= normal * scale * (0.11 if stone else 0.023)
				basis = basis.scaled_local(Vector3.ONE * scale)
				if trees and species in TREES:
					# Match the variant seed and world pose used by the batch below.
					var parts := trees.get_parts(species, hash(at))
					var crown: Mesh = parts.back().mesh
					var pose := Transform3D(basis, Vector3(at.x, height, at.y))
					var placement: AABB = crown.get_meta(&"placement_bounds", crown.get_aabb())
					if world.mainland.obscures_capital(pose, placement):
						continue
				groups[species].append(Transform3D(basis, place))
				kinds[habitat] = kinds.get(habitat, 0) + 1
	if trees:
		_fit_cover(world, corner, masks, groups, trees)
	return groups


# A trunk outside the lot can still put branches through a roof. Keep the
# original draw and search in this cell, so no later random stream shifts.
func _fit_cover(world: Plan, corner: Vector2, masks: Array[Dictionary], groups: Dictionary,
		trees: RefCounted) -> void:
	var lots: Array[Rect2] = []
	var cell := Rect2(corner, Vector2.ONE * Plan.CELL)
	for site in world.sites:
		if cell.grow(10).intersects(site.bounds):
			lots.append(site.bounds)
	for rect in world.routes.reservations:
		if cell.grow(10).intersects(rect):
			lots.append(rect)
	var bridges := []
	for link in world.routes.bridges:
		var start := Vector2(link.start.x, link.start.z)
		var end := Vector2(link.end.x, link.end.z)
		if cell.grow(10).intersects(Rect2(start, end - start).abs().grow(0.01)):
			bridges.append([start, end, 1.86 if link.causeway else 1.57])
	if lots.is_empty() and bridges.is_empty():
		return
	var roots := PackedVector2Array()
	for id in TREES:
		for pose: Transform3D in groups[id]:
			roots.append(corner + Vector2(pose.origin.x, pose.origin.z))
	var index := 0
	for id in TREES + ["bloom", "fern", "hedge", "thicket"]:
		var canopy: bool = id in TREES
		if not canopy and bridges.is_empty():
			continue
		var poses: Array[Transform3D] = groups.get(id, [] as Array[Transform3D])
		for i in poses.size():
			var pose := poses[i]
			var source := corner + Vector2(pose.origin.x, pose.origin.z)
			var scale := pose.basis.get_scale().x
			var variant: Mesh
			var crown := AABB()
			var radius := scale * 0.6
			var box := Rect2()
			if canopy:
				variant = trees.get_parts(id, hash(source)).back().mesh
				crown = variant.get_meta(&"placement_bounds", variant.get_aabb()).merge(variant.get_aabb())
				var envelope := Transform3D(pose.basis, Vector3.ZERO) * crown
				box = Rect2(envelope.position.x, envelope.position.z, envelope.size.x, envelope.size.z)
				radius = maxf(envelope.size.x, envelope.size.z) * 0.5
				index += 1
			if not _conflict(source, box, radius, lots, bridges):
				continue
			for attempt in 720:
				var offset := Vector2.from_angle(attempt * 2.399963) * sqrt(attempt + 1) * (0.72 if canopy else 0.25)
				var local := Vector2(pose.origin.x, pose.origin.z) + offset
				var at := corner + local
				if not cell.has_point(at) or not Field.RECT.has_point(at) or world.reserved(at, not canopy) \
						or _excluded(at, id, masks) or _conflict(at, box, radius, lots, bridges):
					continue
				var height := world.field.height(at)
				var slope := world.field.gradient(at)
				if height < world.field.water_level + (0.52 if canopy else 0.14) or slope.length() > (0.39 if canopy else 0.65):
					continue
				var target := Vector3(local.x, height, local.y)
				if canopy:
					if _near_lane(world.field, at, scale * 1.2) or \
							trees.get_parts(id, hash(at)).back().mesh != variant:
						continue
					var global := Transform3D(pose.basis, Vector3(at.x, height, at.y))
					if world.mainland.obscures_capital(global, crown):
						continue
					var crowded := false
					for other in roots:
						if other != source and other.distance_to(at) < 1.6 * scale:
							crowded = true
							break
					if crowded:
						continue
					roots[index - 1] = at
				else:
					var normal := Vector3(-slope.x, 1, -slope.y).normalized()
					pose.basis = Basis(Quaternion(pose.basis.y.normalized(), normal)) * pose.basis
					target -= normal * scale * 0.023
				poses[i] = Transform3D(pose.basis, target)
				break
			if poses[i].origin == pose.origin:
				push_warning("No clear %s position in cell near %s" % [id, source])


static func _conflict(at: Vector2, box: Rect2, radius: float, lots: Array[Rect2], bridges: Array) -> bool:
	if box.has_area():
		box.position += at
		for lot in lots:
			if box.intersects(lot):
				return true
	for span in bridges:
		var closest := Geometry2D.get_closest_point_to_segment(at, span[0], span[1])
		if at.distance_to(closest) < span[2] + radius:
			return true
	return false


func _cell(world: Plan, host: Node3D, key: Vector2i, corner: Vector2, masks: Array[Dictionary],
		physics: bool, scheduler: Node = null) -> void:
	var kinds := {}
	# Verge has an independent cell stream and only yields decorative plants.
	# Skip the 80 x 80 lane search entirely until the cell approaches.
	if scheduler and scheduler.near_landing(Plan.cell_bounds(key).get_center()):
		scheduler = null
	var groups: Dictionary
	if _prepared.has(key):
		groups = _prepared[key][0]
		kinds = _prepared[key][1]
		_prepared.erase(key)
		if not scheduler:
			var verge := placements(world, key, corner, masks, kinds, ["verge"])
			for id in verge:
				groups[id].append_array(verge[id])
	else:
		groups = placements(world, key, corner, masks, kinds,
				["canopy", "understory"] if scheduler else ["canopy", "understory", "verge"])
	var tiles: Array[Dictionary]
	if _prepared_meadow.has(key):
		tiles = _prepared_meadow[key]
		_prepared_meadow.erase(key)
	else:
		tiles = _meadow_tiles(world, corner, masks)
	var totals := {}
	var obstacles := PackedVector3Array()
	var shrubs := PackedVector3Array()
	var trees: Array[Dictionary] = []
	var crowns: Array[Rect2] = []
	var recipes := Batch.tree_recipes(_library)
	var detail := {}
	for id: String in groups:
		var poses: Array[Transform3D] = groups[id]
		if poses.is_empty():
			continue
		totals[id] = poses.size()
		if id in TREES or id in ["hedge", "thicket"] or id in Flora.STONES:
			for pose in poses:
				var at := corner + Vector2(pose.origin.x, pose.origin.z)
				var radius := (1.25 if id in Flora.STONES else 0.65) * pose.basis.get_scale().x
				obstacles.append(Vector3(at.x, at.y, radius))
				if id == "hedge":
					shrubs.append(Vector3(at.x, at.y, pose.basis.get_scale().x))
		if id in TREES:
			for pose in poses:
				var at := corner + Vector2(pose.origin.x, pose.origin.z)
				trees.append({"asset": id, "seed": hash(at), "transform": pose})
				var mesh: Mesh = recipes.get_parts(id, hash(at)).back().mesh
				# Fungi follow the final pose and the seeded source footprint, never card size.
				var footprint: AABB = mesh.get_meta(&"placement_bounds")
				var box := pose * footprint
				crowns.append(Rect2(corner + Vector2(box.position.x, box.position.z),
						Vector2(box.size.x, box.size.z)))
			continue
		var recipe: Dictionary = _recipes[id]
		if scheduler and recipe.grass and not recipe.solid:
			detail[id] = poses
			continue
		_attach_mesh(host, id, poses, physics, corner)
		if physics and recipe.solid:
			for pose in poses:
				var body := StaticBody3D.new()
				body.collision_layer = PhysicsLayers.SOLID_WORLD
				body.set_meta(&"surface_material", &"rock" if id in Flora.STONES else &"wood")
				body.transform = Transform3D(pose.basis.orthonormalized(), pose.origin)
				if _library.has_meta(&"compact_contacts"):
					var owner_id := body.create_shape_owner(body)
					var scale_basis := Basis.from_scale(pose.basis.get_scale())
					body.shape_owner_set_transform(owner_id, Transform3D(scale_basis, Vector3.ZERO))
					body.shape_owner_add_shape(owner_id, recipe.solid)
				else:
					var shape := CollisionShape3D.new()
					shape.shape = recipe.solid
					shape.scale = pose.basis.get_scale()
					body.add_child(shape)
				host.add_child(body)
	if Batch.attach_trees(host, trees, _library, physics, preload("res://scripts/environment/island_props.gd").SHORE_MASK) \
			and physics and not trees.is_empty() and RenderingServer.get_rendering_device():
		var forest := preload("res://scripts/pcg/forest_hlod.gd").new()
		forest.name = "ForestHLOD"
		forest.setup(host.get_node("Trees"), trees, _library)
		host.add_child(forest)
	host.set_meta("counts", totals)
	host.set_meta("wildlife_obstacles", obstacles)
	host.set_meta("shrub_roots", shrubs)
	host.set_meta("crowns", crowns)
	host.set_meta("habitats", kinds)
	if scheduler:
		scheduler.queue_detail(Plan.cell_bounds(key).get_center(),
				_attach_detail.bind(host, detail, world, key, corner, masks, tiles))
	else:
		_attach_meadow(host, tiles)


func _attach_detail(host: Node3D, groups: Dictionary, world: Plan, key: Vector2i,
		corner: Vector2, masks: Array[Dictionary], tiles: Array[Dictionary]) -> void:
	if not is_instance_valid(host) or not host.is_inside_tree():
		return
	var kinds := {}
	var verge := placements(world, key, corner, masks, kinds, ["verge"])
	var totals: Dictionary = host.get_meta("counts")
	var local: Dictionary = host.get_meta("habitats")
	for id: String in verge:
		if verge[id].is_empty():
			continue
		if not groups.has(id):
			groups[id] = [] as Array[Transform3D]
		groups[id].append_array(verge[id])
		totals[id] = groups[id].size()
		counts[id] = counts.get(id, 0) + verge[id].size()
	for id: int in kinds:
		local[id] = local.get(id, 0) + kinds[id]
		habitats[id] = habitats.get(id, 0) + kinds[id]
	for id: String in groups:
		_attach_mesh(host, id, groups[id], true)
	_attach_meadow(host, tiles)


## Rank one periodic field across all nine tiles, including the outer wrap.
## Only the counts depend on noise. Instance buffers stay in spatial order.
static func _patch_counts() -> PackedByteArray:
	var noise := FastNoiseLite.new()
	noise.seed = 7381
	noise.frequency = 0.085
	noise.fractal_octaves = 3
	var blocks := PATCH_SIDE * PATCH_SIDE
	var ranked := PackedInt32Array()
	ranked.resize(blocks)
	for y in PATCH_SIDE:
		for x in PATCH_SIDE:
			var block := y * PATCH_SIDE + x
			# Blend opposite samples across the last four metres on each axis.
			# The value and slope converge to the same field across the wrap.
			var u := smoothstep(PATCH_SIDE - 20, PATCH_SIDE, x)
			var v := smoothstep(PATCH_SIDE - 20, PATCH_SIDE, y)
			var value := noise.get_noise_2d(x, y)
			if u > 0.0:
				value = lerpf(value, noise.get_noise_2d(x - PATCH_SIDE, y), u)
			if v > 0.0:
				var other := noise.get_noise_2d(x, y - PATCH_SIDE)
				if u > 0.0:
					other = lerpf(other, noise.get_noise_2d(x - PATCH_SIDE, y - PATCH_SIDE), u)
				value = lerpf(value, other, v)
			ranked[block] = roundi((value + 1.0) * 8192) * blocks + block
	ranked.sort()
	var counts := PackedByteArray()
	counts.resize(blocks)
	var outer := roundi(blocks * 0.40)
	var inner := roundi(blocks * 0.26)
	for limit in [outer, blocks - outer - inner, inner]:
		for rank in limit:
			counts[ranked[rank] % blocks] += 1
	return counts


static func _patch_index(layer: int) -> int:
	var side := Plan.COUNT * Plan.CELL / MEADOW_TILE
	var origin := Vector2i(Plan.BOUNDS.position / MEADOW_TILE)
	var tile := origin + Vector2i(layer % side, layer / side)
	return posmod(tile.y, PATCH_TILES) * PATCH_TILES + posmod(tile.x, PATCH_TILES)


## Low reuses Medium's exact planted roots. Build only on first use.
func _prepare_patches() -> void:
	var counts := _patch_counts()
	var size := ROOT_SIZE * PATCH_TILES
	var roots := PackedByteArray()
	roots.resize(size * size)
	for tile in PATCH_TILES * PATCH_TILES:
		var offset := Vector2i(tile % PATCH_TILES, tile / PATCH_TILES)
		var indices := PackedInt32Array()
		for y in BLOCK_SIDE:
			var start := (offset.y * BLOCK_SIDE + y) * PATCH_SIDE + offset.x * BLOCK_SIDE
			for x in BLOCK_SIDE:
				for group in counts[start + x]:
					indices.append((y * BLOCK_SIDE + x) * 3 + group)
		var patch := MultiMesh.new()
		patch.mesh = _floor_mesh
		patch.transform_format = MultiMesh.TRANSFORM_3D
		patch.use_custom_data = true
		patch.instance_count = indices.size()
		var corner := Vector2(offset * MEADOW_TILE)
		for i in indices.size():
			var index := indices[i]
			patch.set_instance_transform(i, _floor_instances.get_instance_transform(index))
			patch.set_instance_custom_data(i, _floor_instances.get_instance_custom_data(index))
			_stamp_root(roots, _positions[index] + corner, size)
		_patches.append(patch)
	var shadow := Image.create_from_data(size, size, false, Image.FORMAT_R8, roots)
	shadow.generate_mipmaps()
	_contacts[0] = ImageTexture.create_from_image(shadow)
	_positions.clear()


## Adapted from GodotGrass 3785bec8 create_grass_multimesh (MIT, Ethan Truong).
## Share the jittered blade transforms across tiles. Only terrain data varies.
func _prepare_blades() -> void:
	_floor_mesh = Flora.meadow_floor()
	_floor_instances = MultiMesh.new()
	_floor_instances.mesh = _floor_mesh
	_floor_instances.transform_format = MultiMesh.TRANSFORM_3D
	_floor_instances.use_custom_data = true
	var rows := MEADOW_TILE * 10
	var quarter := (rows * rows) >> 2
	_positions.resize(rows * rows)
	var step := float(MEADOW_TILE) / MEADOW_STEPS
	_floor_instances.instance_count = rows * rows
	_shadow_instances = MultiMesh.new()
	_shadow_instances.mesh = Flora.meadow_floor(true)
	_shadow_instances.transform_format = MultiMesh.TRANSFORM_3D
	_shadow_instances.use_custom_data = true
	_shadow_instances.instance_count = (rows * rows) >> 1
	var rng := RandomNumberGenerator.new()
	rng.seed = 7381
	for z in rows:
		for x in rows:
			var pos := Vector2(x + rng.randf_range(0.05, 0.95), z + rng.randf_range(0.05, 0.95)) * 0.1
			var cell := (pos / step).floor()
			var delta := pos - (cell + Vector2.ONE * 0.5) * step
			# Each 2x2 block contributes two diagonal roots, then a third and fourth.
			var group := ((x ^ z) & 1) * 2 + (z & 1)
			# Vary which diagonal root survives on Low without advancing the placement RNG.
			var block := Vector2i(x >> 1, z >> 1)
			if group < 2:
				group ^= hash(block) & 1
			var original := group * quarter + block.y * (rows >> 1) + block.x
			var index := (block.y * (rows >> 1) + block.x) * 3 + group if group < 3 else original
			_positions[index] = pos
			var pose := Transform3D(Basis(), Vector3(pos.x, 0, pos.y))
			var sample := Color(delta.x, delta.y, cell.x, cell.y)
			_floor_instances.set_instance_transform(index, pose)
			_floor_instances.set_instance_custom_data(index, sample)
			# Alternate existing roots in both axes. Never re-roll the visible field.
			if group < 2:
				_shadow_instances.set_instance_transform(original, pose)
				_shadow_instances.set_instance_custom_data(original, sample)
	_build_contacts(quarter)
	_bind_blades()


func _build_contacts(quarter: int) -> void:
	var roots := PackedByteArray()
	roots.resize(ROOT_SIZE * ROOT_SIZE)
	_contacts.resize(1)
	var stamped := 0
	for count in [3, 4]:
		for i in range(stamped, quarter * count):
			_stamp_root(roots, _positions[i])
		stamped = quarter * count
		var shadow := Image.create_from_data(ROOT_SIZE, ROOT_SIZE, false, Image.FORMAT_R8, roots)
		shadow.generate_mipmaps()
		_contacts.append(ImageTexture.create_from_image(shadow))


func _bind_blades() -> void:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	_clumps = NoiseTexture2D.new()
	_clumps.width = 256
	_clumps.height = 256
	_clumps.seamless = true
	_clumps.noise = noise
	# One shared material keeps mirror clipping and weather updates independent of tile count.
	if not _library.has_material("valley_meadow"):
		_library.add_variant("valley_meadow", "beach_sedge",
				preload("res://assets/shaders/environment/meadow.gdshader"))
	_meadow_material = _library.get_material("valley_meadow")
	# Fill depth with nearby opaque blades before masked crowns and the terrain behind them.
	_meadow_material.render_priority = -3
	_library.get_material("beach_frond").render_priority = -2
	_meadow_material.set_shader_parameter("clump_noise", _clumps)
	_meadow_material.set_shader_parameter("rock_distance", _rock_texture)
	_meadow_material.set_shader_parameter("rock_bounds", Vector4(Plan.BOUNDS.position.x,
			Plan.BOUNDS.position.y, Plan.BOUNDS.size.x, Clearance.RANGE_M))
	var side := Plan.COUNT * Plan.CELL / MEADOW_TILE
	var grids: Array[Image] = []
	grids.resize(side * side)
	grids.fill(Image.create_empty(MEADOW_STEPS, MEADOW_STEPS, false, Image.FORMAT_RGBAF))
	_terrain_layers = Texture2DArray.new()
	var error := _terrain_layers.create_from_images(grids)
	if error != OK:
		push_error("Meadow terrain layers: " + error_string(error))
		return
	_meadow_material.set_shader_parameter("ground_grid", _terrain_layers)
	var ground: ShaderMaterial = _library.get_material("valley_ground")
	set_grass_quality(_quality)
	ground.set_shader_parameter("litter", preload("res://assets/textures/meadow_litter.res"))
	ground.set_shader_parameter("cover_grid", _terrain_layers)
	ground.set_shader_parameter("rock_distance", _rock_texture)
	ground.set_shader_parameter("rock_bounds", _meadow_material.get_shader_parameter("rock_bounds"))


func set_grass_quality(quality: int) -> void:
	var was_low := _quality == 0
	_quality = clampi(quality, 0, 2)
	if not _floor_instances:
		return
	var low := _quality == 0
	if low and _patches.is_empty():
		_prepare_patches()
	if low != was_low:
		for layer: int in _batches:
			var batch = _batches[layer]
			if is_instance_valid(batch):
				batch.multimesh = _patches[_patch_index(layer)] if low else _floor_instances
	var total := _floor_instances.instance_count
	_floor_instances.visible_instance_count = total if _quality == 2 else (total >> 2) * 3
	_shadow_instances.visible_instance_count = _shadow_instances.instance_count if _quality == 2 else 0
	# Keep the original constant UV scale in both full-coverage shaders.
	for material: ShaderMaterial in [_meadow_material, _library.get_material("valley_ground")]:
		var source: Shader = _library.vegetation_shader(material.shader, false)
		var dry := source != material.shader
		if low and not _patch_shaders.has(material):
			_base_shaders[material] = source
			var shader := Shader.new()
			shader.code = "#define MEADOW_ROOT_PERIOD %d.0\n" % (MEADOW_TILE * PATCH_TILES) + source.code
			_patch_shaders[material] = shader
		if low or was_low:
			var target: Shader = _patch_shaders[material] if low else _base_shaders[material]
			material.shader = _library.vegetation_shader(target, dry)
		material.set_shader_parameter("root_shadow", _contacts[_quality])


## The same jittered roots repeat on every tile. Wrap the soft contact footprint
## at both edges so a single small texture works for all weather and wind states.
static func _stamp_root(roots: PackedByteArray, pos: Vector2, size := ROOT_SIZE) -> void:
	var center := pos * (float(ROOT_SIZE) / MEADOW_TILE) - Vector2.ONE * 0.5
	var origin := Vector2i(center.floor())
	for z in range(origin.y - 1, origin.y + 3):
		for x in range(origin.x - 1, origin.x + 3):
			var weight := maxf(0.0, 1.0 - center.distance_squared_to(Vector2(x, z)) * 0.25)
			var index := posmod(z, size) * size + posmod(x, size)
			roots[index] = maxi(roots[index], roundi(255.0 * weight * weight))


func _attach_meadow(host: Node3D, tiles: Array[Dictionary]) -> void:
	if tiles.is_empty():
		return
	if not _floor_instances:
		_prepare_blades()
	var layer := Node3D.new()
	layer.name = "Meadow"
	host.add_child(layer)
	for tile in tiles:
		_terrain_layers.update_layer(tile.grid, tile.index)
		var batch := MultiMeshInstance3D.new()
		_batches[tile.index] = batch
		batch.multimesh = _patches[_patch_index(tile.index)] if _quality == 0 else _floor_instances
		batch.material_override = _meadow_material
		batch.layers |= preload("res://scripts/environment/island_props.gd").SHORE_MASK
		batch.set_instance_shader_parameter("terrain_layer", tile.index)
		batch.position = Vector3(tile.offset.x, 0, tile.offset.y)
		batch.custom_aabb = tile.bounds
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batch.extra_cull_margin = 1.6
		batch.visibility_range_end = 36.0
		batch.visibility_range_end_margin = 2.0
		layer.add_child(batch)
		var shadow := MultiMeshInstance3D.new()
		shadow.name = "BladeShadows"
		shadow.multimesh = _shadow_instances
		shadow.material_override = _meadow_material
		shadow.set_instance_shader_parameter("terrain_layer", tile.index)
		shadow.custom_aabb = batch.custom_aabb
		shadow.extra_cull_margin = batch.extra_cull_margin
		shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		shadow.visibility_range_end = _blade_shadow_range(tile.bounds)
		batch.add_child(shadow)


static func _blade_shadow_range(bounds: AABB) -> float:
	# Godot measures from the AABB centre. meadow.gdshader rejects roots
	# at 11 m before wind. A half-cell diagonal on the steepest accepted
	# grade plus burial is < 0.42 m (0.4 * sqrt(2) * 0.69 + 0.018).
	var extent := bounds.size * 0.5
	extent.y += 0.42
	return minf(25.0, 11.01 + extent.length())


static func _meadow_tiles(world: Plan, corner: Vector2,
		masks: Array[Dictionary]) -> Array[Dictionary]:
	var tiles: Array[Dictionary] = []
	for z in Plan.CELL / MEADOW_TILE:
		for x in Plan.CELL / MEADOW_TILE:
			var offset := Vector2(x, z) * MEADOW_TILE
			var tile := _meadow_tile(world, corner, offset, masks)
			if not tile.is_empty():
				tiles.append(tile)
	return tiles


## Mushroom habitat is independent of the density of the short grass.
static func forest_floor(world: Plan, at: Vector2) -> bool:
	var field := world.field
	if field.vegetation.is_empty():
		return false
	var density := field.vegetation[Field.nearest(at)]
	if density <= 0.65 or field.habitat(at) != Field.Habitat.WOODS:
		return false
	var patch := world.meadow_patches.get_noise_2dv(at)
	return density > (0.64 + 0.10 * patch if world.mainland else 0.72 + 0.26 * patch)


static func _growth(above: float, grade: float, density: float, patch: float) -> float:
	var bank := smoothstep(0.26, 0.98, above)
	var upland := 1.0 - smoothstep(8.0, 22.0, above)
	var slope := 1.0 - smoothstep(0.27, 0.69, grade)
	var shade := smoothstep(0.51, 0.80, density)
	var understory := 1.0 - shade * clampf(0.62 - 0.48 * patch, 0.32, 0.84)
	return bank * upland * slope * understory


## Keep the work fronts clear. Fade in short grass across the unused grading
## margin instead of cutting it off at the tree reservation around the site.
static func _yard_growth(world: Plan, at: Vector2) -> float:
	for site in world.sites:
		var bounds: Rect2 = site.bounds
		if not bounds.grow(2.0).has_point(at):
			continue
		var p: Vector2 = at - site.at
		var core: Rect2
		match site.kind:
			"mill", "timber", "pottery":
				# West workyard (including the mill's two fields), east housing rows.
				var half := bounds.size * 0.5
				var inset := 0.0 if p.x < 0.0 and site.kind == "mill" else 0.45
				core = bounds.grow(-inset)
				if absf(p.y) < 4.8 and p.x > 0.0:
					# The cart, stalls and troughs stop before the east entrance.
					core.end.x = site.at.x + half.x - 2.0
			"mine":
				# Talus extends past the west edge. The two workshops face the rail.
				core = bounds.grow_individual(1.0, -1.0, -1.0, -1.0)
			"harbour":
				# Leave the loading bays, warehouse, cart and lighthouse unobstructed.
				core = bounds.grow_individual(-0.4, -0.25, -1.2, -0.5)
			"ruins":
				# The flooded lock rotates with the bank.
				return smoothstep(5.9, 7.6, p.length())
			_:
				core = bounds
		var distance := at.distance_to(at.clamp(core.position, core.end))
		return smoothstep(0.0, 1.85, distance)
	return 1.0


static func _meadow_sample(world: Plan, at: Vector2, masks: Array[Dictionary]) -> Color:
	var field := world.field
	if not Field.RECT.has_point(at):
		return Color(0, 0, 0, 0)
	var height := field.height(at)
	var above := height - field.water_level
	if above <= 0.26 or above >= 22.0:
		return Color(0, 0, 0, 0)
	var gradient := field.gradient(at)
	var woods := 0.0 if field.vegetation.is_empty() else field.vegetation[Field.nearest(at)]
	var growth := 1.0 - 0.30 * smoothstep(0.54, 0.90, woods)
	if world.mainland:
		var road := field.road_weight(at)
		if road >= 0.24:
			return Color(0, 0, 0, 0)
		var patch := world.meadow_patches.get_noise_2dv(at)
		growth = _growth(above, gradient.length(), woods, patch)
		growth *= (1.0 - smoothstep(0.0, 0.24, road)) * _yard_growth(world, at)
		if growth < 0.10:
			return Color(0, 0, 0, 0)
	elif above < 0.70 or above > 13.0 or gradient.length_squared() > 0.42 * 0.42 or forest_floor(world, at) \
			or field.track[Field.nearest(at)] > 0.01 or world.site_reserved(at):
		return Color(0, 0, 0, 0)
	if _excluded(at, "grass", masks):
		return Color(0, 0, 0, 0)
	# Zero means excluded. Positive samples encode growth inversely in [1, 2).
	return Color(height - 0.018, gradient.x, gradient.y, 2.0 - growth)


static func _meadow_tile(world: Plan, corner: Vector2, offset: Vector2, masks: Array[Dictionary]) -> Dictionary:
	var step := float(MEADOW_TILE) / MEADOW_STEPS
	var grid := Image.create_empty(MEADOW_STEPS, MEADOW_STEPS, false, Image.FORMAT_RGBAF)
	var low := INF
	var high := -INF
	for row in MEADOW_STEPS:
		for col in MEADOW_STEPS:
			var at := corner + offset + (Vector2(col, row) + Vector2.ONE * 0.5) * step
			var sample := _meadow_sample(world, at, masks)
			if sample.a == 0.0:
				continue
			var height := sample.r + 0.018
			grid.set_pixel(col, row, sample)
			low = minf(low, height)
			high = maxf(high, height)
	if low == INF:
		return {}
	var tile := Vector2i((corner + offset - Plan.BOUNDS.position) / MEADOW_TILE)
	var index := tile.y * (Plan.COUNT * Plan.CELL / MEADOW_TILE) + tile.x
	# The blade shader rejects zero-alpha cells before wind or bending.
	# Bound whole occupied cells on the CPU, keeping the original height
	# allowance and the separate wind margin for both colour and shadow.
	var cells := grid.get_used_rect()
	var bounds := AABB(Vector3(cells.position.x * step, low - 0.3, cells.position.y * step),
			Vector3(cells.size.x * step, high - low + 2.1, cells.size.y * step))
	return {"offset": offset, "grid": grid, "bounds": bounds, "index": index}


static func _thicket_layout(at: Vector2) -> int:
	# Preserve the flowering quarter. The next five bits select sockets.
	var key := hash(Vector2i((at * 10.0).round()))
	return (key >> 2) & 31 if key % 4 == 0 else -1


func _attach_mesh(host: Node3D, id: String, poses: Array[Transform3D], physics: bool,
		corner := Vector2.ZERO) -> void:
	var recipe: Dictionary = _recipes[id]
	var data := PackedColorArray()
	if recipe.grass:
		data.resize(poses.size())
		data.fill(Color(0, 0, 1, 0))
	if id == "thicket":
		# Negative custom.x hides just the flowers in the shared crown batch.
		for pose in poses:
			var at := corner + Vector2(pose.origin.x, pose.origin.z)
			data.append(Color(_thicket_layout(at), 0, 0, 0))
	var mesh := _instances_for(id, poses, data)
	var material := _grass if recipe.grass else _material
	if id == "thicket":
		material = _library.get_material("beach_frond")
	elif id == "hedge" and RenderingServer.get_rendering_device():
		# The shoreline pass only registers this variant on a rendering device.
		material = _library.get_material("valley_shrub")
	mesh.material_override = material
	mesh.name = id.capitalize()
	mesh.layers |= preload("res://scripts/environment/island_props.gd").SHORE_MASK
	mesh.extra_cull_margin = 0.25
	if recipe.grass and physics:
		mesh.visibility_range_end = 56.0 + mesh.multimesh.get_aabb().size.length() * 0.5
		mesh.visibility_range_end_margin = 5.0
	host.add_child(mesh)


func _instances_for(id: String, poses: Array[Transform3D], data: PackedColorArray) -> MultiMeshInstance3D:
	return Batch.build(_recipes[id].mesh, null, poses, PackedColorArray(), data)


static func _excluded(at: Vector2, species: String, masks: Array[Dictionary]) -> bool:
	var kind := "grove" if species in TREES else ("rocks" if species in Flora.STONES else "flowers")
	for mask in masks:
		if mask.has("plot"):
			if species == "grass":
				# Woodland fungi keep their single planted cell clear.
				var step := float(MEADOW_TILE) / MEADOW_STEPS
				if mask.get("fungi", false) and (at / step).floor() == (Vector2(mask.plot) / step).floor():
					return true
				continue
			var clearance := 0.8 if kind == "flowers" else 2.5
			if mask.get("fungi", false) and kind == "grove":
				clearance = 1.35
			if at.distance_squared_to(mask.plot) < clearance * clearance:
				return true
			continue
		if mask.has("lot"):
			if not mask.lot.has_point(at):
				continue
			if species != "grass" or not mask.has("meadow") or mask.meadow.has_point(at):
				return true
			if mask.has("deck"):
				var nearest := Geometry2D.get_closest_point_to_segment(at, mask.deck[0], mask.deck[1])
				if at.distance_to(nearest) <= mask.half_width:
					return true
			continue
		if mask.kind in ["all", kind] and ((at - mask.at) / mask.r).length_squared() <= 1:
			return true
	return false


static func _near_lane(field: Field, at: Vector2, radius: float) -> bool:
	for dir: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		if field.track[Field.nearest(at + dir * radius)] > 0.01:
			return true
	return false


## Search from the first accessible junction, then follow the survey lines.
## A separate stream leaves fruit, wildlife and road layouts unchanged.
func firewood(plan: RefCounted, cells: Dictionary) -> Array[Vector2]:
	var result: Array[Vector2] = []
	var world: Plan = plan.valley
	if not world.mainland:
		return result
	var fork: Vector2 = world.routes.access[world.mainland.cave.id]
	var rng := world.stream("fallen_branches")
	var offset := rng.randf() * TAU
	for ring in range(3, 11):
		for step in 32:
			var at := fork + Vector2.from_angle(offset + step * TAU / 32.0) * ring
			if _branch_clear(plan, cells, fork, at, result, 2.2):
				result.append(at)
				if result.size() == 3:
					break
		if result.size() == 3:
			break
	for line in world.routes.roads:
		for i in range(1, line.size() - 1, 4):
			var side: Vector2 = line[i - 1].direction_to(line[i + 1]).orthogonal()
			var at: Vector2 = line[i] + side * (2.7 if rng.randf() < 0.5 else -2.7)
			if at.distance_to(fork) < 12.0 or not Field.RECT.has_point(at) or not under_crown(cells, at):
				continue
			if _branch_clear(plan, cells, line[i], at, result, 15.0):
				result.append(at)
				if result.size() == 24:
					return result
	return result


func _branch_clear(plan: RefCounted, cells: Dictionary, road: Vector2, at: Vector2,
		placed: Array[Vector2], gap: float) -> bool:
	if not Field.RECT.has_point(at) or rock_at(at) or not _can_grow(plan, harvest, road, at, 1.65):
		return false
	for other in placed:
		if at.distance_squared_to(other) < gap * gap:
			return false
	var key := Plan.cell_at(at)
	for z in range(key.y - 1, key.y + 2):
		for x in range(key.x - 1, key.x + 2):
			var cell: Node3D = cells.get(Vector2i(x, z))
			if not cell or not cell.has_node("Cover"):
				continue
			for obstacle: Vector3 in cell.get_node("Cover").get_meta("wildlife_obstacles"):
				var point := Vector2(obstacle.x, obstacle.y)
				if point.distance_to(Geometry2D.get_closest_point_to_segment(point, road, at)) < obstacle.z + 0.45:
					return false
	return true


## Only accept dry, gentle verges with an unobstructed walk from the lane.
static func forage(plan: RefCounted) -> Dictionary:
	var world: Plan = plan.valley
	var rng := world.stream("forage")
	var plots := {}
	var start := world.routes.landing
	if world.mainland:
		start = world.routes.access[world.mainland.cave.id]
	if start.is_finite():
		for source in ["near", "chia"]:
			var found := false
			for ring in range(3, 11):
				var offset := rng.randf() * TAU
				for step in 24:
					var at := start + Vector2.from_angle(offset + TAU * step / 24) * ring
					if _can_grow(plan, plots, start, at, 3.0):
						plots[at] = source
						found = true
						break
				if found:
					break
	for line in world.routes.roads:
		var next := rng.randi_range(4, 12)
		while next < line.size() - 1:
			var road := line[next]
			var side := line[next - 1].direction_to(line[next + 1]).orthogonal()
			var at := road + side * rng.randf_range(2.45, 3.1) * (1 if rng.randf() < 0.5 else -1)
			next += 3
			var richness := world.richness(at)
			if not _can_grow(plan, plots, road, at, lerpf(18.0, 5.0, richness)):
				continue
			var habitat := world.field.habitat(at)
			var source := "near"
			# Consume the original woodland roll even when every suitable mainland
			# forest floor is a candidate. Later verge coordinates depend on it.
			if habitat == Field.Habitat.WOODS and (rng.randf() < 0.8 or world.mainland) and forest_floor(world, at):
				source = "fungi"
			elif habitat in [Field.Habitat.SHORE, Field.Habitat.REEDBED, Field.Habitat.MARSH]:
				source = "chia"
			if not plots.values().has("near"):
				plots[at] = "near"
			elif not plots.values().has("chia"):
				plots[at] = "chia"
			else:
				plots[at] = source
			next += roundi(lerpf(9.0, 0.0, richness))
	if world.mainland:
		Ecology.distribute(world.field, plots, start)
	return plots


static func _can_grow(plan: RefCounted, plots: Dictionary, road: Vector2, at: Vector2, spacing: float) -> bool:
	var field: Field = plan.valley.field
	if field.height(at) < field.water_level + 0.36 or field.grade(at) > 0.19 or plan.masked(at, "flowers"):
		return false
	for other: Vector2 in plots:
		if other.distance_squared_to(at) < spacing * spacing:
			return false
	for i in range(1, ceili(road.distance_to(at) / Field.PITCH)):
		var p := road.move_toward(at, i * Field.PITCH)
		if field.height(p) < field.water_level + 0.25 or field.grade(p) > 0.35 or plan.valley.routes.reserved(p):
			return false
	return true
