extends RefCounted


## The owning system chooses the exact place in the physics step to tick this actor.
static func attach(actor: Node, tree: BehaviorTree, system: Node) -> BTPlayer:
	var brain := BTPlayer.new()
	brain.name = "Brain"
	brain.update_mode = BTPlayer.MANUAL
	brain.agent_node = NodePath("..")
	brain.behavior_tree = tree
	brain.blackboard = Blackboard.new()
	brain.blackboard.set_var(&"system", system)
	brain.set_scene_root_hint(system)
	actor.add_child(brain)
	return brain
