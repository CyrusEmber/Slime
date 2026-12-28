@tool
extends RefCounted

## The winning behavior advances its own clock. The owner checks the proposed
## displacement against the world before moving or resolving contact.
enum Phase { IDLE, PREPARE, ACTIVE, RECOVER }

var action: StringName
var phase := Phase.IDLE
var elapsed := 0.0
var heading := 0.0
var speed := 0.0
var turn_speed := 0.0
var _duration := 0.0


func begin(id: StringName, preparation: float, facing: float) -> void:
	action = id
	phase = Phase.PREPARE if preparation > 0.0 else Phase.ACTIVE
	elapsed = 0.0
	_duration = preparation
	heading = facing
	speed = 0.0
	turn_speed = 0.0


func recover(seconds: float) -> void:
	phase = Phase.RECOVER
	elapsed = 0.0
	_duration = seconds


func cancel() -> void:
	action = &""
	phase = Phase.IDLE
	speed = 0.0
	turn_speed = 0.0
	elapsed = 0.0


func advance(delta: float) -> void:
	if phase == Phase.IDLE:
		return
	elapsed += delta
	if phase == Phase.PREPARE and elapsed >= _duration:
		elapsed -= _duration
		phase = Phase.ACTIVE
	elif phase == Phase.RECOVER and elapsed >= _duration:
		cancel()


func progress() -> float:
	return clampf(elapsed / _duration, 0.0, 1.0) if _duration > 0.0 else 1.0


## Only the winning behavior requests travel. A stop keeps the braking clock
## alive until the feet settle. Urgent movement skips the wind-up.
func travel(id: StringName, moving: bool, preparation: float, delta: float) -> float:
	if moving:
		if action != id or phase in [Phase.IDLE, Phase.RECOVER]:
			begin(id, preparation, heading)
	elif phase in [Phase.PREPARE, Phase.ACTIVE]:
		recover(0.18)
	advance(delta)
	if phase == Phase.PREPARE:
		return smoothstep(0.0, 1.0, progress())
	return 1.0 if phase == Phase.ACTIVE else 0.0


func resident_drive(intent: StringName, moving: bool, delta: float) -> float:
	return travel(intent, moving, 0.0 if intent == &"report" else 0.14, delta)


func resident_stride(intent: StringName, distance: float, drive: float, alignment: float, delta: float) -> float:
	var pace := 2.5 if intent == &"report" else 1.38
	return stride(distance, pace * drive * maxf(0, alignment), 8.0, delta)


## Distance budget for both curved steering and actors with native steering.
func stride(distance: float, pace: float, acceleration: float, delta: float) -> float:
	var stopping_speed := sqrt(2.0 * acceleration * distance)
	speed = move_toward(speed, minf(pace, stopping_speed), acceleration * delta)
	return minf(distance, speed * delta)


func steer(offset: Vector3, pace: float, acceleration: float, turn_rate: float,
		delta: float, turn_ramp := 0.0) -> Vector3:
	var distance := Vector2(offset.x, offset.z).length()
	if distance > 0.0001:
		var bearing := atan2(offset.x, offset.z)
		# Brake into a sharp corner. Fast bodies turn more widely than planted feet.
		var limit := turn_rate / (1.0 + 0.25 * speed)
		if turn_ramp > 0.0:
			var error := angle_difference(heading, bearing)
			var rate := turn_rate / turn_ramp
			# Leave enough angle to brake. Preserve angular momentum across retargets.
			var wanted := signf(error) * minf(limit, sqrt(2.0 * rate * absf(error)))
			turn_speed = move_toward(turn_speed, wanted, rate * delta)
			var turn := turn_speed * delta
			if turn * error >= 0.0 and absf(turn) >= absf(error):
				turn_speed = 0.0
				heading += error
			else:
				heading += turn
		else:
			heading = rotate_toward(heading, bearing, limit * delta)
		pace *= maxf(0.0, cos(bearing - heading))
	return Vector3(sin(heading), 0.0, cos(heading)) * stride(distance, pace, acceleration, delta)
