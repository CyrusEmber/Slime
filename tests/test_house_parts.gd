extends "res://tests/test_furniture.gd"

const Rules = preload("res://scripts/gen/poi_regions.gd")
const House = City.Surface.House
const Fixture := preload("res://tests/settlement_fixture.gd")
const Glazing := preload("res://tests/settlement_glazing.gd")
const Church := preload("res://scripts/pcg/ember/church.gd")
const ENTRIES := {"capital": 9, "mill": 5, "timber": 3, "pottery": 4, "mine": 1,
		"harbour": 3, "village": 8, "walled": 13, "chapel": 0, "cathedral": 0, "passage": 0}

var glazing: Glazing
var panes := 0
var far_triangles := 0
var used := {}
var styles := {}


func _run() -> void:
	glazing = Glazing.new(root.world_3d)
	var args := OS.get_cmdline_user_args()
	if "--seeds" in args:
		await _variations()
		print("PASS_SETTLEMENT_SEEDS=", not failed)
		quit(1 if failed else 0)
		return
	var rules := Rules.new()
	if not rules.read_file(Rules.WORLD):
		quit(1)
		return
	var capital: Dictionary = rules.regions.filter(func(r): return r.get("full_size", false))[0]
	var detail: int = rules._roll(capital).seed
	var generator := City.Commoners.new()
	var street := City.Surface.new()
	street.pool = generator.furniture_pool()
	var court := generator.generate(detail)
	if not street.pool or not court:
		quit(1)
		return
	street._lane_homes(detail)
	var glass := House.glazing()
	var host := City.new()
	root.add_child(host)
	host.add_child(host._ground)
	for site: City.Surface in [street, court]:
		var layer := Node3D.new()
		host.add_child(layer)
		if site == court:
			layer.position = City.Surface.COURT_CENTER
		for home: House in site.houses:
			home.attach(layer, site.pool.materials, glass)
		# Include adjacent structures such as the north arcade and its piers.
		host._build_solids(layer, site.solid_chunks())
		await physics_frame
		for home: House in site.houses:
			var mesh: ArrayMesh = layer.get_node("House_" + home.id).mesh
			_check(mesh.get_surface_count() == 3, home.id + " material groups")
			_audit_shell(home, mesh, home.id)
			styles[home.style] = true
			_check(home.windows.size() >= 3, home.id + " lights")
			_check_windows(home, layer.transform, home.id, true)
			var door := layer.transform * home.pose
			var front: float = site.plans[home.id].depth / 2
			for x in [-0.65, 0.0, 0.65]:
				var at := door * Vector3(x, 0.68, front)
				_check(glazing.cast(at - door.basis.z * 0.32, at + door.basis.z * 0.32).is_empty(), home.id + " doorway")
		layer.visible = false
		if args.size() == 2 and args[0] == "--grid":
			for home: House in site.houses:
				await _grid(layer.get_node("House_" + home.id).mesh, args[1] + "/" + home.id + ".png")
	host.free()
	await _surface("passage", court, generator.generate(detail), args)
	await _settlement_kits(args)
	_check(used.size() == House._parts.size(), "unused parts " + str(used.keys()))
	_check(street.houses.size() == 5 and court.houses.size() == 8, "13 homes")
	_check(far_triangles > 0 and far_triangles < triangles, "LOD reduction")
	print("HOUSE parts=", used.size(), " styles=", styles.keys(), " windows=", panes, " tris=", triangles,
			" far=", far_triangles, " max_error=", max_error)
	print("PASS_HOUSE_KIT=", not failed)
	quit(1 if failed else 0)


func _audit_shell(home: House, mesh: ArrayMesh, label: String) -> void:
	var before := triangles
	var far_before := far_triangles
	_check(mesh.get_surface_count() == home.groups.size(), label + " surface count")
	for family: String in home.groups:
		var batch: House.Batch = home.groups[family]
		_check(batch.far.size() % 3 == 0 and batch.far.size() <= batch.indices.size(), label + " LOD count")
		for index in batch.far:
			if index < 0 or index >= batch.vertices.size():
				_check(false, label + " LOD index")
				break
		if family == House.GLASS:
			_check(batch.indices == batch.far, label + " glass at both distances")
		# Godot draws the base surface if no reduced index buffer was supplied.
		far_triangles += (batch.indices.size() if batch.far.is_empty() else batch.far.size()) / 3
	var seen := {}
	for i in mesh.get_surface_count():
		_check(_audit(mesh, i, seen), "%s surface=%d topology, UV or tangent error=%s" % [label, i, max_error])
	used.merge(home.uses)
	print("HOUSE ", label, " ", home.style, " triangles=", triangles - before,
			" far=", far_triangles - far_before, " surfaces=", mesh.get_surface_count(),
			" panes=", home.windows.size())


