extends SceneTree

const Layer = preload("res://scripts/pcg/ember/ember_landmarks.gd")
const Church = Layer.Church
const Library = preload("res://scripts/materials/material_library.gd")
const Weather = preload("res://scripts/environment/weather_state.gd")

var passed := true


class CoreBody extends Node3D:
	var surface := ShaderMaterial.new()

	func body_surface_material() -> ShaderMaterial:
		return surface


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		passed = false
		push_error(label)


func _run() -> void:
	var raw := Vector3(-48, 1.35, -25)
	var capital := {"center": raw, "seed": 173, "region_id": 4,
			"bounds": Rect2(-74, -47, 52, 58), "gate": raw + Vector3.BACK * 34.5}
	var profile := Layer.describe(capital)
	var origin := raw + Vector3.UP * Church.LIFT
	_check(profile == Layer.describe(capital) and profile.corona_center.is_equal_approx(origin + Layer.OFFSET),
			"pure raw center plus one lift")
	var city := Church.new()
	city.build(173)
	var abbey := Church.new()
	var source := abbey.capital(origin, 173)
	_check(source.point.is_equal_approx(profile.skyline[1]), "capital roof source")
	var inside := true
	for group: Dictionary in abbey._groups.values():
		var vertices: PackedVector3Array = group.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for pose: Transform3D in group.poses:
			for vertex in vertices:
				var point := pose * vertex
				inside = inside and capital.bounds.has_point(Vector2(point.x, point.z)) \
						and point.y < profile.corona_center.y - profile.corona_radius
	_check(inside, "capital crown below corona and inside reserved ground")
	for i in profile.skyline.size():
		var target: Vector3 = profile.skyline[i]
		var kit := abbey if i == 1 else city
		var match_tip := false
		for pose: Transform3D in kit._groups.outpost_masonry_cap.poses:
			var tip := pose * (Vector3.UP * 0.5)
			if i != 1:
				tip += origin
			match_tip = match_tip or tip.distance_to(target) < 0.2
		_check(match_tip, "built skyline tip %d" % i)
	var sites: Array[Dictionary] = []
	for i in 2:
		var kind: String = ["chapel", "cathedral"][i]
		var site := {"kind": kind, "id": i, "seed": 72 + i,
				"frame": Transform3D(Basis(Vector3.UP, 0.6 + i), Vector3(40 * i, 0, 52))}
		sites.append(site)
		var pitches: Array[float] = []
		for detail in [site.seed, 76, 2485, 2026]:
			var variant := site.duplicate()
			variant.seed = detail
			pitches.append(_envelope(variant, profile.lots[kind]))
		if kind == "chapel":
			_check(pitches.min() != pitches.max(), "lot seed varies chapel roof rise")
	var layer := Layer.new()
	root.add_child(layer)
	var library := Library.new()
	_check(library.load_config(Library.CONFIG_PATH, ["outpost_masonry", "outpost_wood",
			"beach_bark", "beach_frond"]), "materials")
	var weather := Weather.new()
	_check(layer.rebuild(profile, sites, library, weather, false), "preview")
	_check(layer.find_children("*", "StaticBody3D", true, false).is_empty(), "no preview collision")
	var before := layer.sources.duplicate(true)
	var cover := layer.weather_cover.size()
	sites.reverse()
	_check(layer.rebuild(profile, sites, library, weather, true), "play")
	_check(layer.offerings.size() == 1 and layer.offerings[0].is_equal_approx(
			sites[1].frame * Church.OFFERING), "one offering follows rotated altar")
	var walls := layer.get_child(0).get_node("outpost_masonry_chapel_block") as MultiMeshInstance3D
	var stone := walls.material_override as ShaderMaterial
	_check(stone != library.get_material("outpost_masonry") and stone.get_shader_parameter("limestone")
			== preload("res://assets/textures/chapel_stone.res"), "isolated baked chapel stone")
	_check(before[1] == layer.sources[2] and before[2] == layer.sources[1], "stable shuffled roof sources")
	var batch := layer.get_child(0)
	var invalid := profile.duplicate(true)
	invalid.version = 2
	_check(not layer.rebuild(invalid, sites, library, weather, true), "reject v2")
	for field in ["id", "kind", "frame", "seed"]:
		var broken := sites.duplicate(true)
		broken[0][field] = {"id": sites[1].id, "kind": "mill", "frame": Transform3D.FLIP_X, "seed": null}[field]
		_check(not layer.rebuild(profile, broken, library, weather, true) and not layer.diagnostic.is_empty(),
				"reject " + field)
	_check(batch == layer.get_child(0) and layer.sources.size() == 3, "atomic failure")
	await physics_frame
	await physics_frame
	for site in sites:
		_approach(site, profile.lots[site.kind])
	var fx := layer._effects
	var counts := PackedInt32Array([0, 0, 0])
	for tick in 720:
		for i in fx.streams.size():
			var stream: Dictionary = fx.streams[i]
			for j in stream.count:
				var phase: float = stream.phase + float(j) / stream.count
				if floori(phase + (tick + 1) / (60 * fx.FLIGHT)) > floori(phase + tick / (60 * fx.FLIGHT)):
					counts[i] += 1
	print("12s abbey/cathedral/chapel ", counts)
	_check(counts[1] > counts[2] and counts[2] > 0, "cathedral cadence")
	_response(layer)
	var removed: Dictionary = sites.pop_back()
	_check(layer.rebuild(profile, sites, library, weather, true), "remove chapel")
	_check(layer.offerings.is_empty(), "removed chapel has no offering")
	_check(not is_instance_valid(batch) and layer.get_child_count() == 1 and layer.sources.size() == 2
			and layer.weather_cover.size() < cover and layer._effects.streams.size() == 2, "replace all")
	await physics_frame
	_check(_ray(removed.frame, Vector3.UP * 2, Vector3.DOWN).is_empty(), "removed collision")
	layer.free()
	print("PASS_KINGDOM_EMBER=", passed)
	quit(0 if passed else 1)


