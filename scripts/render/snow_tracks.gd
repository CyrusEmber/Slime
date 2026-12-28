extends RefCounted

## Retain world-space stamps independently of the short-lived puddle slots.
const Impacts := preload("res://scripts/environment/surface_impacts.gd")
const Action := Impacts.Action
const Shape := Impacts.Shape
const PLAYER_LIMIT := 256
const FOOT_LIMIT := 768
const LIFETIME := 45.0
const SIDE := 1024
const WIDTH := 25.6
const SCALE := SIDE / WIDTH

enum Style { BODY, HOOF, BOOT, DASH, LAND, PAW, TALON }


class Stamp:
	var at: Vector3
	var axis: Vector2
	var size: Vector2
	var style: int
	var depth: float
	var born: float
	var order: int
	var deposits: PackedFloat32Array


var player: Array[Stamp] = []
var feet: Array[Stamp] = []
var enabled := false
var exposure: RefCounted
var water_level := -INF
var _next_order := 0
var _deposits := PackedFloat32Array()
var _limits: Image
var _limits_texture: ImageTexture
var _clock := 0.0
var _dirty := false
var _view: SubViewport
var _mesh: MultiMesh
var _area := Vector4.ZERO
var _last_draw := 0.0


## A stamp may span two finishes. Capture each finish separately and let
## its shader apply the same grain and slope mask as the snow itself.
func sample_materials(materials: Array[ShaderMaterial]) -> bool:
	var levels := PackedFloat32Array()
	var covered := false
	for material in materials:
		var history = material.get_shader_parameter(&"weather_history")
		var amount: float = history.y if history is Vector3 else 0.0
		levels.append(amount)
		covered = covered or amount > 0.0
	if covered and levels != _deposits:
		for i in mini(levels.size(), _deposits.size()):
			if levels[i] >= _deposits[i]:
				continue
			# A partial thaw must not uncover old prints on refreezing.
			for marks in [feet, player]:
				for mark: Stamp in marks:
					mark.deposits[i] = minf(mark.deposits[i], levels[i])
			_dirty = true
	_deposits = levels
	return covered


func advance(delta: float, covered: bool, snowfall: float) -> void:
	enabled = covered
	if not covered:
		if not feet.is_empty() or not player.is_empty():
			feet.clear()
			player.clear()
			_dirty = true
		return
	_clock += delta * (1.0 + 4.0 * snowfall)
	for marks in [feet, player]:
		while not marks.is_empty() and _clock - marks[0].born >= LIFETIME:
			marks.pop_front()
			_dirty = true


func record(at: Vector3, velocity: Vector3, radius: float, action: int, owner: bool, shape: int) -> void:
	if not enabled or at.y <= water_level + 0.03 or (exposure and not exposure.exposed(at)):
		return
	var mark := Stamp.new()
	mark.order = _next_order
	_next_order += 1
	mark.deposits = _deposits
	mark.born = _clock
	mark.at = at
	var motion := Vector2(velocity.x, velocity.z)
	var speed := motion.length()
	mark.axis = motion.normalized() if speed > 0.01 else Vector2.RIGHT
	mark.depth = 0.56
	mark.style = Style.BODY
	mark.size = Vector2(1.05, 0.93) * radius
	if shape == Shape.BOOT:
		mark.style = Style.BOOT
		mark.size = Vector2(1.13, 0.57) * radius
	elif shape == Shape.HOOF:
		mark.style = Style.HOOF
		mark.size = Vector2(1.12, 0.89) * maxf(0.072, radius)
	elif shape == Shape.PAW or shape == Shape.TALON:
		mark.style = Style.PAW if shape == Shape.PAW else Style.TALON
		mark.size = Vector2(1.14, 0.98) * maxf(0.075, radius)
	elif action == Action.LAND:
		mark.style = Style.LAND
		mark.depth = 0.78 + minf(0.22, absf(velocity.y) * 0.05)
		mark.size = Vector2.ONE * radius * (1.22 + mark.depth * 0.20)
	elif action == Action.POUNCE or (action == Action.SLIDE and speed > 3.0):
		mark.style = Style.DASH
		mark.depth = 0.92 if action == Action.POUNCE else 0.72
		mark.size = Vector2(radius + minf(0.55, speed * 0.08), radius * 0.87)
		# The kick scuffs the snow behind the last point of support.
		mark.at -= Vector3(mark.axis.x, 0, mark.axis.y) * (mark.size.x - radius)
	elif action == Action.LAUNCH:
		mark.depth = 0.74
	if shape != Shape.SLIME:
		if action == Action.LAND:
			mark.size *= 1.2
			mark.depth = 0.88
		elif speed > 3.0:
			mark.size.x *= 1.3
			mark.depth = 0.72
	var marks := player if owner else feet
	# Preserve a crater through a short slide, but always record the next takeoff.
	if owner and not marks.is_empty() and action == Action.SLIDE:
		var previous: Stamp = marks.back()
		if previous.style == Style.LAND and mark.at.distance_to(previous.at) < previous.size.y * 0.6:
			return
	if marks.size() >= (PLAYER_LIMIT if owner else FOOT_LIMIT):
		marks.pop_front()
	marks.append(mark)
	_dirty = true


