extends SceneTree

const Gel := preload("res://scripts/slime_forms/chamber_tentacle.gd")
const STEP := 1.0 / 60
const NOISE := 0.0001
var passed := true


func _initialize() -> void:
	# Set SLIME_PROBE_TIMING before engine startup to include native timings.
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		passed = false


func volume(g: Gel) -> float:
	var total := 0.0
	for i in range(0, g._triangles.size(), 3):
		var a := g.points[g._triangles[i]]
		var b := g.points[g._triangles[i + 1]]
		var c := g.points[g._triangles[i + 2]]
		total += a.dot(b.cross(c))
	return absf(total / 6.0)


func extreme(g: Gel, axis: Vector3) -> Vector3:
	var best := 0
	for i in g._rest.size():
		if g._rest[i].dot(axis) > g._rest[best].dot(axis):
			best = i
	return g.points[best]


func measure(g: Gel) -> Vector3:
	# A distant equatorial diameter fixes lateral direction even after turnover.
	var x := (extreme(g, Vector3.RIGHT) - extreme(g, Vector3.LEFT)).normalized()
	var z := (extreme(g, Vector3.BACK) - extreme(g, Vector3.FORWARD)).normalized()
	var center := Vector3.ZERO
	for id in g.rim:
		center += g.points[g.surface.find(id)]
	center /= g.rim.size()
	var right_id := g.rim[g.rim.size() / 2]
	var right := g.points[g.surface.find(right_id)]
	var tip := g.points[g.surface.find(g.apex)]
	var adjacent := g._rest[0]
	for point in g._rest:
		if point.distance_squared_to(Vector3(0.25, 0.97, 0)) < adjacent.distance_squared_to(Vector3(0.25, 0.97, 0)):
			adjacent = point
	var strain := right.distance_to(g.points[g._rest.find(adjacent)]) / g.rest[right_id].distance_to(adjacent) - 1
	for id in g.rim:
		var other := g.points[g.surface.find(id)]
		var delta := other.distance_to(g.points[g._rest.find(adjacent)]) / g.rest[id].distance_to(adjacent) - 1
		if absf(delta) > absf(strain):
			strain = delta
	return Vector3((tip - center).dot(x), strain, (right - center).dot(z.cross(x)))


func closed_skin(g: Gel) -> bool:
	var edges := {}
	for i in range(0, g._triangles.size(), 3):
		for j in 3:
			var a := g._triangles[i + j]
			var b := g._triangles[i + (j + 1) % 3]
			var edge := Vector2i(a, b)
			if edges.has(edge):
				return false
			edges[edge] = true
	for edge: Vector2i in edges:
		if not edges.has(Vector2i(edge.y, edge.x)):
			return false
	return true


