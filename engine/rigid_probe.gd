extends RefCounted

# One free box, one or two impacting cages. The native samples bracket
# each cage's contribution, even when both arrive in one physics tick.
var target := -1
var writes := [0, 0]
var impulses := [Vector3.ZERO, Vector3.ZERO]
var moments := [Vector3.ZERO, Vector3.ZERO]
var compression := [0.0, 0.0]
var simultaneous := 0
var coupled := 0
var last_contacts := 0
var peak_linear_error := 0.0
var peak_spin_error := 0.0
var trace := []


func sample(tick: int, block: RigidBody3D, states: Array, bodies: Array, count: int, diameter: float) -> bool:
	var contributors := 0
	for i in bodies.size():
		var low := INF
		var high := -INF
		for vertex in count:
			var z: float = bodies[i].get_point_transform(vertex).z
			low = minf(low, z)
			high = maxf(high, z)
		compression[i] = maxf(compression[i], diameter - (high - low))
		var events: Array = states[i].reactions
		if events.is_empty():
			continue
		if events.size() != 1:
			return false
		var r: Dictionary = events[0]
		if target == -1:
			target = r.target
		if r.target != target or r.hits <= 0:
			return false
		for v in [r.impulse, r.moment, r.expected_spin, r.linear, r.angular]:
			if not v.is_finite():
				return false
		var dv: Vector3 = r.impulse / block.mass
		peak_linear_error = maxf(peak_linear_error, dv.distance_to(r.linear))
		peak_spin_error = maxf(peak_spin_error, r.expected_spin.distance_to(r.angular))
		impulses[i] += r.impulse
		moments[i] += r.moment
		writes[i] += 1
		contributors += 1
		trace.append([tick, i, r.hits, r.impulse.x, r.impulse.y, r.impulse.z,
				r.moment.x, r.moment.y, r.moment.z])
	if contributors == 2:
		simultaneous += 1
		if states[0].schedule[3] == 2 and states[0].contacts > last_contacts:
			coupled += 1
	last_contacts = states[0].contacts
	return peak_linear_error <= 0.0001 and peak_spin_error <= 0.0001


func check(block: RigidBody3D, single: bool, require_coupled: bool, wall: bool, launch: float) -> bool:
	var balance := block.linear_velocity * block.mass
	balance -= impulses[0] + impulses[1]
	print("REACTION writes ", writes, " simultaneous ", simultaneous, " coupled ", coupled,
			" impulses ", impulses, " moments ", moments, " compression ", compression,
			" max errors ", peak_linear_error, " ", peak_spin_error, " balance ", balance.length())
	print("IMPULSES ", JSON.stringify(trace))
	if not wall and balance.length() > 0.02 * launch:
		return false
	for i in (1 if single else 2):
		if writes[i] == 0 or impulses[i].z >= -0.01 or moments[i].length() < 0.01 or compression[i] < 0.001:
			return false
	if single:
		return writes[1] == 0 and block.angular_velocity.length() > 0.01
	return simultaneous > 0 and (not require_coupled or coupled > 0)
