@tool
extends Node3D

## The owner samples the visitor once per physics step. It arbitrates holds and
## dispatches damage, pickups and heat to the world owning these contacts.
var site: Dictionary
var model: Node3D
var action: String
var elapsed := 0.0
var phase := 0.0
var speed := 0.0
var pending := Vector3.INF
var victim := ""
var _origin := Vector3.ZERO
var _age := 0.0
var _stride := 1.0
var _weight := 0.0
var _flight := 0.0
var _armed := true
var _fall_speed := 0.0


func setup(record: Dictionary, mesh: Node3D, recipe: Dictionary) -> void:
	site = record
	model = mesh
	transform = site.transform
	add_child(model)
	_stride = recipe.get("stride", 1.0)
	_change(recipe.actions[0])
	_pose(0.0)


func _change(next: String) -> void:
	_origin = position
	action = next
	elapsed = 0.0


func interrupt() -> void:
	get_parent().release(site.key)
	pending = Vector3.INF
	victim = ""
	_armed = false
	if action not in ["fall", "dark"]:
		_change("recover")


func water_hit(a: Vector3, b: Vector3, radius: float) -> bool:
	if site.species != "spark_spirit" or action in ["dark", "fall"]:
		return false
	if Geometry3D.get_closest_point_to_segment(position, a, b).distance_to(position) > radius + 0.17:
		return false
	interrupt()
	_fall_speed = 0.0
	_change("fall")
	_pose(0.0)
	return true


func advance(delta: float, frame: Dictionary) -> void:
	var before := position
	elapsed += delta
	_age += delta
	var visitor: Vector3 = frame.get("position", Vector3.INF)
	var distance := position.distance_to(visitor)
	if action == "recover":
		var supported: bool = site.layer != "ceiling" or get_parent().supported(site)
		if supported:
			position = position.move_toward(site.transform.origin, delta * 2.0)
			if position.is_equal_approx(site.transform.origin) and elapsed >= 0.35:
				_change({"rock_lizard":"bask", "black_scorpion":"walk",
						"cave_bat":"hang", "spark_spirit":"bob"}[site.species])
	else:
		match site.species:
			"rock_lizard": _lizard(frame, distance)
			"black_scorpion": _scorpion(frame, visitor, distance)
			"cave_bat": _bat(frame, distance, delta)
			"spark_spirit": _spark(frame, visitor, distance, delta)
	var travel := position - before
	var flat := Vector2(travel.x, travel.z)
	speed = flat.length() / delta
	phase = fmod(phase + TAU * flat.length() / _stride, TAU)
	if speed > 0.01:
		rotation.y = rotate_toward(rotation.y, atan2(flat.x, flat.y), 15.0 * delta)
	elif pending.is_finite():
		var aim := pending - position
		rotation.y = rotate_toward(rotation.y, atan2(aim.x, aim.z), 8.0 * delta)
	_weight = move_toward(_weight, minf(speed / 0.45, 1.0), 9.0 * delta)
	_pose(delta)


func _lizard(frame: Dictionary, distance: float) -> void:
	var start: Vector3 = site.ground
	var end: Vector3 = site.target
	var danger: bool = frame.get("form") == "water" and distance < 3.6
	match action:
		"bask", "taste":
			if danger:
				_change("scurry")
			elif elapsed >= (1.35 if action == "bask" else 0.32):
				_change("taste" if action == "bask" else "bask")
		"scurry":
			position = start.lerp(end, 0.5 * minf(elapsed / 0.32, 1.0))
			if elapsed >= 0.32:
				_change("scale")
		"scale":
			var t := minf(1, elapsed / 0.39)
			position = _origin.lerp(end, t) + Vector3.UP * 0.16 * sin(t * PI)
			if t >= 1.0:
				_change("slip")
		"slip":
			position.y = end.y - smoothstep(0.0, 0.28, elapsed) * 0.34
			if not danger and elapsed > 1.2:
				_change("recover")


func _scorpion(frame: Dictionary, visitor: Vector3, distance: float) -> void:
	var id := str(frame.get("id", ""))
	if distance > 1.65:
		_armed = true
	match action:
		"walk":
			position = site.ground + Vector3.RIGHT * sin(elapsed * 2.2) * 0.16
			if _armed and distance < 1.25 and id != "":
				victim = id
				pending = visitor
				_armed = false
				_change("threaten")
		"threaten", "clamp":
			var present := victim == id and visitor.distance_to(pending) < 0.44 \
					and bool(frame.get("grounded", true))
			if action == "threaten" and elapsed >= 0.46:
				if present and distance < 0.79:
					get_parent().hold(site.key, victim)
				_change("clamp")
			elif action == "clamp":
				if not present:
					get_parent().release(site.key)
				if elapsed >= 0.24:
					_change("sting")
		"sting":
			var t := minf(1.0, elapsed / 0.16)
			position = _origin.lerp(pending, t * 0.65)
			if t == 1.0:
				get_parent().release(site.key)
				if victim == id and visitor.distance_to(pending) < 0.44 and frame.get("grounded", true):
					get_parent().contact.emit(site.key, "sting", victim, pending)
				pending = Vector3.INF
				victim = ""
				_change("burrow")
		"burrow":
			position.y = _origin.y - 0.38 * smoothstep(0.0, 0.34, elapsed)
			if elapsed > 0.55:
				_change("recover")


