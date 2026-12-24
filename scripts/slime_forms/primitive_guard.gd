extends Node

## A held hit is committed after the release grace period. Ordinary damage
## (falls, oil, fire) never enters this path.
const FULL_CHARGE := 0.45
const MIN_CHARGE := 0.12
const BEFORE := 0.10
const AFTER := 0.08
const DAMAGE_SCALE := 0.4

var _colony: Node3D
var _body: SoftBody3D
var _held := false
var _load := 0.0
var _release_left := 0.0
var _hit_left := 0.0
var _pending := 0.0
var _reflect: Callable
var _incoming := Vector3.ZERO


func setup(colony: Node3D) -> void:
	_colony = colony
	colony.resources.guard = self
	colony.player.form_changed.connect(_bind_body)
	colony.player.spawned.connect(func(_at: Vector3): reset())
	_bind_body(colony.player.form_id, colony.player.body)


func _bind_body(id: String, body: Node3D) -> void:
	_body = null
	if id == "primitive":
		_body = body.get_node("Slime")
		_body.guarding = _held
	else:
		_cancel()


func _blocked() -> bool:
	return not _body or _colony.preview or get_tree().has_group(&"open_game_menu") \
			or get_tree().has_group(&"crest_helm") or (DisplayServer.get_name() != "headless" \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED)


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_MIDDLE or _blocked():
		return
	if event.pressed:
		if _held or _pending > 0.0:
			return
		_load = 0.0
		_release_left = 0.0
		_held = true
		_body.cancel_jump_charge()
		_body.guarding = true
	elif _held:
		_held = false
		_body.guarding = false
		if _load >= MIN_CHARGE:
			_release_left = BEFORE
	get_viewport().set_input_as_handled()


func reset() -> void:
	if _body:
		_body.guarding = false
	_held = false
	_load = 0.0
	_release_left = 0.0
	_clear_hit()


func _clear_hit() -> void:
	_hit_left = 0.0
	_pending = 0.0
	_reflect = Callable()


func _cancel() -> void:
	if _pending > 0.0:
		_colony.resources.take_damage(_pending)
	reset()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_PAUSED:
		_cancel()


func _physics_process(delta: float) -> void:
	if not _held and _release_left <= 0.0 and _pending <= 0.0:
		return
	if _blocked():
		_cancel()
		return
	if _pending > 0.0:
		if _release_left > 0.0:
			_rebound()
			return
		_hit_left -= delta
		if _hit_left <= 0.0:
			_colony.resources.take_damage(_pending)
			_clear_hit()
	elif _held:
		_load = minf(FULL_CHARGE, _load + delta)
	else:
		_release_left = maxf(0.0, _release_left - delta)


func face_threat(at: Vector3) -> void:
	if _held and _body:
		_body.guard_facing = (at - _body.body_center()).slide(Vector3.UP).normalized()


func intercept(amount: float, incoming: Vector3, reflect: Callable) -> bool:
	if _blocked() or (not _held and _release_left <= 0.0):
		return false
	_body.absorb_strike(incoming)
	if _pending > 0.0 or _load < MIN_CHARGE:
		_colony.resources.take_damage(amount * DAMAGE_SCALE)
		return true
	_pending = amount * DAMAGE_SCALE
	_incoming = incoming
	_reflect = reflect
	_hit_left = AFTER
	if _release_left > 0.0:
		_rebound()
	return true


func _rebound() -> void:
	var strength := _load / FULL_CHARGE
	var reflect := _reflect
	reset()
	var away := _incoming.slide(Vector3.UP).normalized()
	_body.apply_central_impulse((away * 1.5 + Vector3.UP) * strength * _body.total_mass)
	if reflect.is_valid():
		reflect.call(strength)
