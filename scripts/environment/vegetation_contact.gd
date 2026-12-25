extends Node3D

## SurvivalLandscape keeps one state per placement, independent of visible draw slots.
const PropLod := preload("res://scripts/environment/prop_lod.gd")
const FireView := preload("res://scripts/environment/vegetation_fire.gd")
const FlameSites := preload("res://scripts/environment/flame_sites.gd")
const PalmFall := preload("res://scripts/environment/palm_fall.gd")
const Sounds := preload("res://data/GameAudio.tres")
const GRASS_SECONDS := 3.0
const PALM_SECONDS := 6.0
const CROWN_FADE_SECONDS := 1.8
const WET_SECONDS := 6.0
const SPREAD_SECONDS := 1.0
const GRASS_RISE_SECONDS := 0.8
const TREE_STEP_SECONDS := 0.45
const PATCH_RADIUS := 0.60
const DENSE_SPACING_RATIO := 0.80

enum State { DRY, WET, BURNING, CHARRED }


class Zone:
	var start: Vector3
	var end: Vector3
	var radius: float

	func _init(a: Vector3, b: Vector3, r: float) -> void:
		start = a
		end = b
		radius = r


class Plant:
	var state := State.DRY
	var exposed := true
	var palm := false
	var collider: CollisionShape3D
	var zones: Array[Zone] = []
	var batches: Array[PropLod.Batch] = []
	var indices := PackedInt32Array()
	var started := 0.0
	var lifetime := 0.0
	var spread_in := 0.0
	var first_zone := 0

	func delay(index: int) -> float:
		return absi(index - first_zone) * TREE_STEP_SECONDS

	func change(next: State) -> void:
		state = next
		show_front(0.0)

	func show_front(progress: float) -> void:
		for i in batches.size():
			var data := batches[i].custom[indices[i]]
			data.g = float(state)
			data.b = -float(first_zone) if palm else 1.0
			data.a = progress if state == State.BURNING else 1.0
			batches[i].set_custom(indices[i], data)


var plants: Dictionary[Vector3, Plant] = {}
var _palms: Array[Plant] = []
var lod: PropLod
var ground: ShaderMaterial
var _cells := {}
var _reach := 0.0
var _wet: Dictionary[Plant, float] = {}
var _burning: Dictionary[Plant, bool] = {}
var _falling: Dictionary[Plant, PalmFall] = {}
var _clock := 0.0
var _fire_view: FireView
var _fire_sound: AudioStreamPlayer3D
var _sites := FlameSites.new()
var _fires_changed := false
var _raining := false
var _rain_until := -INF
var _next_expiry := INF
var _rain_order: Array[Plant] = []


func set_exposure(exposure: RefCounted) -> void:
	# Freeze the old group's deadline before anyone enters or leaves shelter.
	for plant in _wet:
		if plant.exposed:
			_wet[plant] = maxf(_wet[plant], _rain_until)
			_next_expiry = minf(_next_expiry, _wet[plant])
	_rain_until = -INF
	_raining = false
	for plant in _rain_order:
		var top := plant.zones.back() as Zone
		plant.exposed = exposure.exposed(top.end + Vector3.UP * top.radius)


func _rain() -> float:
	var weather := get_parent().get_node_or_null("IslandWeather")
	return float(weather.state.air.get("rain", 0.0)) if weather else 0.0


func canopy_distance(point: Vector2) -> float:
	var best := INF
	for plant in _palms:
		if plant.state == State.CHARRED:
			continue
		var crown: Vector3 = plant.zones.back().end
		best = minf(best, point.distance_squared_to(Vector2(crown.x, crown.z)))
	return sqrt(best)