func _envelope(site: Dictionary, lot: Dictionary) -> float:
	var kit := Church.new()
	var roof := kit.external(site)
	var replay := Church.new()
	_check(replay.external(site) == roof, "repeatable emitter")
	var half: Vector2 = lot.half_xz
	var inverse: Transform3D = site.frame.inverse()
	var gold: Dictionary = kit._groups.get("outpost_masonry_standard_crest", {})
	_check(gold.get("mesh") == preload("res://data/ember/standard_crest.tres"), "use standard A")
	var marks: Array = gold.get("poses", [])
	_check(marks.size() == (3 if site.kind == "cathedral" else 1), "gable and both banners")
	for mark: Transform3D in marks:
		var facing := inverse * mark
		_check(facing.basis.orthonormalized().is_equal_approx(Basis.IDENTITY), "upright, unmirrored crest")
	var high := 0.0
	var fits := true
	for key in kit._groups:
		var group: Dictionary = kit._groups[key]
		_check(group.poses == replay._groups[key].poses and group.tints == replay._groups[key].tints, key)
		var vertices: PackedVector3Array = group.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for pose: Transform3D in group.poses:
			for vertex in vertices:
				var v: Vector3 = inverse * (pose * vertex)
				high = maxf(high, v.y)
				fits = fits and absf(v.x) <= half.x + 0.001 and absf(v.z) <= half.y + 0.001
	_check(fits and high <= lot.height and absf(high - roof.point.y) < 0.01, site.kind + " envelope and roof")
	_check(lot.door == Vector3.BACK * half.y and not kit.weather_cover.is_empty(), "door and cover")
	return kit._groups.outpost_masonry_gable.poses[0].basis.y.length() if site.kind == "chapel" else 0.0


func _ray(frame: Transform3D, a: Vector3, b: Vector3) -> Dictionary:
	return root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(frame * a, frame * b))


func _approach(site: Dictionary, lot: Dictionary) -> void:
	if site.kind == "cathedral":
		# Check the full aisle up to the inner face of the rear rose.
		var start := Vector3(0, 2.9, 3.2) * 1.22
		var end := Vector3(0, 3.64, -3.31) * 1.22
		_check(_ray(site.frame, start, end).is_empty(), "apse clear of nave")
	for x in [-0.42, 0.0, 0.42]:
		var start: Vector3 = lot.door + Vector3(x, 0.35, -0.02)
		_check(_ray(site.frame, start, Vector3(x, 0.35, 1)).is_empty(), "open door")
		for i in 12:
			var p := start.lerp(Vector3(x, 0.35, 1), i / 11.0)
			_check(not _ray(site.frame, p, p - Vector3.UP).is_empty(), "supported approach")


