extends "res://tests/batch_case.gd"

const Stone := preload("res://scripts/render/lab_stone.gd")
var _ok := true


func _check(label: String, pass_check: bool) -> void:
	print("PASS_", label, "=", pass_check)
	_ok = _ok and pass_check


func _check_order(maps: Stone, label: String) -> void:
	_check(label, maps.stone.render_priority < 0
			and maps.stone.render_priority == maps.plaster.render_priority)


func _initialize() -> void:
	var maps := Stone.new()
	maps.prepare(Stone.FOLDER, true)
	maps.prepare("res://temp/absent_lab_maps")
	_check("missing_after_bake", not maps.minerals and not maps.response)
	maps.prepare(Stone.FOLDER, true)
	maps.prepare(Stone.FOLDER, false)
	_check("single_map", maps.minerals and not maps.response)
	maps.prepare(Stone.FOLDER, true)
	var host := Node3D.new()
	var axis := Vector2(8.3, 3.45)
	var frame := Transform3D.IDENTITY.translated(Vector3(2, -4, 7))
	maps.attach(host, axis, frame)
	_check_order(maps, "baked_order")
	_check("version", maps.mode == Stone.Mode.BAKED and maps.minerals and maps.response)
	if maps.minerals and maps.response:
		_check("one_pair", maps.stone.get_shader_parameter(&"minerals") == maps.minerals
				and maps.plaster.get_shader_parameter(&"stone_response") == maps.response)
		_check("hash_mismatch", Stone._read(Stone.FOLDER.path_join(Stone.RESPONSE),
				Stone.signature(Stone.FOLDER.path_join(Stone.MINERALS))) == null)
		maps.response.emit_changed()
		_check_order(maps, "mineral_order")
		_check("degraded", maps.mode == Stone.Mode.MINERALS_ONLY and maps.minerals and not maps.response
				and maps.stone.shader == Stone.BASE
				and maps.stone.get_shader_parameter(&"stone_response") == null)
		maps.minerals.emit_changed()
		_check_order(maps, "fallback_order")
		_check("lost_atlas", maps.mode == Stone.Mode.LIVE and not maps.minerals
				and maps.plaster.get_shader_parameter(&"minerals") == null)
		_check("mapping", maps.stone.get_shader_parameter(&"room_inverse") == frame
				and maps.plaster.get_shader_parameter(&"flight") == axis
				and maps.plaster.get_shader_parameter(&"lime_render")
				and not maps.stone.get_shader_parameter(&"lime_render")
				and maps.stone.get_shader_parameter(&"stone_detail") == Stone.GRAIN
				and maps.stone.shader == maps.plaster.shader and maps.stone.shader != Stone.BASE)
	maps = Stone.new()
	maps.prepare("res://temp/absent_lab_maps")
	maps.attach(host, axis, frame)
	_check_order(maps, "live_order")
	_check("absent", maps.mode == Stone.Mode.LIVE and maps.stone.shader != Stone.BASE)
	host.free()
	_check("lab_stone", _ok)
	_case_done(0 if _ok else 1)
