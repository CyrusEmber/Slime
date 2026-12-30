extends Node

const Sounds := preload("res://data/GameAudio.tres")

## A held hit is committed after the release grace period. Ordinary damage
## (falls, oil, fire) never enters this path.
const MIN_CHARGE := 0.12
const BEFORE := 0.10
const AFTER := 0.08

static var motion_tuning := preload("res://data/SlimeMotion.tres")

var _colony: Node3D
var _body: SoftBody3D
var _held := false
var _load := 0.0
var _release_left := 0.0
var _hit_left := 0.0
var _pending := 0.0
var _reflect: Callable
var _incoming := Vector3.ZERO
var _contact := Vector3.INF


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
	return not _body or not _colony.player.accepts_actions() or _colony.preview or get_tree().has_group(&"open_game_menu") \
			or get_tree().has_group(&"crest_helm") or (DisplayServer.get_name() != "headless" \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED)


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.is_action("primitive_guard") or _blocked():
		return
	if event.pressed:
		if _held or _pending > 0.0:
			return
		_load = 0.0
		_release_left = 0.0
		_held = true
		_body.cancel_jump_charge()
		_body.guarding = true
		Sounds.play_at(self, "guard_brace", _body.body_center())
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
	_contact = Vector3.INF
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
			_block(_pending, _incoming, _contact)
			_clear_hit()
	elif _held:
		_load = minf(motion_tuning.guard_charge, _load + delta)
	else:
		_release_left = maxf(0.0, _release_left - delta)


func face_threat(at: Vector3) -> void:
	if _held and _body:
		_body.guard_facing = (at - _body.body_center()).slide(Vector3.UP).normalized()


func intercept(amount: float, incoming: Vector3, reflect: Callable, point := Vector3.INF) -> bool:
	if not _body or amount <= 0.0:
		return false
	if not point.is_finite():
		# Reach-based attacks have no weapon sweep. Sample the facing side once.
		var outward := -incoming.normalized()
		point = _body.body_center() + outward * _body.body_extent(outward)
	if _blocked() or (not _held and _release_left <= 0.0):
		_colony.resources.feedback.show_impact(&"hurt", point, -incoming, amount)
		return false
	_body.absorb_strike(incoming)
	if _pending > 0.0 or _load < MIN_CHARGE:
		_block(amount * (1.0 - motion_tuning.damage_reduction), incoming, point)
		return true
	_pending = amount * (1.0 - motion_tuning.damage_reduction)
	_incoming = incoming
	_contact = point
	_reflect = reflect
	_hit_left = AFTER
	if _release_left > 0.0:
		_rebound()
	return true


func _block(damage: float, incoming: Vector3, point: Vector3) -> void:
	Sounds.play_at(self, "guard_block", _body.body_center())
	_colony.resources.feedback.show_impact(&"block", point, -incoming, damage)
	_colony.resources.take_damage(damage)


func _rebound() -> void:
	var strength := _load / motion_tuning.guard_charge * motion_tuning.rebound
	var reflect := _reflect
	reset()
	var away := _incoming.slide(Vector3.UP).normalized()
	_body.apply_central_impulse((away * 1.5 + Vector3.UP) * strength * _body.total_mass)
	if reflect.is_valid():
		reflect.call(strength)