func _bat(frame: Dictionary, distance: float, delta: float) -> void:
	var danger: bool = distance < 4.0 and (frame.get("impact", false) or frame.get("form") == "fire")
	var roof: Vector3 = site.transform.origin
	var safe: bool = get_parent().supported(site)
	var center := roof + Vector3.DOWN * 1.52
	match action:
		"hang":
			if not safe or danger:
				_change("unfold")
		"unfold":
			if elapsed > 0.23:
				_change("launch")
		"launch":
			position = _origin.lerp(center + Vector3.RIGHT * 0.72, smoothstep(0.0, 0.48, elapsed))
			if elapsed >= 0.48:
				_flight = 0.0
				_change("circle")
		"circle":
			_flight += delta * 4.0
			position = center + Vector3(cos(_flight), 0.18 * sin(_flight * 2.0), sin(_flight)) * 0.72
			if elapsed > 0.8 and safe and not danger:
				_change("skim")
		"skim":
			var t := minf(1.0, elapsed / 0.64)
			position = _origin.lerp(center, t) + Vector3.DOWN * sin(PI * t) * 0.69
			if t == 1.0:
				_change("reattach")
		"reattach":
			if not safe or danger:
				_change("launch")
			else:
				position = _origin.lerp(roof, smoothstep(0.0, 0.49, elapsed))
				if elapsed >= 0.49:
					_change("hang")


func _spark(frame: Dictionary, visitor: Vector3, distance: float, delta: float) -> void:
	var home: Vector3 = site.transform.origin
	var attracted: bool = frame.get("form") == "fire" and distance <= 5.0
	var fuel: Vector3 = frame.get("fuel", Vector3.INF)
	match action:
		"bob", "orbit":
			if action == "bob":
				position = home + Vector3.UP * sin(elapsed * 4.0) * 0.13
				if elapsed >= 0.68:
					_change("orbit")
			else:
				var radius := 0.68 * smoothstep(0.0, 0.48, elapsed)
				position = home + Vector3(cos(elapsed * 2), 0.19 * sin(elapsed * 4), sin(elapsed * 2)) * radius
			if not attracted and not fuel.is_finite():
				_armed = true
			elif _armed and (attracted or position.distance_to(fuel) < 4.5):
				_armed = false
				pending = visitor if attracted else fuel
				victim = str(frame.get("id", "")) if attracted else ""
				_change("gather")
		"gather":
			position = _origin + Vector3.UP * smoothstep(0.0, 0.4, elapsed) * 0.32
			if elapsed >= 0.4:
				_change("dive")
		"dive":
			var t := minf(1.0, elapsed / 0.6)
			position = _origin.lerp(pending, t * t)
			if t >= 1.0:
				if victim.is_empty():
					get_parent().ignite(site.key, pending)
				elif victim == str(frame.get("id", "")) and visitor.distance_to(pending) < 0.52:
					get_parent().contact.emit(site.key, "spark", victim, pending)
				pending = Vector3.INF
				victim = ""
				_change("rebound")
		"rebound", "rekindle":
			position = _origin.lerp(home, smoothstep(0.0, 0.54, elapsed))
			if elapsed >= 0.54:
				_change("bob")
		"fall":
			_fall_speed += delta * 9.8
			position.y -= _fall_speed * delta
			var floor_y: float = get_parent().ground_height(position) + 0.14
			if position.y <= floor_y:
				position.y = floor_y
				_change("dark")
		"dark":
			if elapsed >= 0.8 and get_parent().at_heat(position):
				_change("rekindle")


func _pose(delta: float) -> void:
	_render_motion(delta, action, elapsed, phase, _age, _weight)


func present(motion: String, seconds: float, moving: bool, delta: float) -> void:
	_render_motion(delta, motion, fmod(seconds, 1.5), seconds * TAU, seconds, float(moving))


func _render_motion(delta: float, motion: String, seconds: float, cycle: float,
		age: float, weight: float) -> void:
	match site.species:
		"rock_lizard", "black_scorpion":
			var lizard: bool = site.species == "rock_lizard"
			for i in 4 if lizard else 8:
				var leg := model.get_node("Leg%d" % i) as Node3D
				var step := cycle + PI * ((i + (i >> 1)) % 2)
				leg.rotation.x = cos(step) * weight * 0.48
				leg.rotation.z = maxf(0.0, sin(step)) * weight * (0.29 if i % 2 else -0.29)
			if lizard:
				model.get_node("Tongue").visible = motion == "taste"
				model.get_node("Tail").rotation.y = sin(cycle - 0.65) * weight * 0.43
				model.rotation.x = -0.32 * sin(PI * seconds / 0.39) if motion == "scale" else 0.0
			else:
				var tail := model.get_node("Tail") as Node3D
				var angle := 1.18 if motion == "sting" else 0.26 if motion in ["threaten", "clamp"] else -0.74
				tail.rotation.x = move_toward(tail.rotation.x, angle, delta * 9.0)
				for s in [-1, 1]:
					var claw := model.get_node("Claw%d" % s) as Node3D
					claw.rotation.y = s * (-0.68 if motion == "clamp" else 0.12)
		"cave_bat":
			var flying := motion in ["launch", "circle", "skim", "reattach", "recover"]
			model.rotation.x = move_toward(model.rotation.x, -PI / 2 if flying else 0.0, delta * 7.0)
			for s in [-1, 1]:
				var wing := model.get_node("Wing%d" % s) as Node3D
				var angle := 1.52 if motion == "hang" else 0.68 * sin(age * 28.0) if flying else 0.0
				wing.rotation.y = s * (angle if delta == 0 else move_toward(wing.rotation.y * s, angle, delta * 16.0))
		"spark_spirit":
			var lit := motion not in ["fall", "dark"]
			model.get_node("Flame").visible = lit
			model.get_node("Trail").visible = lit
			model.get_node("Trail").rotation.z = age * 4.0
			model.get_node("Flame").scale = Vector3.ONE * (1.35 if motion == "gather" else 1.0)