func _check_windows(home: House, layer: Transform3D, label: String, occupied: bool) -> void:
	if occupied:
		_check(not glazing.outlooks(home, layer).is_empty(), label + " street sightline")
	for window in home.windows:
		_check(glazing.clear_pane(layer * home.pose * window), label + " blocked glass " + str(window.origin))
		panes += 1


# Keep terrain and access roads fixed while rerolling regional detail, as in F7.
func _variations() -> void:
	var generator := City.Commoners.new()
	var fixture := Fixture.new()
	var library := Pool.Library.new()
	if not fixture.load_world() or not library.load_config(Pool.Library.CONFIG_PATH,
			["outpost_masonry", "outpost_wood", "beach_bark", "beach_frond"]):
		_check(false, "variation fixture")
		return
	for detail in [76, 173, 2026, 2485]:
		var before := panes
		var city := City.Surface.new()
		city.courtyard_enabled = true
		city.pool = generator.furniture_pool()
		city.build(detail, true)
		var court := generator.generate(detail)
		if not court:
			_check(false, "courtyard seed %d %s" % [detail, generator.error])
			continue
		for kit: City.Surface in [city, court]:
			var host := City.new()
			root.add_child(host)
			host.add_child(host._ground)
			host._build_solids(host._ground, kit.solid_chunks())
			await physics_frame
			for home in kit.houses:
				_check_windows(home, Transform3D.IDENTITY, "%d/%s" % [detail, home.id], true)
			_variant_windows(kit.buildings, detail)
			host.free()
		fixture.detail = detail
		for walled in [false, true]:
			var post := Fixture.Post.new()
			root.add_child(post)
			var deck := fixture.deck(post, walled, true)
			await physics_frame
			_variant_windows(deck.buildings, detail)
			post.free()
		for base in fixture.plan.valley.sites:
			if base.kind == "ruins":
				continue
			var site: Dictionary = base.duplicate()
			site.seed = detail
			var host := Node3D.new()
			root.add_child(host)
			var kit := fixture.valley(site, true)
			if site.kind == "mill":
				_pantry_view(kit as Fixture.Village)
			kit.finish(host, library)
			await physics_frame
			_variant_windows(kit.buildings, detail)
			host.free()
		print("SEED ", detail, " windows=", panes - before)


func _variant_windows(kit: City.Surface.Buildings, detail: int) -> void:
	_check(not kit.models.is_empty(), "buildings seed " + str(detail))
	for home in kit.models:
		_check_windows(home, Transform3D.IDENTITY, "%d/%s" % [detail, home.id],
				home.room != null and home.door.x > 0)


func _settlement_kits(args: PackedStringArray) -> void:
	var fixture := Fixture.new()
	var materials := Pool.Library.new()
	if not fixture.load_world() or not materials.load_config(Pool.Library.CONFIG_PATH,
			["outpost_masonry", "outpost_wood", "beach_bark", "beach_frond"]):
		_check(false, "settlement fixture")
		return
	var capital := City.Surface.new()
	var draft := City.Surface.new()
	capital.build(fixture.detail, true)
	draft.build(fixture.detail, false)
	await _surface("capital", capital, draft, args)
	for kind in ["chapel", "cathedral"]:
		var site := {"kind": kind, "id": kind, "seed": fixture.detail, "frame": Transform3D.IDENTITY}
		var church := Church.new()
		var preview := Church.new()
		church.external(site)
		preview.external(site)
		await _surface(kind, church, preview, args)
	for site in fixture.plan.valley.sites:
		if site.kind == "ruins":
			continue
		var play := fixture.valley(site, true)
		var preview := fixture.valley(site, false)
		if site.kind == "mill":
			_pantry_view(play as Fixture.Village)
			_pantry_view(preview as Fixture.Village)
		var host := Node3D.new()
		root.add_child(host)
		play.finish(host, materials)
		await _inspect(host, site.kind, play.buildings, preview.buildings, args, play)
		host.free()
	for kind in ["village", "walled"]:
		var post := Fixture.Post.new()
		var other := Fixture.Post.new()
		root.add_child(post)
		root.add_child(other)
		var play := fixture.deck(post, kind == "walled", true)
		var preview := fixture.deck(other, kind == "walled", false)
		_check(other.find_children("*", "StaticBody3D", true, false).is_empty(), kind + " preview collision")
		_check(post.weather_cover == other.weather_cover, kind + " paired rain masks")
		other.free()
		await _inspect(post, kind, play.buildings, preview.buildings, args)
		if kind == "walled":
			_gate_windows(post, play.buildings)
		post.free()