func _response(layer: Layer) -> void:
	var body := CoreBody.new()
	root.add_child(body)
	var shader := Shader.new()
	shader.code = "shader_type spatial; uniform vec4 cargo_color : source_color;"
	body.surface.shader = shader
	var base := Color("ffb36a")
	body.surface.set_shader_parameter("cargo_color", base)
	var fx := layer._effects
	var orb := fx.get_child(0) as MeshInstance3D
	_check(fx.halo.position == orb.position and fx.shell.get_shader_parameter("crust") is Texture2D,
			"halo centered on textured shell")
	var sphere := orb.mesh as SphereMesh
	var shell_faces := sphere.get_faces().size() / 3
	_check(shell_faces > 0 and shell_faces <= 2400, "reduced shell triangle budget")
	_check(288.0 * (1.0 - cos(PI / sphere.radial_segments)) < 0.7, "close shell silhouette")
	print("Ember shell triangles ", shell_faces)
	var points: PackedVector3Array = fx.halo.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var detached := true
	var gap := true
	for point in points:
		var radius := Vector2(point.x, point.y).length()
		detached = detached and radius > 1.1 and radius < 1.32
		gap = gap and not (point.x < -0.3 and point.y < -0.3)
	_check(not points.is_empty() and detached and gap, "only broken ring with open southwest quarter")
	var normals: PackedVector3Array = fx.halo.mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = fx.halo.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	var triangles := (points.size() if indices.is_empty() else indices.size()) / 3
	_check(triangles > 0 and triangles <= 3646, "reduced ring triangle budget")
	_check(fx.haze.get_shader_parameter("plasma_map") is Texture2D, "plasma emission map")
	var strands := fx.halo.find_children("*", "MultiMeshInstance3D", true, false)
	_check(strands.size() == 1 and strands[0].multimesh.instance_count == fx.FILAMENT_PAIRS * 2
			and strands[0].multimesh.mesh.material == fx.filaments, "paired solar filaments")
	_check(normals.size() == points.size(), "lit ring normals")
	var occupied := {}
	# Reduced triangles can span several degrees. Count their full angular
	# coverage, including triangles crossing the -180/180 seam.
	for face in triangles:
		var start := 0.0
		var low := INF
		var high := -INF
		for corner in 3:
			var at := face * 3 + corner
			var p := points[at if indices.is_empty() else indices[at]]
			var angle := rad_to_deg(atan2(p.y, p.x))
			if corner == 0:
				start = angle
			angle = start + wrapf(angle - start, -180, 180)
			low = minf(low, angle)
			high = maxf(high, angle)
		for degree in range(floori(low), floori(high) + 1):
			occupied[posmod(degree, 360)] = true
	var arcs := 0
	for degree in 360:
		if occupied.has(degree) and not occupied.has(posmod(degree - 1, 360)):
			arcs += 1
	_check(arcs == 2 and not occupied.has(30) and occupied.has(90), "two long torn arcs")
	layer.play_resonance(body)
	_check(fx.bronze.get_shader_parameter("pulse") == fx.shell.get_shader_parameter("pulse"), "halo response")
	_check(fx.filaments.get_shader_parameter("pulse") == fx.shell.get_shader_parameter("pulse"),
			"filaments respond to resonance")
	var filament_time: float = fx.filaments.get_shader_parameter("elapsed")
	_check(fx.shell.get_shader_parameter("pulse") > 0 and body.surface.get_shader_parameter("cargo_color") != base,
			"same frame")
	fx._process(1.3)
	fx._process(2)
	_check(fx.bronze.get_shader_parameter("pulse") == 0, "halo restored")
	_check(fx.filaments.get_shader_parameter("pulse") == 0
			and is_equal_approx(fx.filaments.get_shader_parameter("elapsed"), filament_time + 3.3),
			"filament growth continues across resonance")
	_check(fx.shell.get_shader_parameter("pulse") == 0 and body.surface.get_shader_parameter("cargo_color") == base,
			"ambient restored")
	layer.play_resonance(body)
	var surface := body.surface
	body.free()
	_check(surface.get_shader_parameter("cargo_color") == base and fx._body == null, "body exit")
