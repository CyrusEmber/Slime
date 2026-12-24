@tool
extends BTAction

@export_enum("Escape", "Reunite", "Eat", "Roam", "Deliver", "Visit", "Gather", "ReturnHome") var action: String


func _tick(delta: float) -> Status:
	var family: Node = blackboard.get_var(&"system")
	if agent != family.home and action not in ["Eat", "Roam"]:
		return FAILURE
	match action:
		"Escape":
			family.escape_heat(delta)
		"Reunite":
			family.reunite(delta)
		"Deliver":
			family.deliver(delta)
		"Visit":
			family.visit_fire(delta)
		"Eat":
			family.approach_meal(delta)
		"Roam":
			family.nursery.play(agent, delta)
		"Gather":
			family.foraging.travel(agent, true, delta)
		"ReturnHome":
			family.foraging.travel(agent, false, delta)
		_:
			push_error("Unknown companion action: " + action)
			return FAILURE
	return SUCCESS