## Blades in the garden have no physics body. Check every decorative instance
## against the low approach, using the same local frame as the side opening.
func _pantry_view(kit: Fixture.Village) -> void:
	var kitchens := 0
	for home in kit.buildings.models:
		if home.style != "kitchen":
			continue
		kitchens += 1
		var free := AABB(Vector3(home.room.width / 2 + 0.15, 0.04, -1.1), Vector3(2.0, 0.56, 2.2))
		var local := home.pose.affine_inverse()
		for key: String in kit._groups:
			var group: Dictionary = kit._groups[key]
			var bounds: AABB = group.mesh.get_aabb()
			for pose: Transform3D in group.poses:
				var rel := local * pose
				if free.intersects(rel * bounds):
					_check(false, "kitchen_approach_%s_%s" % [key, rel.origin])
					return
	_check(kitchens == 1, "kitchen_garden_clear")


## Probe all the way from outside the perimeter, beyond the usual 30 cm
## glass check. The dressed wall must stop the ray beside each reveal.
func _gate_windows(post: Fixture.Post, kit: City.Surface.Buildings) -> void:
	var count := 0
	for home in kit.models:
		if home.style != "deck" or home.pose.basis.z.z > -0.99:
			continue
		for window in home.windows:
			if window.basis.z.normalized().z > -0.99 or window.origin.y >= 2.28:
				continue
			var pose: Transform3D = post.global_transform * home.pose * window
			var point := pose * Vector3(0.079, -0.135, -0.11)
			var axis := pose.basis.z.normalized()
			var street := point + axis
			var glass := glazing.cast(street, point)
			_check(not glass.is_empty() and absf(street.distance_to(glass.position) - 0.994) < 0.002,
					home.id + " open gate window")
			var beside := pose.basis.x.normalized() * signf(home.pose.origin.x) * 0.61
			var wall := glazing.cast(street + beside, point + beside)
			_check(not wall.is_empty() and (street + beside).distance_to(wall.position) < 0.6,
					home.id + " solid gate pier")
			count += 1
	_check(count == 2, "both gate lights")


func _porch(post: Fixture.Post, home: City.Surface.Buildings.House, label: String) -> void:
	var pose := post.global_transform * home.pose
	var cover := pose * home.porch_cover
	var lip := pose * Vector3(0, 0.5, home.entry + 0.565)
	var rail := glazing.cast(lip, lip + Vector3.UP * 1.85)
	_check(not rail.is_empty() and is_equal_approx(rail.position.y, cover.position.y), label + " drip rail")
	_check(post.weather_cover.has(cover) and cover.position.y > home.door.y, label + " porch cover")
	# Same two offsets as the original first-door rain boundary, in every lot's frame.
	for offset in [0.53, 0.82]:
		var point := pose * Vector3(0, 0.5, home.entry + offset)
		var hit := glazing.cast(point, point + Vector3.UP * 1.85)
		if offset < 0.6:
			_check(not hit.is_empty() and hit.position.y >= cover.position.y
					and hit.position.y < cover.position.y + 0.1, label + " hood height")
		else:
			_check(hit.is_empty(), label + " beyond hood")


func _surface(label: String, play: City.Surface, preview: City.Surface, args: PackedStringArray) -> void:
	var city := City.new()
	root.add_child(city)
	city.add_child(city._ground)
	play.buildings.attach(city._ground)
	city._build_solids(city._ground, play.solid_chunks())
	await _inspect(city._ground, label, play.buildings, preview.buildings, args, play)
	city.free()


