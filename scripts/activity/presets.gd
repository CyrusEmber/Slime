@tool
extends RefCounted

## Whitelist for the live game and editor. Profiles never contain saved world state.
const Schedule := preload("res://scripts/activity/schedule.gd")
const PREVIEW := "user://activity_preview.json"
const DEFAULTS := {
	"routine": Schedule.ROUTINE, "pose": Schedule.POSE, "growth": Schedule.GROWTH,
	# Both 11200-particle fields and contact layers fit during ordinary sleet.
	"frame_usec": 2000, "resident_limit": 32, "particle_limit": 24576, "ambient_voices": 16,
}
const LIMITS := {
	"frame_usec": [250, 8000], "resident_limit": [1, 256], "particle_limit": [64, 65536],
	"ambient_voices": [1, 128],
}


static func problem(input: Variant) -> String:
	if not input is Dictionary or input.is_empty():
		return "JSON"
	for key in input:
		if not key is String or not DEFAULTS.has(key):
			return str(key).left(64) if str(key) != "" else "JSON"
		var value: Variant = input[key]
		if LIMITS.has(key):
			if not _integer(value, LIMITS[key][0], LIMITS[key][1]):
				return key
			continue
		if not value is Array or value.size() != 5:
			return key
		var previous := 60
		for i in 5:
			var fixed: bool = i == 0 or DEFAULTS[key][i] == 0
			if not _integer(value[i], DEFAULTS[key][i] if fixed else 1, DEFAULTS[key][i] if fixed else previous):
				return "%s[%d]" % [key, i]
			previous = int(value[i])
	return ""


static func validated(input: Variant) -> Dictionary:
	if problem(input) != "":
		return {}
	var profile := DEFAULTS.duplicate(true)
	for key in input:
		if LIMITS.has(key):
			profile[key] = int(input[key])
		else:
			profile[key] = input[key].map(func(rate): return int(rate))
	for key in profile:
		if profile[key] is Array:
			profile[key].make_read_only()
	profile.make_read_only()
	return profile


static func _integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(value) and value == floorf(value) \
			and value >= low and value <= high
