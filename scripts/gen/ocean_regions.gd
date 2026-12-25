extends Node3D
## The island, river and translated Crest geometry share a single sea and player.
const Data := preload("res://scripts/environment/crest_data.gd")
const District := preload("res://scripts/gen/crest_scene.gd")
# Keep the entire test fleet, example grid and split reach together beyond
# the northern sea. Legacy layouts retain the original locations.
# Leave 120 m beyond the furthest centre before the 1024 m respawn boundary.
const OFFSHORE := Vector2(0, -544)
const CENTERS := {
	"Boat": Vector2(-220, 0), "Boats": Vector2(0, 200),
	"Main": Vector2(490, -360), "Stylized": Vector2(0, -125),
	"Waterfall": Vector2(120, 0), "Ripples": Vector2(0, 100),
	"Wakes": Vector2(-180, -200), "Storm": Vector2(0, -260),
}
var river := preload("res://scripts/gen/river_reach.gd").new()
var source: Dictionary
var districts := {}
var beds: Array[Dictionary] = []
var presets := {"Island": ""}
var destinations := ["Home", "Beach", "Lake", "River"]
var sea: Node
var helm: RigidBody3D
var driving := false
var _offset := Vector2.ZERO
var _kingdom := Rect2()
var _pending := {}
var reserved_pixels := 0
const APPROACH := 144.0


func build_river(level: float) -> void:
	var island := get_parent()
	if "pcg_plan" in island and island.pcg_plan and island.pcg_plan.valley:
		_offset = OFFSHORE
		_kingdom = island.pcg_plan.valley.BOUNDS
		visible = false
	river.name = "River"
	add_child(river)
	river.build(level)
	river.position += Vector3(_offset.x, 0, _offset.y)


func populate(host: Node, scheduler: Node = null) -> void:
	sea = host
	if not FileAccess.file_exists(Data.DEFAULT_PATH):
		return
	source = JSON.parse_string(FileAccess.get_file_as_string(Data.DEFAULT_PATH))
	for id in CENTERS:
		for guid in source.objects:
			if source.paths[guid].ends_with("/" + id + ".unity"):
				_register(guid, CENTERS[id], false)
				break
	for i in source.examples.size():
		var center := Vector2(-360 - (i % 5) * 110, -220 + (i / 5) * 110)
		_register(source.examples[i], center, true)
	if scheduler:
		ensure_near(scheduler.landing)
	else:
		for id: String in _pending.keys():
			ensure_region(id)


func _register(guid: String, center: Vector2, example: bool) -> void:
	var id: String = source.paths[guid].get_file().get_basename()
	var side := 0
	for row in source.objects[guid] + source.scenes[guid]:
		if row["class"] == "DepthProbe" and row.enabled and row.get("active", true):
			side = int(row.settings._Resolution)
	reserved_pixels += side * side
	_pending[id] = {"guid": guid, "center": center + _offset, "pixels": side * side}
	presets[id] = guid if example else ""
	destinations.append(id)


func _near(id: String, at: Vector3) -> bool:
	return Vector2(at.x, at.z).distance_squared_to(_pending[id].center) <= APPROACH * APPROACH


func ensure_near(at: Vector3) -> void:
	if at.is_finite():
		for id: String in _pending.keys():
			if _near(id, at):
				ensure_region(id)


func ensure_region(id: String) -> void:
	if not _pending.has(id):
		return
	var item: Dictionary = _pending[id]
	_pending.erase(id)
	reserved_pixels -= item.pixels
	var district := District.new()
	add_child(district)
	district.build(source, item.guid, sea, item.center)
	districts[district.sample] = district
	if id == "Boat":
		helm = district.helm
	if not district.bed.is_empty():
		beds.append(district.bed)
		if sea.is_inside_tree():
			sea.append_district_bed(district.bed)


func select_water(id: String) -> bool:
	if not presets.has(id):
		return false
	ensure_region(id)
	return await sea.switch_water(id, districts.get(id), presets[id])


func travel(id: String) -> void:
	if id not in destinations:
		return
	ensure_region(id)
	drive(false)
	var island := get_parent()
	var player: Node3D = island.course.player_state
	var beach: Vector2 = island.scale_point(Vector2(4, -7))
	var point := Vector3(beach.x, sea.contacts.level + 0.6, beach.y)
	var focus := Vector3.ZERO
	if id == "Home":
		point = player.checkpoint + Vector3.UP * 0.65
	elif id == "Lake":
		focus = Vector3(island.ORIGIN.x, sea.contacts.level, island.ORIGIN.y)
		point = focus + Vector3(2.0, 0.7, island.LAKE_RADII.y * 1.35)
	elif id == "River":
		point = river.global_position + Vector3(-4, 2.3, 2.7)
		focus = river.global_position
	elif districts.has(id):
		var district: Node3D = districts[id]
		point = district.global_position + Vector3(0, district.level + 0.7, 7)
		focus = district.global_position
		if id in ["Boat", "Boats"]:
			var vessel: RigidBody3D = helm if id == "Boat" else district.actors[0]
			focus = vessel.global_position
			point = focus + Vector3(7, 0, 5)
			point.y = sea.contacts.level + 0.7
		elif id == "Wakes":
			focus = district.sockets[0].global_position
			point = focus + Vector3(8, 0.7, 8)
		elif id == "Main":
			point = district.global_transform * district.viewpoint.origin
			point.y = sea.contacts.level + 0.8
		elif id == "Waterfall":
			point = focus + Vector3(12.0, 0.7, 0.0)
		elif id == "Stylized":
			point.z += 10
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			point + Vector3.UP * 80, point - Vector3.UP * 2))
	if not hit.is_empty():
		point.y = maxf(point.y, hit.position.y + 0.7)
	player.pending_form = ""
	player.spawn(player.form_id, point)
	island.camera.arrive(point, focus)


func drive(enabled: bool) -> void:
	if enabled:
		ensure_region("Boat")
	if not helm or driving == enabled:
		return
	driving = enabled
	helm.player = enabled
	var camera: Camera3D = get_parent().camera
	camera.set_physics_process(not enabled)
	if enabled:
		helm.add_to_group("crest_helm")
	else:
		helm.remove_from_group("crest_helm")
		camera.reset_orbit()


func _process(_delta: float) -> void:
	if not sea or not sea.crest_preview.ready:
		return
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	for id: String in _pending.keys():
		if _near(id, camera.global_position):
			ensure_region(id)
			break
	if driving:
		var back := helm.global_basis.z.slide(Vector3.UP).normalized()
		camera.look_at_from_position(helm.global_position + back * 18 + Vector3.UP * 8, helm.global_position)
	# Only the F3 sample fixtures belong to this node. Keep their test
	# geometry out of the kingdom skyline. The shared sea stays live.
	if _kingdom.has_area():
		var eye := camera.global_position
		visible = driving or not _kingdom.has_point(Vector2(eye.x, eye.z))
	for district in districts.values():
		var nearby: bool = camera.global_position.distance_to(district.global_position) < 76
		for socket in district.sockets:
			if socket.global_position.distance_to(camera.global_position) < 76:
				nearby = true
				break
		for actor in district.actors:
			if actor.global_position.distance_to(camera.global_position) < 76:
				nearby = true
				break
		if district.active != nearby:
			district.set_near(nearby)
		var audible: bool = nearby and sea.crest_preview.sample_name == district.sample
		if district.events.silent == audible:
			district.listen(audible)
