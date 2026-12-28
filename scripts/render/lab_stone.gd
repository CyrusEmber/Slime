extends RefCounted

## Own both room finishes. Each is also used by the original geometry on
## fallback. Only the amount of precomputed input changes.
const SOURCE := "res://assets/textures/chapel_stone.res"
const FOLDER := "res://assets/textures"
const INDEX := "lab_stone_bake.tres"
const MINERALS := "lab_minerals.res"
const RESPONSE := "lab_stone_response.res"
const BASE := preload("res://assets/shaders/environment/ember_lab.gdshader")
const GRAIN := preload("res://assets/textures/chapel_stone.res")
const VERSION := 1
const KEY := &"lab_stone"
# Forward+ sorts opaque batches by priority before shader. Let the lab
# occlude the valley before its expensive normal/roughness prepass runs.
const OCCLUDER_PRIORITY := -8
const MAP_BYTES := 5592404  # RGBA8, 1024 through 1 with all mip levels.
enum Mode { BAKED, MINERALS_ONLY, LIVE }

var minerals: Texture2D
var response: Texture2D
var stone := ShaderMaterial.new()
var plaster := ShaderMaterial.new()
var mode: int = Mode.LIVE
var _variants := {Mode.MINERALS_ONLY: BASE}
var _flight: Vector2
var _room: Transform3D


static func signature(path: String) -> String:
	return FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""


static func _read(path: String, expected: String) -> Texture2D:
	if expected.is_empty() or signature(path) != expected or not ResourceLoader.exists(path):
		return null
	var texture := ResourceLoader.load(path, "Texture2D", ResourceLoader.CACHE_MODE_IGNORE) as Texture2D
	if not texture or texture.get_size() != Vector2(1024, 1024):
		return null
	return texture


## Detached valley worker during menu entry. A direct scene loads once on
## creation. No hashes, file IO or texture readbacks in frame callbacks.
func prepare(folder := FOLDER, full := OS.get_environment("SLIME_STONE_RESPONSE") == "1") -> void:
	# A second preparation can target a changed or missing recipe.
	minerals = null
	response = null
	var path := folder.path_join(INDEX)
	if not ResourceLoader.exists(path):
		return
	var index := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if not index or index.get_meta(&"recipe", 0) != VERSION:
		return
	var expected: String = index.get_meta(&"source", "")
	if expected.is_empty() or signature(SOURCE) != expected:
		return
	minerals = _read(folder.path_join(MINERALS), index.get_meta(&"minerals", ""))
	if minerals and full:
		response = _read(folder.path_join(RESPONSE), index.get_meta(&"response", ""))


func attach(host: Node3D, flight: Vector2, room: Transform3D) -> void:
	host.set_meta(KEY, self)
	_flight = flight
	_room = room
	var activity := preload("res://scripts/activity/runtime.gd").find(host)
	for map: Texture2D in [minerals, response]:
		if not map:
			continue
		if activity:
			activity.residency.track(map, Vector2i(0, MAP_BYTES))
		map.changed.connect(_changed.bind(map == minerals), CONNECT_ONE_SHOT)
	select(Mode.BAKED)


func _changed(main: bool) -> void:
	if main:
		minerals = null
	response = null
	select(Mode.BAKED)


func select(request: int) -> void:
	mode = request
	if not minerals:
		mode = Mode.LIVE
	elif not response and request == Mode.BAKED:
		mode = Mode.MINERALS_ONLY
	if not _variants.has(mode):
		var variant := Shader.new()
		var label := "LIVE_MINERALS" if mode == Mode.LIVE else "BAKED_RESPONSE"
		variant.code = "#define %s\n" % label + BASE.code
		_variants[mode] = variant
	for material: ShaderMaterial in [stone, plaster]:
		material.render_priority = OCCLUDER_PRIORITY
		material.shader = _variants[mode]
		material.set_shader_parameter(&"limestone", GRAIN)
		material.set_shader_parameter(&"stone_detail", GRAIN)
		material.set_shader_parameter(&"minerals", minerals if mode != Mode.LIVE else null)
		material.set_shader_parameter(&"stone_response", response if mode == Mode.BAKED else null)
		material.set_shader_parameter(&"flight", _flight)
		material.set_shader_parameter(&"room_inverse", _room)
		material.set_shader_parameter(&"lime_render", material == plaster)
