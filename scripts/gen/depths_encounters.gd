extends Node3D

## Site origins come from the drain, barrel aisle and breakable cell recipes.
const Figures = preload("res://scripts/gen/depths_figures.gd")
const Brain = preload("res://scripts/ai/island_brain.gd")
const Routine := preload("res://scripts/ai/human_routine.gd")
const TREE = preload("res://scripts/ai/depths.tres")
const Sounds = preload("res://data/GameAudio.tres")
const SILK_DRAG := 40.0
const TRAITS := {
	"rat": {"fear": "water", "prey": "primitive", "speed": 1.45, "reach": 0.78},
	"mud": {"fear": "water", "prey": "stone", "speed": 0.83, "reach": 0.96},
	"spider": {"fear": "fire", "prey": "water", "speed": 1.65, "reach": 1.12},
	"guard": {"fear": "stone", "prey": "fire", "speed": 1.28, "reach": 1.15},
}

var form := ""
var actors: Array[Dictionary] = []
var gates := {}
var cleared := {}
var _sites := {}
var _art := Figures.new()
var _bag: Node3D
var _player: Node3D
var _center: Vector3
var _body_frame := -1
var _ram_speed: float
var _clock := 0.0
var _cooldown := 0.0
var _burn := 0.0
var _silk := StandardMaterial3D.new()
var _crossing := 0.0


func setup(points: Dictionary, depths: Node3D, bag: Node3D, ram_speed: float) -> void:
	_bag = bag
	_player = bag.player
	_ram_speed = ram_speed
	for id in points:
		_sites[id] = depths.to_global(points[id])
		var gate := StaticBody3D.new()
		gate.collision_layer = PhysicsLayers.SOLID_WORLD
		gate.name = id.capitalize()
		add_child(gate)
		gate.global_position = _sites[id]
		gates[id] = gate
		if id == "cellar":
			_web(gate)
		else:
			_bars(gate, id == "drain")
	_player.form_changed.connect(_changed)
	_changed(_player.form_id, _player.body)
	_spawn("rat", "drain", Vector2(-0.74, -1), 0)
	_spawn("rat", "drain", Vector2(0.63, -1.65), 1)
	_spawn("rat", "drain", Vector2(0.4, -0.74), 2)
	_spawn("mud", "drain", Vector2(-0.48, 1.42), 3)
	_spawn("spider", "cellar", Vector2(-0.45, 1.17), 4)
	_spawn("guard", "prison", Vector2(-0.64, -1.34), 5)


func _barrier(gate: StaticBody3D, width: float, bottom: float, top: float) -> void:
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, top - bottom, 0.17)
	collider.shape = box
	collider.position.y = (bottom + top) * 0.5
	gate.add_child(collider)


func _bars(gate: StaticBody3D, drain: bool) -> void:
	var width := 3.3 if drain else 4.52
	var top := 2.36 if drain else 2.08
	var bottom := 0.52 if drain else 0.0
	_barrier(gate, width, bottom, top)
	for i in 13:
		var x := (i / 12.0 - 0.5) * width
		_art.rod(gate, Vector3(x,bottom,0), Vector3(x,top,0), 0.085, Figures.IRON)
	for y in [bottom + 0.08, top * 0.71, top]:
		_art.piece(gate, Vector3.UP*y, Vector3(width,0.13,0.17), Figures.IRON, true)
	for side in [-1, 1]:
		_art.piece(gate, Vector3(side*width/2,top/2,0), Vector3(.19,top,.28), Figures.GOLD, true)
	_art.piece(gate, Vector3.UP*1.15, Vector3(.43,.47,.24), Figures.GOLD, true)
	_art.piece(gate, Vector3(0,1.16,-.13), Vector3(.14,.21,.04), Figures.DARK)


func _web(gate: StaticBody3D) -> void:
	_barrier(gate, 3.18, 0, 2.3)
	var hub := Vector3.UP * 1.09
	for i in 12:
		var angle := i * TAU / 12
		var a := Vector3(1.73*cos(angle), 1.16*sin(angle), 0)
		var b := Vector3(1.73*cos(angle+TAU/12), 1.16*sin(angle+TAU/12), 0)
		_art.rod(gate, hub, hub+a, .033, Figures.BONE)
		for j in range(1, 5):
			var sag := (a+b)*.45*j/5.0 + Vector3.BACK*.07
			_art.rod(gate, hub+a*j/5.0, hub+sag, .021, Figures.BONE)
			_art.rod(gate, hub+sag, hub+b*j/5.0, .021, Figures.BONE)
	_silk.albedo_color = Figures.BONE
	_silk.emission_enabled = true
	_silk.emission = Figures.EYE
	_silk.emission_energy_multiplier = 0
	for strand in gate.get_children():
		if strand is MeshInstance3D:
			strand.material_override = _silk


