extends RefCounted

## World-space feet of a rider. Positive normal impulses only: the head can
## push a child up but cannot pull it back down or sideways through the air.
const GRAVITY := 9.81
const GRIP := 3.0

var feet: Vector3
var velocity := Vector3.ZERO
var supported := true
var slipped := false
var impact := 0.0
var lean := 0.0
var load_n := 0.0
var grip_scale := 1.0
var hop_speed := 0.0
var player_push := false
var _last_head: Vector3
var _compression := 0.0
var _launching := false


func land(head: Vector3, incoming: Vector3) -> void:
	feet = head
	_last_head = head
	velocity = incoming.slide(Vector3.UP)
	_compression = clampf(-incoming.y, 0.0, 3.0)
	impact = 1.0


func step(body: Node3D, head: Vector3, radius: float, mass: float, delta: float) -> void:
	var surface := (head - _last_head) / delta
	_last_head = head
	var before := velocity
	velocity.y -= GRAVITY * delta
	impact = maxf(0.0, impact - delta * 6.0)
	load_n = 0.0
	player_push = false
	var lateral := (feet - head).slide(Vector3.UP)
	var travel := surface.slide(Vector3.UP)
	var offset := lateral + velocity.slide(Vector3.UP) * delta
	var grip_radius := clampf(body.body_extent(Vector3.UP) * 0.52, 0.16, 0.32)
	lean = clampf(offset.length() / grip_radius, 0.0, 1.0)
	if slipped or offset.length() >= grip_radius:
		if not slipped:
			# Roll off the rounded flank with enough relative speed to clear it.
			var away := offset.normalized()
			var outward := (velocity - travel).dot(away)
			velocity += away * maxf(0.0, 1.45 - outward)
		slipped = true
		supported = false
		feet += velocity * delta
		return
	var top := head.y - offset.length_squared() * 0.85
	# A resting gel can squish over small surface ripples. Only detach
	# across an actual gap or after a push from the rising surface.
	if (not supported or _launching) and feet.y + velocity.y * delta > top + 0.002:
		supported = false
		feet += velocity * delta
		return
	if not supported:
		impact = clampf((surface.y - velocity.y) / 3.0, 0.0, 1.0)
		_launching = false
	supported = true
	# Grip corrects small shifts, but cannot instantly match a dash.
	var grip := (travel - offset * 9.0 - velocity.slide(Vector3.UP)).limit_length(GRIP * grip_scale * delta)
	velocity += grip
	velocity.y = 0.0
	if body.rider_push_active() and surface.y > 1.55:
		player_push = true
		velocity.y = clampf(surface.y * 1.12, 2.85, 4.0)
		_launching = true
	elif hop_speed > 0.0:
		velocity.y = hop_speed
		_launching = true
	elif _launching:
		_launching = false
	hop_speed = 0.0
	feet += velocity * delta
	feet.y = top
	# The gel takes the impact over several ticks instead of dumping the
	# entire landing impulse into one small patch in a single solver step.
	_compression += maxf(0.0, velocity.y - before.y + GRAVITY * delta)
	var transfer := _compression if _launching else minf(_compression, delta * 30.0)
	_compression -= transfer
	load_n = mass * transfer / delta
	var force := -grip * (mass / delta) + Vector3.DOWN * load_n
	body.support_rider(feet, radius, force)
