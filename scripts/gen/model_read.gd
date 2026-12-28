extends RefCounted
## One reusable reader per anchor. Override decode and build for fitted NPCs.
var path: String
# Staging allowance until the main thread can account for the mounted meshes.
var staging_bytes := Vector2i(1048576, 1048576)
var elapsed_ms := 0
var _worker := Thread.new()
var _fallback := {}


func begin() -> void:
	if _worker.start(_read) != OK:
		push_warning("Model worker unavailable, reading synchronously")
		_fallback = _read()


func _read() -> Dictionary:
	var start := Time.get_ticks_msec()
	var result := decode()
	elapsed_ms = Time.get_ticks_msec() - start
	return result


func decode() -> Dictionary:
	return {"resource": ResourceLoader.load(path)}


func busy() -> bool:
	return _worker.is_alive()


func take() -> Dictionary:
	if _worker.is_started():
		return _worker.wait_to_finish()
	var result := _fallback
	_fallback = {}
	return result


## Called only on the gameplay thread. Return an unparented visual.
func build(data: Dictionary) -> Node3D:
	var asset: Resource = data.resource
	if asset is Mesh:
		var instance := MeshInstance3D.new()
		instance.mesh = asset
		return instance
	if asset is PackedScene:
		var model: Node = asset.instantiate()
		if model is Node3D:
			return model
		if model:
			model.free()
	push_error("Expected a 3D model at " + path)
	return null