func _setup(host: Node, materials: Array[ShaderMaterial]) -> void:
	_view = SubViewport.new()
	_view.name = "SnowImprints"
	_view.disable_3d = true
	_view.use_hdr_2d = true
	_view.transparent_bg = true
	_view.size = Vector2i(SIDE, SIDE)
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	host.add_child(_view)
	var batch := MultiMeshInstance2D.new()
	_mesh = MultiMesh.new()
	_mesh.transform_format = MultiMesh.TRANSFORM_2D
	_mesh.use_custom_data = true
	_mesh.mesh = QuadMesh.new()
	_mesh.instance_count = PLAYER_LIMIT + FOOT_LIMIT
	_mesh.visible_instance_count = 0
	batch.multimesh = _mesh
	var ink := ShaderMaterial.new()
	ink.shader = preload("res://assets/shaders/environment/snow_stamp.gdshader")
	batch.material = ink
	_view.add_child(batch)
	_limits = Image.create(PLAYER_LIMIT + FOOT_LIMIT, materials.size(), false, Image.FORMAT_RF)
	_limits_texture = ImageTexture.create_from_image(_limits)
	for i in materials.size():
		materials[i].set_shader_parameter(&"snow_tracks", _view.get_texture())
		materials[i].set_shader_parameter(&"snow_limits", _limits_texture)
		materials[i].set_shader_parameter(&"snow_row", i)


## Merge the independent budgets in submission order, including same-frame ties.
func ordered() -> Array[Stamp]:
	var result: Array[Stamp] = []
	var i := 0
	var j := 0
	while i < player.size() or j < feet.size():
		if j == feet.size() or (i < player.size() and player[i].order < feet[j].order):
			result.append(player[i])
			i += 1
		else:
			result.append(feet[j])
			j += 1
	return result


func publish(host: Node, eye: Vector3, materials: Array[ShaderMaterial]) -> void:
	if player.is_empty() and feet.is_empty():
		if _area.w != 0.0:
			_area = Vector4.ZERO
			for material in materials:
				material.set_shader_parameter(&"snow_track_area", _area)
		return
	if not _view:
		_setup(host, materials)
	var center := eye.snapped(Vector3.ONE * 2.0)
	var corner := Vector2(center.x, center.z) - Vector2.ONE * WIDTH * 0.5
	var area := Vector4(corner.x, corner.y, center.y - 16.0, 1.0 / WIDTH)
	if not _dirty and _area == area and _clock - _last_draw < 0.25:
		return
	_dirty = false
	_last_draw = _clock
	var count := 0
	for mark in ordered():
		var point := Vector2(mark.at.x, mark.at.z) - corner
		var y := mark.at.y - area.z
		if y < 0.0 or y > 32.0 or not Rect2(-2, -2, WIDTH + 4, WIDTH + 4).has_point(point):
			continue
		var along := mark.axis
		var across := Vector2(-along.y, along.x)
		var size := mark.size * (2.0 * SCALE)
		var pose := Transform2D(along * size.x, across * size.y, point * SCALE)
		var fade := 1.0 - smoothstep(0.15, 1.0, (_clock - mark.born) / LIFETIME)
		_mesh.set_instance_transform_2d(count, pose)
		_mesh.set_instance_custom_data(count, Color(mark.style, mark.depth, y, fade))
		for i in materials.size():
			var limit := mark.deposits[i] if i < mark.deposits.size() else 1.0
			_limits.set_pixel(count, i, Color(limit, 0, 0))
		count += 1
	_limits_texture.update(_limits)
	_mesh.visible_instance_count = count
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	if _area != area:
		_area = area
		for material in materials:
			material.set_shader_parameter(&"snow_track_area", area)
