@tool
extends BTAction

@export_enum("Travel", "HomeWork", "Escape", "Reunite", "Eat", "Roam", "Deliver", "Visit", "Gather", "ReturnHome") var action: String
@export var score := 10.0


func _tick(delta: float) -> Status:
	var family: Node = blackboard.get_var(&"system")
	if action == "Escape":
		family.evade(agent, delta)
		return SUCCESS
	if action == "Travel":
		family.outing.step(agent, delta)
		return SUCCESS
	if action == "HomeWork":
		family.care.step(agent, delta)
		return SUCCESS
	match action:
		"Reunite":
			family.reunite(delta)
		"Deliver":
			family.deliver(delta)
		"Visit":
			family.visit_fire(delta)
		"Eat":
			family.approach_meal(agent, delta)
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