func _spawn(kind: String, site: String, offset: Vector2, index: int) -> void:
	var actor := Node3D.new()
	actor.set_meta(&"impact_material", {"rat": &"soft", "mud": &"soft", "guard": &"metal"}.get(kind, &"hard"))
	actor.name = kind.capitalize() + str(index)
	add_child(actor)
	actor.global_position = _sites[site] + Vector3(offset.x, 0, offset.y)
	var model := Node3D.new()
	actor.add_child(model)
	var lod := preload("res://scripts/ai/actor_lod.gd").new()
	actor.add_child(lod)
	var brain := Brain.attach(actor, TREE, self)
	var record: Dictionary = TRAITS[kind].duplicate()
	record.merge({"node": actor, "model": model, "kind": kind, "home": actor.global_position,
			"lod": lod, "legs": _art.creature(model, kind), "brain": brain, "phase": float(index),
			"state": "idle", "windup": 0.0, "sees": false, "site": site})
	brain.blackboard.set_var(&"actor", record)
	actors.append(record)


func _changed(id: String, body: Node3D) -> void:
	form = id
	_body_frame = Engine.get_physics_frames()
	_crossing = 0.0
	for actor in actors:
		actor.windup = 0.0
	if id == "stone":
		body.contacted.connect(_impact.bind(body))


func _impact(collider: Object, normal: Vector3, incoming: Vector3, body: Node3D) -> void:
	if body == _player.body and gates.get("prison") == collider and -incoming.dot(normal) >= _ram_speed:
		_finish("prison")


func _finish(site: String) -> void:
	if cleared.has(site):
		return
	cleared[site] = true
	var gate: StaticBody3D = gates[site]
	if site == "prison":
		Sounds.play_at(self, "break_wall", gate.global_position)
	gate.queue_free()
	gates.erase(site)


func _obstacles(delta: float) -> void:
	if gates.has("drain"):
		var p: Vector3 = _center - _sites.drain
		if form != "water" or absf(p.x) > 1.38 or absf(p.z) > 1.35 or p.y < 0 or p.y > 0.8:
			_crossing = 0.0
		elif _crossing != 0 and p.z * _crossing < -0.36:
			_finish("drain")
		elif absf(p.z) > 0.36 and Input.is_action_pressed("crawl"):
			_crossing = signf(p.z)
	if gates.has("cellar"):
		var p: Vector3 = _center - _sites.cellar
		var touching := form == "fire" and absf(p.x) < 1.63 and absf(p.z) < 0.68 and p.y >= 0 and p.y < 2.3
		if touching:
			# The strands absorb the rebound along the web normal. Leave
			# sliding along the silk and vertical motion unaffected.
			var cage := _player.body.get_node("Slime") as SoftBody3D
			var speed: float = _player.body.body_velocity().z
			var absorbed := speed * (1.0 - exp(-SILK_DRAG * delta))
			cage.apply_central_impulse(Vector3.FORWARD * absorbed * cage.total_mass)
		_burn = move_toward(_burn, 1.0 if touching else 0.0, delta * 2.0)
		_silk.emission_energy_multiplier = _burn * 3.0
		if _burn >= 1.0:
			_finish("cellar")