func add_plant(placement: Transform3D, shape: Dictionary, palm: bool) -> void:
	var plant := Plant.new()
	plant.palm = palm
	plants[placement.origin] = plant
	_rain_order.append(plant)
	if _raining:
		_next_expiry = minf(_next_expiry, _rain_until)
		_raining = false
	var scale_factor := placement.basis.x.length()
	var base := placement.origin
	if palm:
		_palms.append(plant)
		# Roots, the curved trunk and the elevated crown share one fuel supply.
		var root := base + Vector3.UP * 0.07 * scale_factor
		var span := float(shape.get("root_span", shape.radius * 4.3))
		plant.zones.append(Zone.new(root, root, span * scale_factor))
		var previous := base
		for i in range(1, 4):
			var t := i / 3.0
			var point := placement * Vector3(t * shape.lean + 4.0 * t * (1.0 - t) * shape.bow, t * shape.height, 0)
			plant.zones.append(Zone.new(previous, point, float(shape.radius) * scale_factor * 1.3))
			previous = point
		plant.zones.append(Zone.new(previous, previous, float(shape.span) * scale_factor * 0.68))
	else:
		var radius := float(shape.arch) * scale_factor
		var center := base + Vector3.UP * (float(shape.height) * scale_factor - radius)
		plant.zones.append(Zone.new(center, center, radius))
	for zone in plant.zones:
		var offset := zone.end - base
		_reach = maxf(_reach, Vector2(offset.x, offset.z).length() + zone.radius)
	var cell := Vector2i(floori(base.x), floori(base.z))
	if not _cells.has(cell):
		_cells[cell] = []
	_cells[cell].append(plant)


func bind_batch(batch: PropLod.Batch, role: String, material: ShaderMaterial) -> Vector3:
	# Each variant shares one local joint for both the leaf material and the fire.
	var first := batch.transforms[0]
	var zones := plants[first.origin].zones
	var joint := first.affine_inverse() * zones[-1].start
	_sites.bind(batch.levels[0], joint, role, material)
	if role in ["grass", "crown"]:
		# A tuft or crown identifies the same recipe across placement groups.
		var surface := _sites.surfaces[batch.levels[0]]
		if surface.copies == 0:
			if role == "crown":
				var radius := zones[1].radius / (1.3 * first.basis.x.length())
				surface.add_stem(joint, first.affine_inverse() * zones[1].end, radius)
			surface.finish()
		surface.copies += batch.transforms.size()
	for index in batch.transforms.size():
		var plant := plants[batch.transforms[index].origin]
		plant.batches.append(batch)
		plant.indices.append(index)
	return joint


func touch_body(player: Node3D, burning_oil: bool) -> void:
	var water: bool = player.form_id == "water"
	if not water and player.form_id != "fire" and not burning_oil:
		return
	var body: Node3D = player.body
	var center: Vector3 = body.body_center()
	# Reject distant plants before sampling the deformed support in each direction.
	var radius_squared := 0.0
	for point: Vector3 in body.body_surface_points():
		radius_squared = maxf(radius_squared, point.distance_squared_to(center))
	_contact(center, center, sqrt(radius_squared), water, body.body_extent)


func wet(start: Vector3, end: Vector3, radius: float) -> void:
	_contact(start, end, radius, true)


func ignite(start: Vector3, end: Vector3, radius: float) -> void:
	_contact(start, end, radius, false)


func _contact(start: Vector3, end: Vector3, radius: float, water: bool, extent := Callable()) -> void:
	var raining := _rain() > 0.0
	var margin := Vector3.ONE * (radius + _reach)
	var low := (start.min(end) - margin).floor()
	var high := (start.max(end) + margin).floor()
	for x in range(int(low.x), int(high.x) + 1):
		for z in range(int(low.z), int(high.z) + 1):
			var cell := Vector2i(x, z)
			if not _cells.has(cell):
				continue
			for plant: Plant in _cells[cell]:
				if plant.state == State.CHARRED or (not water and (
						plant.state != State.DRY or (raining and plant.exposed))):
					continue
				var contact := _touching_zone(plant, start, end, radius, extent)
				if contact < 0:
					continue
				if water:
					_soak(plant)
				else:
					plant.first_zone = contact
					_ignite_patch(plant)


