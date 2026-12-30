@tool
extends RefCounted

## Capability requirements are resolved before publishing a placement.
const FOOT_IK := [&"skeleton", &"ground", &"foot_solver"]


static func conflict(definition: StringName, providers: Array, requirements: Array = []) -> String:
	var claimed := {}
	for provider: Dictionary in providers:
		for channel in provider:
			if claimed.has(channel):
				return "%s: %s claimed by %s and %s" % [
						definition, channel, claimed[channel], provider[channel]]
			claimed[channel] = provider[channel]
	for channel in requirements:
		if not claimed.get(channel):
			return "%s: missing required provider %s" % [definition, channel]
	return ""


static func requirements(record: Dictionary) -> Array:
	return FOOT_IK if record.get("requires_foot_ik", false) else record.get("requirements", [])
