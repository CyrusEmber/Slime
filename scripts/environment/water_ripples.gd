extends Node

## Ping-pong ripple height field. Two SubViewports run one wave-equation step
## per fixed 1/60 s; the water shader samples the current one as `height_field`.

const STEP := 1.0 / 60.0
const MAX_SOURCES := 16

var _resolution := 256
var _extent := 16.0
var _speed := 1.35
var _damping := 0.985
var _views: Array[SubViewport] = []
var _materials: Array[ShaderMaterial] = []
# Index rotation over the three state textures: t-1, t, and the spare that
# becomes t+1. Rendering into a buffer the same draw samples is illegal.
var _cur_i := 0
var _prev_i := 1
var _spare_i := 2
var _accumulator := 0.0
var _origin := Vector2.ZERO
var _pending: Array[Vector4] = []
var _relay: Array[Vector4] = []
# Headless runs have no textures to render into, so the same equation runs over
# a PackedFloat32Array. tests/test_ripples.gd drives this path.
var _cpu: PackedFloat32Array = PackedFloat32Array()
var _cpu_prev: PackedFloat32Array = PackedFloat32Array()
var _cpu_mode := false

func configure(ripple: Dictionary) -> void:
	_resolution = int(ripple.get("resolution", 256))
	_extent = float(ripple.get("extent_m", 16.0))
	_speed = float(ripple.get("speed", 1.35))
	_damping = float(ripple.get("damping", 0.985))
	if _views.is_empty():
		_build()

func _build() -> void:
	_cpu_mode = DisplayServer.get_name() == "headless"
	if _cpu_mode:
		var cells := _resolution * _resolution
		_cpu.resize(cells)
		_cpu.fill(0.0)
		_cpu_prev.resize(cells)
		_cpu_prev.fill(0.0)
		return
	var shader := preload("res://assets/shaders/environment/ripple_step.gdshader")
	# Three states, because the second-order step needs both t and t-1 while
	# writing t+1, and a viewport cannot sample its own render target.
	# Only the spare viewport renders each step; cur and prev stay frozen.
	for i in 3:
		var view := SubViewport.new()
		view.size = Vector2i(_resolution, _resolution)
		view.transparent_bg = false
		view.disable_3d = true
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var rect := ColorRect.new()
		rect.size = Vector2(_resolution, _resolution)
		var material := ShaderMaterial.new()
		material.shader = shader
		material.set_shader_parameter("texel", Vector2(1.0 / _resolution, 1.0 / _resolution))
		material.set_shader_parameter("damping", _damping)
		rect.material = material
		view.add_child(rect)
		add_child(view)
		_views.append(view)
		_materials.append(material)

func current_texture() -> Texture2D:
	if _views.is_empty():
		return null
	return _views[_cur_i].get_texture()

func rect() -> Vector4:
	return Vector4(_origin.x, _origin.y, _extent, _extent)

## Snap the field so its origin lands on whole texels; otherwise the ripple
## pattern swims relative to the seabed as the centre moves.
func follow(center_xz: Vector2) -> void:
	var cell := _extent / float(_resolution)
	var origin := center_xz - Vector2(_extent, _extent) * 0.5
	_origin = Vector2(roundf(origin.x / cell) * cell, roundf(origin.y / cell) * cell)

func add_source(xz: Vector2, radius_m: float, amplitude: float) -> void:
	if _pending.size() >= MAX_SOURCES:
		return
	var uv := (xz - _origin) / _extent
	_pending.append(Vector4(uv.x, uv.y, radius_m / _extent, amplitude))

func step(delta: float) -> void:
	if _views.is_empty() and not _cpu_mode:
		return
	_accumulator += delta
	while _accumulator >= STEP:
		_accumulator -= STEP
		_step()

func _process(delta: float) -> void:
	step(delta)

## Highest absolute height in the field, for tests.
func peak() -> float:
	var top := 0.0
	if _cpu_mode:
		for v in _cpu:
			top = maxf(top, absf(v))
		return top
	var texture := current_texture()
	if texture == null:
		return 0.0
	var image := texture.get_image()
	for y in image.get_height():
		for x in image.get_width():
			top = maxf(top, absf(image.get_pixel(x, y).r))
	return top

func _step() -> void:
	if _cpu_mode:
		_step_cpu()
		return
	var material := _materials[_spare_i]
	material.set_shader_parameter("current_tex", _views[_cur_i].get_texture())
	material.set_shader_parameter("previous_tex", _views[_prev_i].get_texture())

	_relay.clear()
	_relay.append_array(_pending)
	_pending.clear()
	material.set_shader_parameter("source_count", _relay.size())
	if not _relay.is_empty():
		var packed: Array = []
		packed.resize(MAX_SOURCES)
		for i in MAX_SOURCES:
			packed[i] = _relay[i] if i < _relay.size() else Vector4(0, 0, 1e-5, 0)
		material.set_shader_parameter("sources", packed)
	_views[_spare_i].render_target_update_mode = SubViewport.UPDATE_ONCE
	var written := _spare_i
	_spare_i = _prev_i
	_prev_i = _cur_i
	_cur_i = written

func _step_cpu() -> void:
	var n := _resolution
	var sources := _pending.duplicate()
	_pending.clear()
	var next := PackedFloat32Array()
	next.resize(n * n)
	for y in n:
		for x in n:
			var l := _cpu[y * n + maxi(x - 1, 0)]
			var r := _cpu[y * n + mini(x + 1, n - 1)]
			var u := _cpu[maxi(y - 1, 0) * n + x]
			var d := _cpu[mini(y + 1, n - 1) * n + x]
			var value := (l + r + u + d) * 0.5 - _cpu_prev[y * n + x]
			value *= _damping
			var uv := Vector2((x + 0.5) / n, (y + 0.5) / n)
			for s in sources:
				var delta := (uv - Vector2(s.x, s.y)) / maxf(s.z, 1e-5)
				value += exp(-delta.dot(delta) * 4.0) * s.w
			var margin := minf(minf(uv.x, 1.0 - uv.x), minf(uv.y, 1.0 - uv.y))
			value *= smoothstep(0.0, 0.02, margin)
			next[y * n + x] = value
	_cpu_prev = _cpu
	_cpu = next
