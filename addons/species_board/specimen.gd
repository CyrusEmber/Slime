@tool
extends Node3D

## Simulation uses local targets and records outputs without a live world receiver.
const Snow := preload("res://scripts/biomes/snow/actor.gd")
const Forest := preload("res://scripts/biomes/forest/actor.gd")
const Wetland := preload("res://scripts/biomes/wetland/encounter.gd")
const Volcano := preload("res://scripts/biomes/volcano/actor.gd")
const Course := preload("res://addons/species_board/course.gd")
var visitor: Node3D
var impulse := 0.0
var tick := 0
const LakeActor := preload("res://scripts/biomes/lake/actor.gd")
const LakeModels := preload("res://assets/models/biomes/lake/creatures.gd")
const Mushroom := preload("res://scripts/biomes/meadow/bounce_mushroom.gd")
const Form := preload("res://scripts/slime_forms/form_data.gd")
const Preset := preload("res://scripts/slime_forms/form_preset.gd")
const Item := preload("res://scripts/slime_forms/item_data.gd")
const Species := preload("res://scripts/world/species_def.gd")
const Cargo := preload("res://scripts/slime_forms/cargo_view.gd")
const People := preload("res://scripts/gen/kingdom_parts.gd")
const Travel := preload("res://scripts/ai/action_motion.gd")
var resident: People
var walk: Travel
var rig: Node3D
var biome: String
var species: String
var lake: LakeActor
var actions: Array = []
var time := 0.0
var radius := 0.5
var stride := 1.0
var bounds := AABB()


func build(item: Resource, region: String, index: int, simulate_motion := false) -> void:
	biome = region
	process_mode = Node.PROCESS_MODE_DISABLED
	if item == People:
		species = "resident"
		rig = Node3D.new()
		resident = People.new()
		resident.populate_people = true
		resident._figure(Vector3.ZERO, 0.0, People.PINE, People.Pose.SMITH)
		People.attach_batches(rig, resident._draw_groups(), null)
		resident.motion.bind(rig)
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		for batch in rig.get_children():
			batch.material_override = material
		walk = Travel.new()
		actions = ["work", "walk"]
	elif item is Item:
		var row: Dictionary = item.to_row()
		row.color = row.get("tint", "#ffffff")
		var mesh := MeshInstance3D.new()
		mesh.mesh = Cargo.pickup_mesh(item.id, row)
		rig = mesh
		species = item.id
	elif item is Form or item is Preset:
		_form(item)
	else:
		species = String(item.body_key())
		var row: Dictionary = item.row()
		var record := {"id": species, "species": species, "transform": Transform3D.IDENTITY}
		if item.kind == "tree":
			_tree(record, index)
		elif simulate_motion:
			_simulation_rig(record, row, index)
		else:
			_creature(record, row, index)
	if not rig:
		return
	var definition := species if species else "form"
	if item is Species:
		definition = String(item.id)
	preload("res://scripts/world/world_object.gd").mount(self, rig,
			{"species": definition, "id": "preview", "variant": index})
	if simulate_motion and rig is Mushroom:
		actions = ["compress"]
	elif not simulate_motion and not actions.is_empty():
		# Step prediction divides travel by delta even on the first frame.
		advance(1.0 / 60, 0)
	var first := true
	for batch: MultiMeshInstance3D in find_children("*", "MultiMeshInstance3D", true, false):
		var multi := batch.multimesh
		for i in multi.instance_count:
			var box := multi.get_instance_transform(i) * multi.mesh.get_aabb()
			bounds = box if first else bounds.merge(box)
			first = false
	for part: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if not part.mesh or not part.is_visible_in_tree():
			continue
		var box := global_transform.affine_inverse() * part.global_transform * part.get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
	position = -bounds.get_center()
	position.y = -bounds.position.y


