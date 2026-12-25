extends RefCounted
## Main thread timings, enabled only by the slot-entry check.
static var enabled := false
static var totals := {}


static func mark(step: String, start: int) -> int:
	var end := Time.get_ticks_usec()
	if enabled:
		totals[step] = totals.get(step, 0) + end - start
	return end


static func report() -> void:
	for key: String in totals:
		print("LOAD step=", key, " ms=", totals[key] / 1000.0)
