extends RefCounted

const INDEX_MIN := 12
const BLOCK := 8
# Only pad the coarse boxes for rounding in AABB merges at world scale.
const BOUNDS_PAD := 0.001

const GROUP := &"slime_heat_sources"

const RECEIVERS := &"heat_receivers"


## One per vulnerable receiver. Fuel and the application of loss belong to the owner.
class Exposure:
	var heat := 0.0

	func step(delta: float, power: float, settings: Dictionary, ignite := Callable()) -> float:
		if power <= 0.0:
			heat = move_toward(heat, 0.0, settings.cooling * delta)
			return 0.0
		heat += power * delta
		if ignite.is_valid() and heat + 0.000001 >= settings.ignition_threshold and ignite.call():
			heat = 0.0
			return 0.0
		var hits := floori((heat + 0.000001) / settings.injury_threshold)
		heat = maxf(0.0, heat - hits * settings.injury_threshold)
		return hits * settings.contact_loss


var settings: Dictionary
var flame_contact := Callable()
var _sources: Array[Dictionary] = []
var _bounds: Array[AABB] = []
var _sealed := false
var _reads_to_index := 0
var point := Vector3.INF
var power := 0.0


func _init(config: Dictionary) -> void:
	settings = config


func add_segment(start: Vector3, end: Vector3, radius: float, rate: float, emitter: Node = null, spark := false) -> void:
	if not _sealed and rate > 0.0:
		_sources.append({"start": start, "end": end, "radius": radius, "rate": rate, "emitter": emitter, "spark": spark})


func add_flame(start: Vector3, end: Vector3, radius: float, rate: float, emitter: Node = null) -> void:
	# Only a continuous flame has a contact footprint. Sparks remain actor-only.
	if not _sealed and flame_contact.is_valid():
		flame_contact.call(start, end, radius)
	add_segment(start, end, radius, rate, emitter)


## Close the emitter roster before any receiver reacts. Consecutive zones
## share a conservative bound. A long segment costs a single entry.
func seal(indexed := true) -> void:
	if _sealed:
		return
	_sealed = true
	if indexed and _sources.size() >= INDEX_MIN:
		# A single body read is cheaper than constructing the same bounds
		# for every source. Contact and avoidance can amortize that cost.
		_reads_to_index = 2


func _index_sources() -> void:
	for start in range(0, _sources.size(), BLOCK):
		var bounds := AABB()
		for i in range(start, mini(start + BLOCK, _sources.size())):
			var source := _sources[i]
			var a: Vector3 = source.start
			var b: Vector3 = source.end
			var box := AABB(a, b - a).abs().grow(source.radius)
			bounds = box if i == start else bounds.merge(box)
		_bounds.append(bounds.grow(BOUNDS_PAD))


func _near(center: Vector3, reach: float, paired := false) -> Array[Dictionary]:
	if _reads_to_index > 0:
		_reads_to_index = 0 if paired else _reads_to_index - 1
		if _reads_to_index == 0:
			_index_sources()
	if _bounds.is_empty():
		return _sources
	# Keep a contiguous run intact, including all sources when crowded.
	# The exact segment tests still own tangency and both tie policies.
	var first := -1
	var result: Array[Dictionary] = []
	for i in _bounds.size():
		if _bounds[i].grow(reach).has_point(center):
			if first < 0:
				first = i * BLOCK
		elif first >= 0:
			result.append_array(_sources.slice(first, i * BLOCK))
			first = -1
	if first == 0:
		return _sources
	if first >= 0:
		result.append_array(_sources.slice(first))
	return result


## Nearest sustained flame within the actor's warning distance. No heat is applied.
func flame_offset(actor: Node, center: Vector3, reach: float) -> Vector3:
	var result := Vector3.INF
	for source: Dictionary in _near(center, reach):
		if source.emitter == actor or source.spark:
			continue
		var a: Vector3 = source.start
		var b: Vector3 = source.end
		var offset := (a if a == b else Geometry3D.get_closest_point_to_segment(center, a, b)) - center
		var gap: float = offset.length() - source.radius
		if gap <= reach:
			reach = gap
			result = offset
	return result


## A resident can ask for a warning alongside contact. Keep both winners
## independent, including when a closer sustained flame is weaker than a spark.
func sample(actor: Node, center: Vector3, radius: float, extent := Callable(), warning_reach := -1.0) -> Vector3:
	point = Vector3.INF
	power = 0.0
	if _sources.is_empty():
		return Vector3.INF
	var warning := Vector3.INF
	var warn := warning_reach >= 0.0
	var deformed := extent.is_valid()
	var bound := 2.0 if deformed else radius
	var sources := _sources if _sources.size() < INDEX_MIN else _near(center, maxf(bound, warning_reach), warn)
	for source: Dictionary in sources:
		if source.emitter == actor:
			continue
		var rate: float = source.rate
		var sustained: bool = warn and not source.spark
		if rate <= power and not sustained:
			continue
		var a: Vector3 = source.start
		var b: Vector3 = source.end
		var r: float = source.radius
		var offset := (a if a == b else Geometry3D.get_closest_point_to_segment(center, a, b)) - center
		var distance := offset.length()
		if sustained and distance - r <= warning_reach:
			warning_reach = distance - r
			warning = offset
		if rate <= power or distance > r + bound:
			continue
		var direction := Vector3.DOWN if offset.is_zero_approx() else offset.normalized()
		var reach: float = extent.call(direction) if deformed else radius
		if distance <= reach + r:
			point = direction * reach
			power = rate
	return warning
