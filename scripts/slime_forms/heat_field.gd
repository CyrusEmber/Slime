extends RefCounted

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
var point := Vector3.INF
var power := 0.0


func _init(config: Dictionary) -> void:
	settings = config


func add_segment(start: Vector3, end: Vector3, radius: float, rate: float, emitter: Node = null, spark := false) -> void:
	if rate > 0.0:
		_sources.append({"start": start, "end": end, "radius": radius, "rate": rate, "emitter": emitter, "spark": spark})


func add_flame(start: Vector3, end: Vector3, radius: float, rate: float, emitter: Node = null) -> void:
	# Only a continuous flame has a contact footprint. Sparks remain actor-only.
	if flame_contact.is_valid():
		flame_contact.call(start, end, radius)
	add_segment(start, end, radius, rate, emitter)


## Nearest sustained flame within the actor's warning distance. No heat is applied.
func flame_offset(actor: Node, center: Vector3, reach: float) -> Vector3:
	var result := Vector3.INF
	for source in _sources:
		if source.emitter == actor or source.spark:
			continue
		var nearest: Vector3 = source.start
		if source.start != source.end:
			nearest = Geometry3D.get_closest_point_to_segment(center, source.start, source.end)
		var gap: float = center.distance_to(nearest) - source.radius
		if gap <= reach:
			reach = gap
			result = nearest - center
	return result


func sample(actor: Node, center: Vector3, radius: float, extent := Callable()) -> void:
	point = Vector3.INF
	power = 0.0
	for source in _sources:
		if source.emitter == actor or source.rate <= power:
			continue
		var nearest: Vector3 = source.start
		if source.start != source.end:
			nearest = Geometry3D.get_closest_point_to_segment(center, source.start, source.end)
		var offset := nearest - center
		if offset.length() > source.radius + (2.0 if extent.is_valid() else radius):
			continue
		var direction := Vector3.DOWN if offset.is_zero_approx() else offset.normalized()
		var reach: float = extent.call(direction) if extent.is_valid() else radius
		if offset.length() <= reach + source.radius:
			point = direction * reach
			power = source.rate