func _inspect(host: Node3D, label: String, kit: City.Surface.Buildings, preview: City.Surface.Buildings,
		args: PackedStringArray, surface: City.Surface = null) -> void:
	var layer := host.get_node("Buildings") as Node3D
	_check(kit.samples == preview.samples and kit.models.size() == preview.models.size(), label + " paired placements")
	var chunks := kit.solid_chunks()
	var inventory := 0
	var doors := 0
	await physics_frame
	for i in kit.models.size():
		var home := kit.models[i]
		var twin := preview.models[i]
		var name := label + "_" + home.id
		if home.style == "deck":
			_porch(host, home, name)
		var mesh: ArrayMesh = layer.get_node("House_" + home.id).mesh
		_check(home.pose == twin.pose and home.contacts == twin.contacts and home.uses == twin.uses,
				name + " repeatability")
		_check(chunks[i] == home.pose * home.contacts, name + " collision pose")
		for family: String in home.groups:
			var batch: House.Batch = home.groups[family]
			var other: House.Batch = twin.groups[family]
			_check(batch.colors == other.colors and batch.vertices == other.vertices and batch.charts == other.charts,
					name + " seeded " + family)
		_audit_shell(home, mesh, name)
		_check_windows(home, Transform3D.IDENTITY, name, home.room != null and home.door.x > 0)
		if home.room:
			_check(not home.room.furniture.is_empty(), name + " furnished")
			if home.style not in ["saw_hall", "drying_house", "forge", "sail_loft"]:
				_check(not home.windows.is_empty(), name + " glazed")
			if home.door.x > 0:
				for x in [-0.65, 0.0, 0.65]:
					var point := home.pose * Vector3(x, 0.68, home.entry)
					var normal := home.pose.basis.z * 0.32
					_check(glazing.cast(point - normal, point + normal).is_empty(), name + " clear portal")
				doors += 1
			elif home.style in ["smithy", "saw_hall", "forge", "sail_loft", "drying_house"]:
				for fraction: float in [-0.25, 0.0, 0.25]:
					var point := home.pose * Vector3(home.room.width * fraction, 1.5, home.entry)
					var normal := home.pose.basis.z * 0.68
					var hit := glazing.cast(point + normal, point - normal)
					if home.style == "smithy" and fraction > 0:
						# The working furnace occupies the right bay. Its face
						# sits 40 mm forward of the backplate centre.
						_check(not hit.is_empty() and absf((home.pose.affine_inverse() * hit.position).z
								- 1.037) < 0.002, name + " furnace contact")
					else:
						_check(hit.is_empty(), name + " open work bay " + str(fraction))
			for prop in home.room.furniture:
				for volume in home.room.reserved:
					_check(not prop.box.intersects(volume), name + " " + prop.asset + " blocks access")
				inventory += 1
		if args.size() == 2 and args[0] == "--grid":
			host.visible = false
			if not styles.has(home.style):
				await _grid(mesh, args[1] + "/" + name + ".png")
			if home.style == "deck" and home.pose.basis.z.z < -0.99:
				await _grid(mesh, args[1] + "/" + name + "_reveal.png", Vector3(0.45, 0.18, -1))
		styles[home.style] = true
	_check(doors == ENTRIES[label], label + " entrances " + str(doors))
	# Housing adds bunks after furnishing. Each registered berth in this kit
	# must account for exactly one additional bed, separate from courtyard lots.
	if surface:
		var remaining := surface.indoor_bunks.duplicate()
		for item in surface.samples:
			if item.asset == "bed":
				remaining.erase(Transform3D(item.transform.basis, item.box.get_center()))
		inventory += remaining.size()
		for item in kit.samples:
			if item.asset == "bed":
				remaining.erase(Transform3D(item.transform.basis, item.box.get_center()))
		_check(remaining.is_empty(), label + " missing indoor bunk")
	_check(inventory == kit.samples.size() and chunks.size() == kit.models.size() + inventory, label + " inventory")
	for i in kit.samples.size():
		var item := kit.samples[i]
		var faces := kit.pool.mesh(item.asset, item.seed).get_faces()
		_check(chunks[kit.models.size() + i] == item.transform * faces, label + " furniture faces")
	print("DISTRICT ", label, " shells=", kit.models.size(), " entries=", doors, " furniture=", inventory)
