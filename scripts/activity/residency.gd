extends RefCounted
## Per-world payload estimates, not driver or process totals. X is CPU, Y is GPU.
## Only weak references to live resources. Assets queued for deletion stay charged
## until their last reader actually releases them.
const MIB := 1024 * 1024
const HIGH := Vector2i(192, 256) * MIB
const LOW := Vector2i(144, 192) * MIB

var high := HIGH
var low := LOW
var resident := Vector2i.ZERO
var in_flight := Vector2i.ZERO
var peak := Vector2i.ZERO
var pressure := false
var pauses := 0
var reclaimed := Vector2i.ZERO
var _live := {}
var _next_scan := 0


func _watermarks() -> void:
	var used := resident + in_flight
	peak = peak.max(used)
	if pressure:
		pressure = used.x > low.x or used.y > low.y
	elif used.x >= high.x or used.y >= high.y:
		pressure = true
		pauses += 1


func can_prefetch(bytes: Vector2i) -> bool:
	var used := resident + in_flight + bytes
	return not pressure and used.x < high.x and used.y < high.y


func reserve(bytes: Vector2i) -> void:
	in_flight += bytes
	_watermarks()


func finish(bytes: Vector2i) -> void:
	in_flight -= bytes
	assert(in_flight.x >= 0 and in_flight.y >= 0)
	_watermarks()


func track(resource: Resource, bytes: Vector2i) -> void:
	if not resource or bytes == Vector2i.ZERO:
		return
	var id := resource.get_instance_id()
	if _live.has(id):
		return
	_live[id] = [weakref(resource), bytes]
	resident += bytes
	_watermarks()


## Never pull mesh or texture data back from the GPU for accounting.
func geometry(mesh: Mesh) -> void:
	if not mesh or _live.has(mesh.get_instance_id()):
		return
	var bytes := 0
	if mesh is ArrayMesh:
		for surface in mesh.get_surface_count():
			bytes += mesh.surface_get_array_len(surface) * 32 + maxi(0, mesh.surface_get_array_index_len(surface)) * 4
	elif mesh is PrimitiveMesh:
		# Generated primitives do not expose their size without a readback.
		bytes = 4096
	if bytes:
		track(mesh, Vector2i(bytes, bytes))


func batch(instances: MultiMesh) -> void:
	if not instances or _live.has(instances.get_instance_id()):
		return
	geometry(instances.mesh)
	var stride := 48 + 16 * int(instances.use_colors) + 16 * int(instances.use_custom_data)
	var bytes := instances.instance_count * stride
	track(instances, Vector2i(bytes, bytes))


func texture(asset: Texture2D) -> void:
	if not asset or _live.has(asset.get_instance_id()):
		return
	var size := asset.get_size()
	var bytes := int(size.x * size.y * 4)
	track(asset, Vector2i(0, bytes))


func visual(root: Node3D) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		geometry(node.mesh)
		if node.material_override is BaseMaterial3D:
			texture(node.material_override.albedo_texture)
	if root is MeshInstance3D:
		geometry(root.mesh)
	for node in root.find_children("*", "MultiMeshInstance3D", true, false):
		batch(node.multimesh)


func collect(force := false) -> void:
	var frame := Engine.get_process_frames()
	if not force and frame < _next_scan:
		return
	_next_scan = frame + (12 if pressure else 240)
	for id in _live.keys():
		var entry: Array = _live[id]
		if not entry[0].get_ref():
			reclaimed += entry[1]
			resident -= entry[1]
			_live.erase(id)
	_watermarks()


func metrics() -> Dictionary:
	collect(true)
	return {"cpu": resident.x, "gpu": resident.y, "reserved_cpu": in_flight.x,
		"reserved_gpu": in_flight.y, "peak_cpu": peak.x, "peak_gpu": peak.y,
		"resources": _live.size(), "pressure": pressure, "pauses": pauses,
		"freed_cpu": reclaimed.x, "freed_gpu": reclaimed.y}
