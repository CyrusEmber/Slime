extends "res://scripts/slime_forms/head_contact.gd"

enum Temper { CAUTIOUS, SLEEPY, PLAYFUL }

const Companion := preload("res://scripts/slime_forms/companion.gd")
const Mood := Companion.Mood
const NAP_SECONDS := [10.0, 12.0, 8.0]

var temper: Temper
var catches := 0
var asking := false
var asleep := false
var quiet := 0.0
var nap := 0.0
var waking := false
var wake_time := 0.0
var brace := 0.0
var reach := 0.0
var stretch := 0.82
var mood := Mood.COZY
var _toss := false
var _gap := 0.0
var _hops := 0
var _wait := 0.0
var _joy := 0.0
var _motion := Vector3.ZERO


func _init(index: int) -> void:
	temper = [Temper.CAUTIOUS, Temper.SLEEPY, Temper.PLAYFUL][index % 3]


func play(body: Node3D, head: Vector3, radius: float, mass: float, delta: float) -> void:
	var charge: float = body.rider_charge()
	var cautious := temper == Temper.CAUTIOUS
	var sleepy := temper == Temper.SLEEPY
	var speed: Vector3 = body.body_velocity()
	var lateral_speed := speed.slide(Vector3.UP).length()
	# Filter the soft body oscillations after landing and breathing.
	_motion = _motion.lerp(speed, 1.0 - exp(-delta * 7.0))
	var still := _motion.slide(Vector3.UP).length() < 0.18 and absf(_motion.y) < 0.5
	brace = move_toward(brace, minf(charge * 3.0, 1.0), delta * 7.0)
	reach = smoothstep(0.18 if cautious else 0.32, 0.92, lean)
	grip_scale = (1.22 if cautious else 1.0) + reach * 0.18
	if charge > 0.0 or lean > 0.4 or lateral_speed > 0.65:
		asking = false
	if asking and supported and still and _hops < 2 and _wait <= 0.0:
		hop_speed = 1.52 if _hops == 0 else 1.25
		_hops += 1
		_wait = 0.14
	var grounded := supported
	step(body, head, radius, mass, delta)
	_joy = maxf(0.0, _joy - delta)
	if player_push:
		_toss = true
		asking = false
	if not supported:
		_gap = maxf(_gap, feet.y - head.y)
	# A rising crown can touch the rider repeatedly during one push.
	elif not grounded and not player_push:
		if _toss and _gap > 0.06 and not asleep:
			catches += 1
			_joy = 0.58
			if catches >= [3, 4, 2][temper]:
				asking = true
				_hops = 0
				_wait = 0.22
		_toss = false
		_gap = 0.0
	elif asking:
		_wait -= delta
		if _hops == 2 and _wait < -1.05:
			asking = false
	# Settling requires quiet, staying asleep only requires a gentle ride.
	var startled := _motion.slide(Vector3.UP).length() > 1.55 or slipped
	startled = startled or (_gap > 0.25 if sleepy else (charge > 0.0 or player_push))
	if startled or (waking and (not supported or charge > 0.0)):
		asleep = false
		waking = false
		wake_time = 0.0
		nap = 0.0
		quiet = 0.0
	elif waking:
		wake_time += delta
	elif asleep:
		nap += delta
		if nap >= NAP_SECONDS[temper] and supported and charge == 0.0 and not player_push:
			asleep = false
			waking = true
			quiet = 0.0
	elif still and supported and not asking and charge == 0.0 and _joy <= 0.0:
		quiet += delta
		if quiet >= [1.85, 1.15, 2.25][temper]:
			asleep = true
			catches = 0
	else:
		quiet = 0.0
	_pose()


func _pose() -> void:
	stretch = 0.82 - 0.24 * impact
	mood = Mood.COZY
	if asleep:
		stretch = Companion.sleep_stretch(nap)
		mood = Mood.ASLEEP
	elif waking:
		stretch = Companion.wake_stretch(nap, wake_time)
		mood = Companion.wake_mood(wake_time)
	elif not supported:
		stretch = 1.06
		mood = Mood.HAPPY if asking or (_toss and temper == Temper.PLAYFUL and not slipped) else Mood.SURPRISED
	elif reach > 0.0:
		stretch += 0.28 * reach
		mood = Mood.SURPRISED
	elif brace > 0.0:
		stretch -= brace * (0.31 if temper == Temper.CAUTIOUS else 0.22)
	elif asking:
		mood = Mood.HAPPY if _hops < 2 or _wait > 0.0 else Mood.CURIOUS
		if _hops < 2:
			stretch -= 0.19 * (1.0 - smoothstep(0.0, 0.14, _wait))
	elif impact > 0.55:
		mood = Mood.SQUISHED
	elif _joy > 0.0:
		mood = Mood.HAPPY
	else:
		stretch -= 0.03 * smoothstep(0.5, 1.8, quiet)
