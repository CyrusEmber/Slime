@tool
extends BTAction

@export_enum("Follow", "Escape", "Reunite", "Eat", "Roam", "Deliver", "Visit", "Gather", "ReturnHome") var action: String


func _tick(delta: float) -> Status:
	var family: Node = blackboard.get_var(&"system")
	# Reordering branches must never let the follower act for the home slime.
	if agent != (family.follower if action == "Follow" else family.home):
		return FAILURE
	match action:
		"Follow":
			agent.follow(family.player.body.body_center(), family.settings.follow_distance_m, delta)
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
			agent.tend_den(family._bowl, false, delta)
		"Gather":
			family.foraging.travel(agent, true, delta)
		"ReturnHome":
			family.foraging.travel(agent, false, delta)
		_:
			push_error("Unknown companion action: " + action)
			return FAILURE
	return SUCCESS
