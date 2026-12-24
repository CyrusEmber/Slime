extends RefCounted

## Batches keep instance identities only while those objects stay in the body.
const MIN_TRAVEL_SPEED := 0.45
const FULL_CONTACT_SPEED := 0.45
const MAX_TURN_RAD_PER_SECOND := TAU

var progress := 0.0
var recipe := ""
var message := ""
var _bag: Node3D
var _recipes: Array
var _batches: Array[Dictionary] = []
var _remaining := 0.0
var _dirty := true


func setup(bag: Node3D, recipes: Dictionary) -> void:
	_bag = bag
	_recipes = recipes.values()
	_recipes.sort_custom(func(a, b): return a.priority > b.priority)
	bag.inventory_changed.connect(_discard_missing)
	bag.player.form_changed.connect(_changed_form)


func _changed_form(_id: String, _body: Node3D) -> void:
	for batch in _batches:
		batch.heading = Vector2.ZERO


func _clear(batch: Dictionary) -> void:
	for item in batch.inputs:
		if is_instance_valid(item) and item.shape != "blob":
			item.crush = 0.0


func _discard_missing(_summary: Dictionary) -> void:
	_dirty = true
	for i in range(_batches.size() - 1, -1, -1):
		var batch := _batches[i]
		if not _bag.owns_items(batch.inputs + batch.tools):
			_clear(batch)
			_batches.remove_at(i)
	if _batches.is_empty():
		progress = 0.0
		recipe = ""


func _match() -> void:
	_dirty = false
	var next: Array[Dictionary] = []
	var used := []
	for rule: Dictionary in _recipes:
		while used.size() < _bag.carried.size():
			var inputs: Array = _bag.select_items(rule.inputs, used)
			if inputs.is_empty():
				break
			var tools: Array = _bag.select_items(rule.tools, used)
			if not rule.tools.is_empty() and tools.is_empty():
				break
			var chosen := {"rule": rule, "inputs": inputs, "tools": tools,
					"work": 0.0, "heading": Vector2.ZERO}
			for old in _batches:
				if old.rule.id == rule.id and old.inputs == inputs and old.tools == tools:
					chosen = old
					break
			next.append(chosen)
			used.append_array(inputs)
			used.append_array(tools)
	for old in _batches:
		if old not in next:
			_clear(old)
	_batches = next


func _roll(body: Node3D, velocity: Vector3, delta: float) -> float:
	var points: PackedVector3Array = body.body_surface_points(false)
	var previous: PackedVector3Array = body.body_surface_points(true)
	if previous.size() != points.size():
		return 0.0
	var spin := Vector3.ZERO
	var inertia := 0.0
	var center: Vector3 = body.body_center()
	for i in range(0, points.size(), 4):
		var arm := points[i] - center
		spin += arm.cross(points[i] - previous[i] - velocity * delta)
		inertia += arm.length_squared()
	return 1.5 * spin.length() / maxf(0.001, inertia)


func _proximity(a: RigidBody3D, b: RigidBody3D) -> float:
	var distance: float = a.motion.position.distance_to(b.motion.position)
	return minf(1.0, (a.radius + b.radius) / maxf(0.001, distance))


func _relative(a: RigidBody3D, b: RigidBody3D) -> float:
	var speed: float = a.motion.velocity.distance_to(b.motion.velocity)
	return minf(1.0, speed / FULL_CONTACT_SPEED) * _proximity(a, b)


func _grind_work(batch: Dictionary, travel: float, roll: float, delta: float) -> float:
	# Cargo can slide inside the rolling body. Count only the strongest pair per step.
	var work := 0.0
	for tool in batch.tools:
		for item in batch.inputs:
			var speed: float = tool.motion.velocity.distance_to(item.motion.velocity)
			var limit := travel * minf(1.0, speed / FULL_CONTACT_SPEED)
			var stroke := roll * 0.55 + speed * delta
			work = maxf(work, minf(limit, stroke) * _proximity(tool, item))
	return work


func _turn(batch: Dictionary, travel: Vector2, delta: float) -> float:
	var previous: Vector2 = batch.heading
	batch.heading = travel.normalized() if travel.length() > MIN_TRAVEL_SPEED else Vector2.ZERO
	if previous.is_zero_approx() or batch.heading.is_zero_approx():
		return 0.0
	return minf(absf(previous.angle_to(batch.heading)), MAX_TURN_RAD_PER_SECOND * delta)


func step(delta: float) -> void:
	_remaining = maxf(0.0, _remaining - delta)
	if _remaining <= 0.0:
		message = ""
	if _bag.carried.is_empty() or _bag.player.form_id != "water":
		return
	if _dirty:
		_match()
	if _batches.is_empty():
		return
	var body: Node3D = _bag.player.body
	var velocity: Vector3 = body.body_velocity()
	var travel := Vector2(velocity.x, velocity.z)
	var speed := travel.length()
	var roll := 0.0
	if speed > MIN_TRAVEL_SPEED:
		roll = _roll(body, velocity, delta)
	var ready := []
	for batch in _batches:
		var rule: Dictionary = batch.rule
		if rule.medium != _bag.player.form_id:
			continue
		match rule.process:
			"soak":
				batch.work += delta
			"grind":
				if roll > 0.0 and body.body_is_grounded():
					batch.work += _grind_work(batch, speed * delta, roll, delta)
			"mix":
				var turn := _turn(batch, travel, delta)
				var movement := _relative(batch.inputs[0], batch.inputs.back())
				batch.work += (turn + roll * 0.25) * movement
		var fraction := minf(1.0, batch.work / rule.required_work)
		if rule.process == "grind":
			for item in batch.inputs:
				item.crush_color = Color(_bag.settings.types[rule.output].color)
				item.crush = fraction
		if is_same(batch, _batches.front()):
			recipe = rule.output
			progress = fraction
			if _remaining <= 0.0:
				message = "%s   ·   %s   %d%%" % [tr(rule.process.capitalize()),
						tr(_bag.item_label(recipe)), int(100 * progress)]
		if fraction >= 1.0:
			ready.append(batch)
	# Conversions emit inventory_changed synchronously. Never match a new product this tick.
	for batch in ready:
		if _bag.transform_cargo(batch.inputs, batch.rule.output, batch.tools):
			message = tr(_bag.item_label(batch.rule.output)) + tr("   ·   Ready")
		else:
			message = "Not enough space   ·   Ingredients kept"
			_clear(batch)
			_batches.erase(batch)
			_dirty = true
			progress = 0.0
			recipe = ""
		_remaining = 1.5
