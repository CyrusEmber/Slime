extends RefCounted

## One material and furniture pool per site. No scene nodes in the recipe.
const House := preload("res://scripts/pcg/settlement_house.gd")
const Room := House.Room
var pool: Room.Furniture
var models: Array[House] = []
var samples: Array[Dictionary] = []


func library() -> Room.Furniture:
	if not pool:
		pool = Room.Furniture.new()
		if not pool.load_config() or not House.load_parts():
			push_error("Cannot load the settlement building kit")
			pool = null
	return pool


func shell(frame: Transform3D, role: String) -> House:
	if not library():
		return null
	var model := House.new()
	model.id = role + "_" + str(models.size())
	model.style = role
	model._rng.seed = hash([role, frame.origin, "joinery"])
	model.pose = frame
	# Bake non-uniform gate and landmark scales before chart projection
	# and contact extraction. Keep each collision body in rigid metres.
	var scale := frame.basis.get_scale()
	if not scale.is_equal_approx(Vector3.ONE):
		model.unit_scale = scale
		model.pose = frame.orthonormalized()
	models.append(model)
	return model


func build(frame: Transform3D, role: String, seed_value: int, size: Vector3, tint: Color,
		party := -1) -> House:
	var model := shell(frame, role)
	var detail := hash([seed_value, role, frame.origin, "settlement"])
	var plan := Room.new()
	plan.pose = frame
	if not plan.furnish(pool, detail, role, size):
		push_error("Cannot furnish %s at %s, seed=%d" % [role, frame.origin, seed_value])
		return null
	model.assemble(plan, model.id, detail, tint, party)
	for item in plan.furniture:
		var sample: Dictionary = item.duplicate()
		sample.lot = model.id
		sample.transform = frame * item.transform
		sample.box = frame * item.box
		samples.append(sample)
	return model


func attach(host: Node3D) -> void:
	if models.is_empty():
		return
	var layer := Node3D.new()
	layer.name = "Buildings"
	host.add_child(layer)
	var glass := House.glazing()
	for model in models:
		model.attach(layer, pool.materials, glass)
	if not samples.is_empty():
		pool.attach(layer, samples)


func solid_chunks() -> Array[PackedVector3Array]:
	var chunks: Array[PackedVector3Array] = []
	for model in models:
		if not model.contacts.is_empty():
			chunks.append(model.pose * model.contacts)
	if not samples.is_empty():
		chunks.append_array(pool.contacts(samples))
	return chunks
