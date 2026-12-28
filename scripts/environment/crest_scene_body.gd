extends RigidBody3D
## Bind source-space colliders, FloatingObject and Controller to a single prefab instance.
const Inputs := preload("res://scripts/environment/crest_source_inputs.gd")
const Floating := preload("res://scripts/environment/crest_floating.gd")
var water: Node
var instance: Array
var root_id: String
var buoyancy: Dictionary
var controller: Dictionary
var control: Dictionary
var player := false
var was_wet := false
var clips_interior := false
var solver := Floating.new()


func _init() -> void:
	collision_layer = PhysicsLayers.SOLID_WORLD


func matches(row: Dictionary, id: String) -> bool:
	return row.get("instance", []) == instance and id == root_id


func configure(row: Dictionary, rows: Array, host: Node) -> void:
	water = host
	name = row.name
	instance = row.get("instance", [])
	root_id = row.transform.id
	global_transform = Inputs.world_pose(row).orthonormalized()
	var settings: Dictionary = row.settings
	mass = settings.m_Mass
	angular_damp_mode = DAMP_MODE_REPLACE
	linear_damp_mode = DAMP_MODE_REPLACE
	angular_damp = settings.get("m_AngularDamping", settings.get("m_AngularDrag", 0.05))
	linear_damp = settings.get("m_LinearDamping", settings.get("m_Drag", 0))
	gravity_scale = float(settings.m_UseGravity)
	if not settings.get("m_ImplicitCom", true):
		center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM
		center_of_mass = Basis.FLIP_Z * Inputs.source_vector(settings.m_CenterOfMass)
	for other in rows:
		if not other.enabled or not other.get("active", true):
			continue
		if not instance.is_empty() and other.get("owner_instance") == instance.back() and other.get("owner_object") == row.game_object.fileID:
			if other["class"] == "FixedControl":
				control = other.settings
			if other["class"] == "PlayerControl":
				player = true
		if other.get("instance", []) != instance or not other.has("transform"):
			continue
		if other.game_object == row.game_object:
			if other["class"] == "FloatingObject":
				buoyancy = Floating.settings(other.settings)
			if other["class"] == "Controller":
				controller = other.settings
		if other["class"].ends_with("Collider") and not other.settings.m_IsTrigger:
			for pose in [other.transform] + other.get("ancestors", []):
				if pose.id == root_id:
					_collider(other)
					break
	freeze = true


func _collider(row: Dictionary) -> void:
	var shape := CollisionShape3D.new()
	var pose := Inputs.world_pose(row)
	var s: Dictionary = row.settings
	var scale_abs := pose.basis.get_scale().abs()
	pose.origin = pose * (Basis.FLIP_Z * Inputs.source_vector(s.m_Center))
	pose = pose.orthonormalized()
	match row["class"]:
		"BoxCollider":
			var box := BoxShape3D.new()
			box.size = Inputs.source_vector(s.m_Size) * scale_abs
			shape.shape = box
		"SphereCollider":
			var sphere := SphereShape3D.new()
			sphere.radius = s.m_Radius * scale_abs[scale_abs.max_axis_index()]
			shape.shape = sphere
		"CapsuleCollider":
			var axis := int(s.m_Direction)
			var capsule := CapsuleShape3D.new()
			capsule.radius = s.m_Radius * maxf(scale_abs[(axis+1)%3], scale_abs[(axis+2)%3])
			capsule.height = maxf(2.0*capsule.radius, s.m_Height*scale_abs[axis])
			if axis != 1:
				pose.basis *= Basis(Vector3.BACK if axis == 0 else Vector3.RIGHT, PI/2)
			shape.shape = capsule
	add_child(shape)
	shape.global_transform = pose


func _physics_process(_delta: float) -> void:
	if not water.crest_preview.ready or buoyancy.is_empty():
		return
	var pos := global_position
	var axes := global_basis.orthonormalized()
	var main: Dictionary = water.sample(self, Vector2(pos.x, pos.z), buoyancy._ObjectWidth * 0.5, clips_interior)
	if not main.valid:
		return
	freeze = false
	solver.flow_velocity = main.surface_velocity
	var gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity"))
	var wet := false
	if buoyancy._Model == 0:
		var dims := Vector3(buoyancy._ObjectWidth, -2.0 * buoyancy._CenterToBottomOffset, buoyancy._ObjectLength)
		wet = solver.align_body(self, pos, axes, dims, water.contacts, main, gravity, buoyancy)
	else:
		var total := 0.0
		for probe in buoyancy._Probes:
			total += probe._Weight
		for i in buoyancy._Probes.size():
			var probe: Dictionary = buoyancy._Probes[i]
			var arm := axes * (Basis.FLIP_Z * Inputs.source_vector(probe._Position))
			var point := pos + arm
			var result: Dictionary = water.crest_preview.sample_fields(self, Vector2(point.x, point.z),
					buoyancy._ObjectWidth * 0.5, i)
			if result.is_empty() or total <= 0.0:
				continue
			var depth: float = water.contacts.level + result.AnimatedWavesLod.y - point.y
			if depth <= 0:
				continue
			var lift: float = buoyancy._BuoyancyForceStrength * 1000.0 * gravity * depth * probe._Weight / total
			lift = minf(lift, buoyancy._MaximumBuoyancyForce)
			apply_force(Vector3.UP * lift, arm)
			wet = true
		if wet:
			var drag := Floating.drag(axes, linear_velocity - main.surface_velocity, buoyancy._Drag)
			apply_force(drag * mass, Vector3.UP * buoyancy._ForceHeightOffset)
	was_wet = was_wet or wet
	if wet and not controller.is_empty():
		var move := float(control.get("_Move", 0))
		var turn := float(control.get("_Turn", 0))
		if player:
			move = float(Input.is_action_pressed("move_forward")) - float(Input.is_action_pressed("move_back"))
			turn = float(Input.is_action_pressed("move_right")) - float(Input.is_action_pressed("move_left"))
		apply_force(-axes.z * controller._ThrustPower * move * mass, Vector3.UP * controller._ForceHeightOffset)
		var tensor := get_inverse_inertia_tensor()
		if tensor.determinant() != 0:
			apply_torque(tensor.inverse() * (axes.y - axes.z * controller._TurningHeel) * -turn * controller._SteerPower)