func _ignite_patch(seed_plant: Plant) -> void:
	var patch: Array[Plant] = [seed_plant]
	if not seed_plant.palm:
		_collect_grass(patch)
	for plant in patch:
		plant.change(State.BURNING)
		plant.started = _clock
		plant.lifetime = PALM_SECONDS if plant.palm else GRASS_SECONDS
		plant.spread_in = SPREAD_SECONDS
		_burning[plant] = true
	_fires_changed = true


func _collect_grass(patch: Array[Plant]) -> void:
	var raining := _rain() > 0.0
	var seed_plant := patch[0]
	# Only densely interwoven blades light together. Walk real contacts so
	# a wet strip or stone can divide even a very small patch.
	var origin := seed_plant.zones[0].start
	var nearby: Array[Plant] = []
	for x in range(floori(origin.x - PATCH_RADIUS), floori(origin.x + PATCH_RADIUS) + 1):
		for z in range(floori(origin.z - PATCH_RADIUS), floori(origin.z + PATCH_RADIUS) + 1):
			for other: Plant in _cells.get(Vector2i(x, z), []):
				if other.palm or other.state != State.DRY or other == seed_plant or (raining and other.exposed):
					continue
				if origin.distance_to(other.zones[0].start) <= PATCH_RADIUS:
					nearby.append(other)
	var cursor := 0
	while cursor < patch.size() and not nearby.is_empty():
		var source := patch[cursor].zones[0]
		cursor += 1
		for i in range(nearby.size() - 1, -1, -1):
			var target := nearby[i].zones[0]
			if source.start.distance_to(target.start) > DENSE_SPACING_RATIO * (source.radius + target.radius):
				continue
			if _touching_zone(nearby[i], source.start, source.end, source.radius, Callable()) >= 0:
				patch.append(nearby.pop_at(i))


func _touching_zone(plant: Plant, start: Vector3, end: Vector3, radius: float, extent: Callable) -> int:
	for index in plant.zones.size():
		var zone := plant.zones[index]
		var a := start
		var b := zone.start
		if start != end and zone.start != zone.end:
			var pair := Geometry3D.get_closest_points_between_segments(start, end, zone.start, zone.end)
			a = pair[0]
			b = pair[1]
		elif start != end:
			a = Geometry3D.get_closest_point_to_segment(b, start, end)
		elif zone.start != zone.end:
			b = Geometry3D.get_closest_point_to_segment(a, zone.start, zone.end)
		var distance := a.distance_to(b)
		if distance > radius + zone.radius:
			continue
		if extent.is_valid() and distance > zone.radius + float(extent.call(a.direction_to(b))):
			continue
		# A narrow rock can separate two overlapping tufts. Stop at the palm's
		# surface so its own solid trunk cannot shield it from direct contact.
		var limit := b.move_toward(a, zone.radius) if plant.palm else b
		if not a.is_equal_approx(limit):
			var query := PhysicsRayQueryParameters3D.create(a, limit, PhysicsLayers.WORLD)
			if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
				continue
		return index
	return -1


func _soak(plant: Plant, rainfall := false) -> void:
	if plant.state == State.CHARRED:
		return
	# A covered plant or a local splash after rain has its own deadline.
	if not rainfall:
		_wet[plant] = _clock + WET_SECONDS
		_next_expiry = minf(_next_expiry, _wet[plant])
	elif plant.state != State.WET:
		_wet[plant] = 0.0
	if plant.state != State.WET:
		if _burning.erase(plant):
			_fires_changed = true
		plant.change(State.WET)


func _update_wetness(rain: bool) -> void:
	if rain:
		_rain_until = _clock + WET_SECONDS
		if not _raining:
			for plant in _rain_order:
				if plant.exposed:
					_soak(plant, true)
	elif _raining:
		_next_expiry = minf(_next_expiry, _rain_until)
	_raining = rain
	if _clock + 1e-8 < _next_expiry:
		return
	_next_expiry = INF
	for plant: Plant in _wet.keys():
		if rain and plant.exposed:
			continue
		var deadline := _wet[plant]
		if plant.exposed:
			deadline = maxf(deadline, _rain_until)
		if _clock + 1e-8 >= deadline:
			_wet.erase(plant)
			plant.change(State.DRY)
		else:
			_next_expiry = minf(_next_expiry, deadline)


