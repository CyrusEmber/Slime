@tool
extends BTAction

@export_enum("Flee", "Hunt", "Return") var action: String


func _tick(delta: float) -> Status:
	var system: Node = blackboard.get_var(&"system")
	var actor: Dictionary = blackboard.get_var(&"actor")
	if action == "Flee":
		if not actor.sees or actor.fear != system.form:
			return FAILURE
		system.flee(actor, delta)
	elif action == "Hunt":
		if not actor.sees:
			return FAILURE
		system.hunt(actor, delta)
	else:
		system.return_home(actor, delta)
	return SUCCESS
