extends RefCounted

## One instance per actor. Only the owner changes inventory and volume.
var settings: Dictionary
var digesting := false
var elapsed := 0.0
var burning := false
var rinse_pending := false
var burn_elapsed := 0.0
var contact_local := Vector3.ZERO
var scorched := false
var _spent := false
var _ticks_paid := 0
var exposure := preload("res://scripts/slime_forms/heat_field.gd").Exposure.new()
var carried := false
var residue := 0.0
var _recovering := false


func set_carried(value: bool) -> void:
	carried = value
	if carried and not burning and not _recovering:
		residue = settings.carried_film


func film() -> float:
	if burning:
		return 0.0
	if digesting and not _spent and elapsed >= settings.film_onset_s:
		return maxf(residue, settings.meal_film * smoothstep(0.0, 0.5, settings.digestion_s - elapsed))
	return residue


## Player and family share the post-movement snapshot. A burn ending on
## this step cannot also receive fresh contact from the same snapshot.
func step_in_field(delta: float, point: Vector3, power: float, receptive: bool) -> float:
	var accept := receptive and not burning
	var loss := step(delta)
	if not accept or delta <= 0.0:
		return loss
	var ignition := ignite.bind(point) if exposed() else Callable()
	return loss + exposure.step(delta, power if point.is_finite() else 0.0, settings, ignition)


func _init(config: Dictionary) -> void:
	settings = config


func can_eat() -> bool:
	return not digesting and not burning


func start_meal() -> bool:
	if not can_eat():
		return false
	commit_meal()
	return true


## Called immediately after can_eat and a successful serving claim.
func commit_meal() -> void:
	digesting = true
	elapsed = 0.0
	_spent = false
	burn_elapsed = 0.0
	_ticks_paid = 0
	contact_local = Vector3.ZERO


func exposed() -> bool:
	return film() > 0.0


func ignite(point_local: Vector3) -> bool:
	if not exposed() or not point_local.is_finite():
		return false
	_spent = true
	_clear_film()
	contact_local = point_local
	burning = true
	return true


## Return only newly due volume loss, including the last complete fuel interval.
func step(delta: float) -> float:
	if delta <= 0.0:
		return 0.0
	if rinse_pending:
		rinse_pending = false
		_clear_film()
		if exposed() or burning:
			_spent = true
			burning = false
	elif not burning:
		var duration: float = settings.recover_s if carried else settings.residue_s
		residue = move_toward(residue, settings.carried_film if carried else 0.0, delta * settings.carried_film / duration)
		if residue >= settings.carried_film:
			_recovering = false
	if digesting:
		elapsed = minf(settings.digestion_s, elapsed + delta)
		if elapsed + 0.000001 >= settings.digestion_s:
			elapsed = settings.digestion_s
			digesting = false
	if not burning:
		return 0.0
	burn_elapsed = minf(settings.burn_s, burn_elapsed + delta)
	if burn_elapsed + 0.000001 >= settings.burn_s:
		burn_elapsed = settings.burn_s
		_finish_burn()
	var completed := floori((burn_elapsed + 0.000001) / settings.damage_tick_s)
	var due := completed - _ticks_paid
	_ticks_paid = completed
	return due * settings.loss_per_tick


func _clear_film() -> void:
	exposure.heat = 0.0
	residue = 0.0
	_recovering = carried


func leave_primitive() -> void:
	exposure.heat = 0.0
	_spent = true
	if burning:
		_finish_burn()


func _finish_burn() -> void:
	burning = false
	scorched = true


func reset() -> void:
	carried = false
	_clear_film()
	rinse_pending = false
	digesting = false
	elapsed = 0.0
	burning = false
	burn_elapsed = 0.0
	_ticks_paid = 0
	contact_local = Vector3.ZERO
	_spent = false
	scorched = false