func step(delta: float, player: Node3D = null, burning_oil := false) -> void:
	_clock += delta
	_update_wetness(_rain() > 0.0)
	if player:
		touch_body(player, burning_oil)
	# Snapshot the front so a single tick cannot light a whole meadow.
	for plant: Plant in _burning.keys():
		var age := _clock - plant.started
		if age >= plant.lifetime:
			_burning.erase(plant)
			_fires_changed = true
			plant.change(State.CHARRED)
			if plant.collider:
				var spine := PackedVector3Array()
				for i in range(1, plant.zones.size() - 1):
					spine.append(plant.zones[i].end)
				plant.collider.disabled = true
				_falling[plant] = PalmFall.new(plant.collider.transform, spine,
						plant.zones[1].radius / 1.3, get_world_3d().direct_space_state)
			continue
		# The contacted part lights first. A tree still has one lifetime and
		# a single splash can put out the whole tree before fire reaches the top.
		var rise := TREE_STEP_SECONDS if plant.palm else GRASS_RISE_SECONDS
		var fade := plant.lifetime - CROWN_FADE_SECONDS
		if plant.palm and age >= fade:
			plant.show_front(plant.zones.size() + smoothstep(fade, plant.lifetime, age))
		elif age - delta < rise * plant.zones.size():
			plant.show_front(minf(age / rise, plant.zones.size()))
		if plant.first_zone != 0 and age - delta < plant.delay(0) and age >= plant.delay(0):
			_fires_changed = true
		plant.spread_in -= delta
		if plant.spread_in <= 0.0:
			plant.spread_in += SPREAD_SECONDS
			for i in plant.zones.size():
				if age >= plant.delay(i):
					var zone := plant.zones[i]
					ignite(zone.start, zone.end, zone.radius)
	for plant: Plant in _falling.keys():
		var elapsed := _clock - plant.started - plant.lifetime
		var pose := _falling[plant].pose(elapsed)
		for i in plant.batches.size():
			lod.move_instance(plant.batches[i], plant.indices[i], pose)
		if elapsed >= PalmFall.DURATION:
			plant.collider.transform = pose
			plant.collider.disabled = false
			_falling.erase(plant)
			Sounds.play_at(self, "tree_fall", plant.collider.global_position)
	if is_inside_tree() and (not _burning.is_empty() or _fire_sound):
		_fire_audio(player, delta)


func _fire_audio(player: Node3D, delta: float) -> void:
	# One spatial loop for the nearest part of the fire, even across a dense meadow.
	if not _fire_sound:
		_fire_sound = Sounds.voice(self, "BrushFire", "brush_fire")
		_fire_sound.max_distance = 24.0
	var at := _fire_sound.global_position
	if not _burning.is_empty():
		var listener: Vector3 = player.body.body_center() if player else at
		var nearest := INF
		for plant: Plant in _burning:
			var point := plant.zones[plant.first_zone].start
			var distance := point.distance_squared_to(listener)
			if distance < nearest:
				nearest = distance
				at = point
	Sounds.fire_loop(_fire_sound, at, float(not _burning.is_empty()), delta)


func emit_heat(field: RefCounted) -> void:
	for plant: Plant in _burning:
		for i in plant.zones.size():
			if _clock - plant.started >= plant.delay(i):
				var zone := plant.zones[i]
				field.add_segment(zone.start, zone.end, zone.radius, field.settings.campfire_heat)
	if ground and not _fire_view and not _burning.is_empty() and RenderingServer.get_rendering_device():
		_fire_view = FireView.new(ground, plants, _sites, GRASS_RISE_SECONDS, CROWN_FADE_SECONDS, TREE_STEP_SECONDS)
		add_child(_fire_view)
	if _fire_view:
		_fire_view.draw(_burning, _clock, _fires_changed)
		_fires_changed = false
