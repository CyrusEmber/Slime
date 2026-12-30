extends "res://tests/test_phase_one_stone.gd"

const JumpBody := preload("res://tests/jump_body.gd")
const MotionInput := preload("res://scripts/slime/motion_input.gd")
const Handoff := preload("res://scripts/slime_forms/control_transfer.gd")
const Runtime := preload("res://scripts/activity/runtime.gd")
const Objects := preload("res://scripts/world/world_object.gd")
const Player := preload("res://scripts/slime_forms/player.gd")
const ActorLOD := preload("res://scripts/ai/actor_lod.gd")


func _run() -> void:
	_add_box(Vector3.DOWN * 0.5, Vector3(80, 1, 20))
	var island := Node3D.new()
	root.add_child(island)
	var world := Runtime.new()
	world.attach(island)
	var owner := Player.new()
	island.add_child(owner)
	if not owner.setup(["water", "stone"], {}, {}):
		quit(1)
		return
	owner.spawn("water", Vector3(0, 1, -2))
	var player := owner.body.get_node("Slime") as SoftBody3D
	var original: Objects = Objects.lookup(owner.body)
	var other := JumpBody.spawn(island, Vector3(0, 1, 2))
	var actor := other.get_parent() as Node3D
	var logical: Objects = Objects.logical_actor(world.entities, ["companion", 1])
	var scheduler := ActorLOD.new()
	scheduler.attach(actor, logical.query().key)
	if not Runtime.attach_view(logical, actor, scheduler):
		quit(1)
		return
	var stale: Objects = Objects.lookup(actor)
	var handle := logical.entity
	if not stale.release(actor) or not Runtime.attach_view(logical, actor, scheduler):
		quit(1)
		return
	var target: Objects = Objects.lookup(actor)
	var device: MotionInput = player.motion_input
	var companion := MotionInput.new(MotionInput.Source.GOAL)
	other.motion_input = companion
	await _wait_ticks(55)
	var foreign := Runtime.new()
	var remote := Node3D.new()
	root.add_child(remote)
	foreign.attach(remote)
	var guest := Player.new()
	remote.add_child(guest)
	guest.setup(["water", "stone"], {}, {})
	guest.spawn("stone", Vector3(8, 1, 2))
	var stranger: Objects = Objects.lookup(guest.body)
	guest.body.motion_input = MotionInput.new(MotionInput.Source.GOAL)
	var rejected: bool = not Handoff.transfer(world, original, stranger) and not Handoff.transfer(world, original, stale) \
			and not Handoff.transfer(world, target, original) and not Handoff.transfer(world, original, original) \
			and player.motion_input == device and other.motion_input == companion and not guest.body.motion_input.uses_device()
	remote.free()
	print("PASS_reject_stale_binding=", rejected)
	var start: Vector3 = player.body_center()
	var origin: Vector3 = other.body_center()
	var goal := origin + Vector3.LEFT * 8.0
	Input.action_press("move_right")
	for tick in 85:
		companion.follow(other.body_center(), goal)
		await physics_frame
	var independent: bool = player.body_center().x > start.x + 0.5 and other.body_center().x < origin.x - 0.5
	print("PASS_independent_cages=", independent)
	await _wait_ticks(2)
	var stopped := companion.direction == Vector3.ZERO and device.direction == Vector3.RIGHT
	print("PASS_missing_goal_neutral=", stopped)

	var id := other.get_instance_id()
	var before: Vector3 = other.body_center()
	companion.follow(before, goal)
	var acquired := Handoff.transfer(world, original, target) and not Handoff.transfer(world, original, target)
	companion.follow(before, goal)
	var released_input: MotionInput = player.motion_input
	acquired = acquired and released_input.direction == Vector3.ZERO and other.motion_input == device
	for tick in 90:
		released_input.follow(player.body_center(), start)
		await physics_frame
	Input.action_release("move_right")
	var switched: bool = acquired and other.get_instance_id() == id and other.body_center().x > before.x + 0.5
	var restored := Handoff.transfer(world, target, original)
	companion = other.motion_input
	before = other.body_center()
	for tick in 90:
		companion.follow(other.body_center(), goal)
		await physics_frame
	switched = switched and restored and other.get_instance_id() == id and other.body_center().x < before.x - 0.5 \
			and target.entity == handle and world.entities.resolve_key("player") == original.entity \
			and original.entity == owner.entity and world.schedulers() == [scheduler]
	print("PASS_same_cage_return=", switched)

	Input.action_press("move_right", 0.75)
	Input.action_press("jump")
	await physics_frame
	var analog := MotionInput.new()
	analog.sample(player, true)
	var axis := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var distinct := is_equal_approx(analog.strength, axis.length()) and analog.strength < 1.0 \
			and analog.strength > 0.0 and device.strength == 1.0 and not companion.jump_pressed \
			and not companion.jump_held and companion.direction == Vector3.ZERO
	Input.action_release("move_right")
	print("PASS_motor_inputs=", distinct)
	await _wait_ticks(18)
	var charging: bool = player.jump_charge_fraction() > 0.0
	var previous_jump: int = player.last_jump_frame
	Input.action_press("crawl")
	Input.action_press("roll")
	var transferred := Handoff.transfer(world, original, target)
	await _wait_ticks(3)
	var neutral := transferred and not device.crawl and not device.roll and not device.jump_held
	Input.action_release("crawl")
	Input.action_release("roll")
	Input.action_release("jump")
	await _wait_ticks(3)
	var canceled: bool = neutral and charging and player.jump_charge_fraction() == 0.0 \
			and player.last_jump_frame == previous_jump and other.jump_charge_fraction() == 0.0
	Input.action_press("crawl")
	await _wait_ticks(2)
	canceled = canceled and device.crawl and not player.motion_input.crawl
	Input.action_release("crawl")
	print("PASS_cancel_old_charge=", canceled)
	var returned := Handoff.transfer(world, target, original)
	var rigid := await _rigid_rebuild(world, owner, original, target)
	print("PASS_rebuilt_stone=", rigid)
	var released := returned and logical.release() and not world.entities.alive(handle)
	island.free()
	quit(0 if rejected and independent and stopped and switched and distinct and canceled and rigid and released else 1)


func _rigid_rebuild(world: Runtime, owner: Player, old: Objects, target: Objects) -> bool:
	var handle := owner.entity
	owner.spawn("stone", Vector3(0, 1, -2))
	var current: Objects = Objects.lookup(owner.body)
	await _wait_ticks(35)
	if owner.entity != handle or Handoff.transfer(world, old, target) or not Handoff.transfer(world, current, target):
		return false
	var stone := owner.body as Stone
	var start := stone.body_center()
	Input.action_press("move_right")
	for tick in 55:
		stone.motion_input.follow(stone.body_center(), start + Vector3.LEFT * 4.0, 0.5)
		await physics_frame
	Input.action_release("move_right")
	return stone.body_center().x < start.x - 0.1 and Handoff.transfer(world, target, current)