func _physics_process(delta: float) -> void:
	if _body_frame == Engine.get_physics_frames():
		return
	_clock += delta
	_cooldown = maxf(0, _cooldown - delta)
	_center = _player.body.body_center()
	_obstacles(delta)
	for actor in actors:
		var node: Node3D = actor.node
		if not node.can_process():
			continue
		var d := _center - node.global_position
		actor.sees = not cleared.has(actor.site) and absf(d.y) < 1.45 and d.length() < 4.25 and (
				_clear(node.global_position + Vector3.UP*.36, _center))
		var urgent: bool = actor.sees or actor.windup > 0 or actor.get("recoil", 0.0) > 0.0 or actor.state in ["hunt", "flee"]
		var decide: bool = actor.lod.begin(delta, _center, urgent)
		if actor.get("recoil", 0.0) > 0.0:
			var speed: float = actor.recoil
			_move(actor, node.global_position + actor.away * 2.0, speed * delta)
			actor.recoil = maxf(0.0, speed - 10.0 * delta)
		elif decide:
			actor.lod.decide(actor.brain, delta)
		else:
			return_home(actor, delta)
		if not actor.lod.pose_due:
			continue
		var stride := sin(_clock * 12.0 + actor.phase)
		var moving: bool = actor.state in ["hunt","flee","return"]
		actor.model.position.y = absf(stride) * (.055 if moving else .012)
		actor.model.rotation.x = -0.34 if actor.windup > 0 else 0.0
		if actor.state == "rest":
			actor.model.rotation.x = 0.24 + 0.035 * sin(_clock * 1.8)
		elif actor.state == "meal":
			actor.model.rotation.x = 0.13 * (1.0 + sin(_clock * 3.5))
		for i in actor.legs.size():
			actor.legs[i].rotation.x = stride * .32 * (1 if i%2 else -1) if moving else 0.0


func _clear(a: Vector3, b: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(a, b, PhysicsLayers.WORLD, [_player.body.body_rid()])
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _move(actor: Dictionary, goal: Vector3, step: float) -> void:
	var node: Node3D = actor.node
	var at := node.global_position
	goal.y = at.y
	var target: Vector3 = actor.home + (goal - actor.home).limit_length(2.5)
	if actor.site == "drain":
		target.x = clampf(target.x, _sites.drain.x - 1.35, _sites.drain.x + 1.35)
	if at.distance_squared_to(target) < .001:
		return
	node.look_at(target, Vector3.UP, true)
	var next := at.move_toward(target, step)
	var head := at + Vector3.UP * .35
	if _clear(head, next + Vector3.UP*.35 + at.direction_to(target)*.24):
		node.global_position = next


func flee(actor: Dictionary, delta: float) -> void:
	actor.windup = 0.0
	actor.state = "flee"
	var p: Vector3 = actor.node.global_position
	_move(actor, p + (p - _center).normalized()*3, delta * actor.speed * 1.55)


func _repel(strength: float, actor: Dictionary, incoming: Vector3) -> void:
	actor.away = -incoming
	# Bites use reach rather than a weapon sweep. Approximate the facing surface.
	var point: Vector3 = _center - incoming * _player.body.body_extent(-incoming)
	_bag.feedback.report(&"counter", _player.body.get_node("Slime"), actor.node, point, -incoming, strength)
	actor.recoil = 4.0 * strength
	actor.state = "recoil"
	actor.windup = 0.0


func hunt(actor: Dictionary, delta: float) -> void:
	var distance: float = actor.node.global_position.distance_to(_center)
	var advantage: bool = form == actor.prey
	if distance > actor.reach:
		actor.state = "hunt"
		actor.windup = 0.0
		_move(actor, _center, delta * actor.speed * (1.45 if advantage else 1.0))
	elif _cooldown <= 0:
		actor.state = "attack"
		if _bag.guard:
			_bag.guard.face_threat(actor.node.global_position)
		actor.windup += delta
		if actor.windup >= (0.24 if advantage else 0.48):
			var incoming := -_center.direction_to(actor.node.global_position).slide(Vector3.UP).normalized()
			_bag.receive_attack(0.08 if advantage else 0.04, incoming, _repel.bind(actor, incoming))
			_cooldown = 1.4
			actor.windup = 0.0
	else:
		actor.windup = 0.0
		actor.state = "idle"


func return_home(actor: Dictionary, delta: float) -> void:
	actor.windup = 0.0
	actor.state = "return" if actor.node.global_position.distance_to(actor.home) > .04 else "idle"
	if actor.kind == "guard" and actor.state == "idle" and not cleared.has(actor.site):
		actor.state = Routine.duty(_bag.terrain.weather.hour(), 0, 1)
		if actor.state == &"patrol":
			actor.node.rotation.y = sin(_clock * 0.62) * 0.84
	_move(actor, actor.home, delta * actor.speed)
