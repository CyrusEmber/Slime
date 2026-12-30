extends "res://scripts/slime_forms/impact_target.gd"

signal threatened

const Kit := preload("res://scripts/pcg/valley_kit.gd")

## Drive the village walk cycle by distance. The household owns the path
## and heading, so only the footwork and vertical motion come from the clip.
class Gait extends Kit.Motion:
	var stride_time := 0.0
	var sweeping := 0.0
	var eating := false
	var working := false
	var speaking := false
	var resting := false
	var seller := false

	func _motion(joint: Joint) -> Transform3D:
		if joint.action == Action.OFFER:
			var lift := 0.0
			if eating:
				lift = 1.45 * _gesture(fposmod(time, 3.1), 0.74, 1.49, 2.05)
			elif speaking or working:
				lift = 0.74 * _gesture(fposmod(time, 1.8), 0.49, 0.75, 1.36)
			var inward := -1.0 if seller else 1.0
			return Transform3D(Basis(Vector3.UP, -inward * lift * 0.38) * Basis(Vector3.RIGHT, -lift), Vector3.ZERO)
		if joint.action == Action.LOOK and resting:
			return Transform3D(Basis(Vector3.RIGHT, 0.37 + 0.035 * sin(time * 1.8)), Vector3.ZERO)
		return super(joint)

	func _walk(action: Action, side: float) -> Transform3D:
		var clock := time
		time = stride_time
		var pose := super(action, side)
		time = clock
		if action == Action.WALK:
			pose.origin.z = 0
			pose.basis = Basis(Vector3.UP, sweeping)
		return pose


var ai := preload("res://scripts/ai/utility_selector.gd").new()
var lod := preload("res://scripts/ai/actor_lod.gd").new()
var sign := preload("res://scripts/ui/overhead_text.gd").new()
var visual := Node3D.new()
var gait := Gait.new()
var sleeping_pose := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(-1.82, 0.74, 0.27))


func setup(library: RefCounted, seller := false, scheduler: Node = null) -> void:
	preload("res://scripts/activity/runtime.gd").attach_actor(
			self, lod, ["croft", seller, position], &"resident")
	collision_layer = PhysicsLayers.TARGET
	collision_mask = PhysicsLayers.NONE
	monitoring = false
	var box := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.28
	shape.height = 1.6
	box.shape = shape
	box.position.y = 0.8
	add_child(box)
	add_solid(box, 4.0, &"wood")
	add_child(visual)
	if scheduler:
		scheduler.queue_actor(self, _mount.bind(library, seller))
	else:
		_mount(library, seller)
	add_child(sign)
	sign.position.y = 1.91
	sign.font_size = 46
	sign.outline_size = 10
	sign.pixel_size = 0.0034
	sign.modulate = Kit.EMBER


func _mount(library: RefCounted, seller: bool) -> void:
	var kit := Kit.new()
	kit.motion = gait
	gait.seller = seller
	if seller:
		kit._figure(Vector3.ZERO, 0, Kit.GOLD, Kit.Pose.SHOP, 0.97, true)
	else:
		kit._figure(Vector3.ZERO, 0, Kit.WINE, Kit.Pose.HOUSEHOLDER)
	kit.finish(visual, library)
	add_to_group(&"surface_walkers")


func surface_contacts(field: Node) -> void:
	for joint in gait.joints:
		if joint.action == Kit.Motion.Action.BOOT:
			field.boot(visual.global_transform * joint.pose)


func water_hit(amount: int, direction: Vector3) -> void:
	impact_hit(amount, direction)


func impact_hit(_amount: float, _direction: Vector3) -> void:
	threatened.emit()


func animate(delta: float, before: Vector3, asleep: bool, sweep: float) -> void:
	walk_velocity = (global_position - before) / delta
	var travel := walk_velocity.length() * delta
	if travel > 0.0:
		gait.stride_time = 2 * gait.STEP_TIME + fposmod(gait.stride_time + travel * gait.STEP_TIME / gait.STRIDE, 2 * gait.STEP_TIME)
	else:
		gait.stride_time = 0.0
	# Sleeping changes collisions even when the visual is outside the view.
	pose_hurtbox(asleep, sleeping_pose)
	set_solid(not asleep)
	if not lod.pose_due:
		return
	gait.sweeping = sweep
	gait.advance(lod.pose_delta, 0.0)
	if asleep:
		visual.global_transform = get_parent().global_transform * sleeping_pose
		sign.global_position = get_parent().to_global(sleeping_pose * Vector3(0, 1.44, 0.38))
	else:
		visual.transform = Transform3D.IDENTITY
		sign.position = Vector3.UP * 1.91