func _tree(record: Dictionary, index: int) -> void:
	match biome:
		"forest":
			rig = preload("res://assets/models/biomes/forest/tree.gd").new()
			rig.build(species, index, false, {})
		"meadow":
			rig = preload("res://scripts/biomes/meadow/tree.gd").new()
			var trees := preload("res://assets/models/biomes/meadow/trees.gd").new()
			rig.setup(record, trees.build(species, index), false)
		"wetland":
			rig = preload("res://assets/models/biomes/wetland/trees.gd").new()
			rig.grow(species, index)
		"lake":
			var trees := preload("res://assets/models/biomes/lake/trees.gd").new()
			rig = trees.build(record, index, false)
		"snow":
			rig = preload("res://assets/models/biomes/snow/conifer.gd").new(species, index, {})
		"volcano":
			rig = preload("res://assets/models/biomes/volcano/trees.gd").new().build(species, index)


func _creature(record: Dictionary, row: Dictionary, index: int) -> void:
	actions = row.get("actions", []).duplicate()
	radius = row.get("radius", 0.5)
	stride = maxf(row.get("stride", 1.0), 0.01)
	match biome:
		"forest":
			rig = preload("res://assets/models/biomes/forest/pose.gd").new()
			rig.build(species, stride, 0, {})
		"meadow":
			rig = Mushroom.new()
			rig.setup(preload("res://assets/models/biomes/meadow/creatures.gd").mushroom(), false)
			actions = ["breathe", "hop", "hide"]
		"wetland":
			rig = preload("res://assets/models/biomes/wetland/creatures.gd").new()
			rig.build(species, stride, index > 0)
		"lake":
			lake = LakeActor.new(record, index)
			lake.pos = Vector3.ZERO
			rig = LakeModels.new().build(lake)
		"snow":
			rig = preload("res://assets/models/biomes/snow/creature.gd").new(species, row, {})
		"volcano":
			var builder := preload("res://assets/models/biomes/volcano/builder.gd").new()
			rig = preload("res://scripts/biomes/volcano/actor.gd").new()
			rig.setup(record, builder.instantiate(species), row)


func supports_simulation() -> bool:
	return not actions.is_empty()


func _simulation_rig(record: Dictionary, row: Dictionary, index: int) -> void:
	var flat := func(_p, _r = 0.0): return 0.0
	var clear := func(_from, _to): return true
	match biome:
		"forest":
			rig = Forest.new()
			rig.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
			rig.build(species, row, 0, {}, flat)
			rig.collision_layer = 0
			rig.collision_mask = 0
		"wetland":
			record.merge({"water": 0.0, "pile_reason": "", "route": [Vector2.ZERO,
					Vector2(0, 1), Vector2(0, 2), Vector2(1, 2)]})
			rig = Wetland.new()
			rig.setup(record, row, flat, clear)
		"snow":
			rig = Snow.new(species, row, {})
			if species == "snow_wolf":
				visitor = Node3D.new()
				add_child(visitor)
		_:
			record.merge({"key": species, "home": species, "landing": Vector3.BACK * 2.0,
					"surface": 0.0, "depths": [0.0, 0.1, 0.2, 0.3, 0.4, 0.5],
					"ground": Vector3.ZERO, "target": Vector3.BACK, "layer": "ground"})
			_creature(record, row, index)
	actions = ["idle"]


## Isolated terrain callbacks used by the volcanic actor.
func supported(_site: Dictionary) -> bool:
	return true


func ground_height(_at: Vector3) -> float:
	return 0.0


func at_heat(_at: Vector3) -> bool:
	return false