func trial(mode: String, changes := {}, side := 1) -> Vector3:
	var dna := Gel.DEFAULT.duplicate()
	dna.merge(changes, true)
	var start := Time.get_ticks_usec()
	var g := Gel.new(Vector3.ZERO, 1, dna, side)
	if not g.build(root):
		check(false, "build")
		return Vector3.ZERO
	var build_us := Time.get_ticks_usec() - start
	check(closed_skin(g), "closed oriented boundary")
	var v := volume(g)
	check(g.rest[g.apex].is_equal_approx(Vector3.UP * (1 + dna.length))
			and is_equal_approx(g.rest[g.body_count + 1].slide(Vector3.UP).length() * 2, dna.diameter), "dimensions")
	for i in g.surface.size():
		check(g.points[i] == g.rest[g.surface[i]], "surface")
	var original := Gel.PlayerVolume.new(1.0)
	check(g.rest.slice(0, g.body_count) == original.points
			and g.cells.slice(0, original.cells.size()) == original.cells
			and g.cells.size() - original.cells.size() <= 400, "unchanged body and organ budget")
	for i in range(original.cells.size(), g.cells.size(), 4):
		var a := g.rest[g.cells[i]]
		check((g.rest[g.cells[i+1]] - a).dot((g.rest[g.cells[i+2]] - a).cross(g.rest[g.cells[i+3]] - a)) > 0, "orientation")
	print("added cells ", (g.cells.size() - original.cells.size()) / 4)
	var reference := measure(g)
	var loaded := Vector3.ZERO
	var cost := 0
	var native_ns := 0
	for tick in (320 if mode in ["tip", "body"] else 160):
		await physics_frame
		start = Time.get_ticks_usec()
		g.step(STEP)
		cost += Time.get_ticks_usec() - start
		var m: Dictionary = g.cage.get_metrics()
		if m.has("ns"):
			native_ns += m.ns.fem + m.ns.drive + m.ns.targets
		if tick % 160 == 4:
			check(m.fem_cells == g.cells.size() / 4 and m.steps > 0, "native FEM")
			check(not g.press(Vector3(3, 3, 3), Vector3.UP), "miss")
			match mode:
				"tip":
					check(g.press(Vector3(2, 1 + dna.length - 0.08, 0), Vector3.LEFT)
							and g.patch.y - 0.19 > 1, "isolated tip")
				"body":
					check(g.press(Vector3(0.65, 2, 0), Vector3.DOWN)
							and g.patch.x - 0.46 > dna.diameter / 2, "isolated body")
				"pulse":
					g.activation = 1
		if tick % 160 == 41:
			loaded = measure(g) - reference
			g.release()
			g.activation = 0
			if mode in ["body", "tip"]:
				check(absf(loaded.y) > NOISE and absf(loaded.x) > NOISE, "transfer")
			if mode == "body":
				check(absf(loaded.z) > NOISE, "tilt")
		if tick % 160 == 159:
			var relaxed := measure(g) - reference
			check(m.min_volume > 0 and absf(volume(g) / v - 1) < 0.005, "positive cells and relaxed volume")
			check(absf(relaxed.x) < 0.001 and absf(relaxed.y) < 0.001, "recovery")
			if tick == 159:
				print(mode, " ", side, changes, " [dx,strain,tilt] ", loaded, " released ", relaxed,
						" min ", m.min_volume, " rebuild/script/native us ", build_us, "/", cost / 160, "/", native_ns / 160000)
	g.space.free()
	return loaded


func run() -> void:
	var start := Time.get_ticks_usec()
	var bare := Gel.new(Vector3.ZERO, 1, {}, 1)
	if not bare.build(root):
		quit(1)
		return
	var rebuild := Time.get_ticks_usec() - start
	var source := Gel.PlayerVolume.new(1.0)
	check(bare.rest == source.points and bare.cells == source.cells, "shared body")
	print("body cells ", bare.cells.size() / 4)
	var script_us := 0
	var native_ns := 0
	for tick in 160:
		await physics_frame
		start = Time.get_ticks_usec()
		bare.step(STEP)
		script_us += Time.get_ticks_usec() - start
		var sample: Dictionary = bare.cage.get_metrics()
		if sample.has("ns"):
			native_ns += sample.ns.fem + sample.ns.drive + sample.ns.targets
	print("bare rebuild/script/native us ", rebuild, "/", script_us / 160, "/", native_ns / 160000)
	bare.space.free()
	for repeat in 2:
		check((await trial("idle")).length() < NOISE, "passive")
	for length in [0.44, 0.68]:
		for diameter in [0.22, 0.32]:
			for mode in ["tip", "body"]:
				await trial(mode, {"length": length, "diameter": diameter})
	var right := await trial("pulse")
	var left := await trial("pulse", {}, -1)
	check(right.x > 0.02 and left.x < -0.02 and absf(left.y) > NOISE and absf(right.y) > NOISE, "mirror")
	for key in ["fraction", "strength"]:
		var off := {}
		off[key] = 0.0
		check((await trial("pulse", off)).length() < NOISE, "passive " + key)
	check((await trial("pulse", {"strength": 0.15})).x < right.x, "strength")
	check((await trial("pulse", {"angle": 90.0})).x < right.x, "direction")
	var soft := await trial("tip", {"hardness": 0.6})
	var hard := await trial("tip", {"hardness": 1.6})
	check(absf(soft.x) > absf(hard.x), "hardness")
	check((await trial("pulse")).distance_to(right) < NOISE, "reset")
	print("PASS_chamber_tentacle=", passed)
	quit(0 if passed else 1)