func simulate(dt: float, course: Course, path: int, radius_m: float, index := 0) -> void:
	time += dt
	if resident:
		_worker_step(dt, index)
	elif rig is Mushroom:
		var cap := rig as Mushroom
		var phase := tick % 180
		var clear := phase == 0 or phase == 30
		var bottom := 1.41 if clear else cap.HEIGHT - cap.depth
		impulse = cap.sample(1, bottom, 0, -4.0 if clear else 0.0, 1.0, dt)
	elif rig is Forest:
		rig.step(dt, {})
	elif rig is Wetland:
		rig.advance(dt, {"center": Vector3(10, 0, 10), "hot": false, "ice": false, "retreat": true}, [])
	elif lake:
		lake.step(dt, [], Callable())
		LakeModels.pose(rig, lake, dt)
	elif rig is Volcano:
		rig.advance(dt, {})
	elif rig is Snow:
		var wolf := rig as Snow
		if tick == 0:
			wolf.ground = course.sample
			wolf.query = func(_p, _actor): return {"supported": true, "surface": "snow"}
		var before := wolf.position
		if visitor:
			visitor.position = before + course.direction(path, radius_m) * 5.0
			wolf.track(visitor)
		wolf.advance(dt)
		course.distance += (wolf.position - before).length()
		course.follow(wolf.position)
		position = -wolf.position
	tick += 1


func _worker_step(dt: float, index: int) -> void:
	var gain := walk.resident_drive(&"work", index == 1, dt)
	var travel := walk.resident_stride(&"work", 10.0 if index == 1 else 0.0, gain, 1.0, dt) if gain > 0.0 else 0.0
	resident.motion.workers[0].commit_travel(&"work", travel)
	resident.motion.advance(dt, 0.0)


func advance(dt: float, index: int) -> void:
	if actions.is_empty():
		return
	time += dt
	if resident:
		_worker_step(dt, index)
		return
	var action: String = actions[index]
	var moving := action in ["walk", "dash", "charge", "stalk", "flee", "crawl", "bound",
			"run", "pounce", "leap", "patrol", "scurry", "roll", "hop", "swim", "paddle"]
	var pace := stride if moving else 0.0
	var at := Vector3.BACK * time * pace
	var previous := at - Vector3.BACK * dt * pace
	var ground := func(_p, _r): return 0.0
	match biome:
		"forest":
			rig.advance(dt, previous, at, 0.0, 0.0, action, ground, 0.0)
		"wetland":
			var target := Vector3(0, 0.22, 0.85) if action == "latch" else Vector3.ZERO
			rig.pose(action, fmod(time, 1.5), dt * pace, dt, target)
		"meadow":
			rig.present(action, time)
		"lake":
			lake.present(action, time)
			LakeModels.pose(rig, lake, dt)
		"snow":
			if species == "snowball_spirit":
				rig.ball(action, fmod(time, 0.5), radius, time * 3 if action == "roll" else 0.0)
			else:
				rig.pose(dt, previous, at, 0.0, 0.0, ground, action, time, 0.0)
		"volcano":
			rig.present(action, time, moving, dt)


func _form(item: Resource) -> void:
	var preset: Resource = item.get("preset") if item is Form else item
	if not preset:
		return
	var snapshot: Dictionary = preset.to_row()
	var visual: Dictionary = snapshot.get("visual", {})
	var body: Dictionary = snapshot.body
	radius = body.get("radius_m", 0.5)
	if visual.has("solid"):
		rig = preload("res://scripts/slime_forms/rock_surface.gd").build(visual.solid, radius)
	elif visual.has("armor"):
		rig = preload("res://scripts/slime_forms/stone_armor.gd").build(visual.armor, radius)
		var core := preload("res://scripts/slime_forms/stone_core.gd").new()
		rig.add_child(core)
		core.setup(visual.core, visual.blink, visual.impact, radius)
	else:
		var surface: Dictionary = snapshot.material
		var id: String = item.get("id") if item is Form else "water"
		var gel := MeshInstance3D.new()
		gel.mesh = preload("res://assets/models/slime_soft.obj")
		gel.scale = Vector3.ONE * (radius * 2 / gel.mesh.get_aabb().size.y)
		var material := ShaderMaterial.new()
		material.shader = load("res://assets/shaders/slime_fire.gdshader" if id == "fire" else surface.shader)
		var tint: String = {"primitive": "#dce4e6", "fire": "#e63812"}.get(id, surface.color)
		material.set_shader_parameter("base_color", Color(tint))
		material.set_shader_parameter("roughness", surface.roughness)
		gel.material_override = material
		rig = gel
