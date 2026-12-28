extends RefCounted

## Synthetic alpine field for verification only. No weather or production seed opts in.
const PASS := 30
const CHUTE := 4
const TRAIL := -3
var origin: Vector3
var terrain_seed: int
var samples := []
var routes := {"ascent": [], "bypass": [], "chute": []}


func _init(value: int) -> void:
	terrain_seed = value
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("snow/profile/%d" % value)
	origin = Vector3(rng.randi_range(-330, -120), rng.randi_range(18, 30), rng.randi_range(90, 320))
	for i in PASS + 1:
		routes.ascent.append(sample(TRAIL, i))
		routes.bypass.append(sample(0, i))
		routes.chute.append(sample(CHUTE, PASS - i))
	for x in range(TRAIL, 1):
		if x != TRAIL:
			routes.ascent.push_front(sample(x, 0))
			routes.ascent.append(sample(x, PASS))
	for x in range(1, CHUTE + 1):
		routes.ascent.append(sample(x, PASS))
		routes.bypass.push_front(sample(x, 0))
	for side in [-1, 1]:
		for row in [1, 7, 13, 19]:
			for column in [11, 17, 23]:
				var x: int = side * column
				samples.append(sample(x, row))
	for point in [Vector2i(7, 13), Vector2i(-6, 7), Vector2i(-6, 19), Vector2i(8, 25)]:
		samples.append(sample(point.x, point.y))
	samples.append(routes.chute.front())


func height(at: Vector2, _radius := 0.0) -> float:
	var x := at.x - origin.x
	var h := clampf(origin.z - at.y - 3.0, 0.0, 26.0)
	var stepped := floorf(h / 3.0) * 0.78 + clampf(fmod(h, 3.0) - 1.25, 0, 1.75) * (0.78 / 1.75)
	var rise := lerpf(stepped, h * 0.24, smoothstep(-2, 1, x))
	rise = lerpf(rise, stepped, smoothstep(4, 6, absf(x)))
	var ridge := smoothstep(24, 39, absf(x)) * (6.0 + 4.0 * sin(at.y * 0.43))
	return origin.y + rise + ridge


func query(point: Vector3, _actor: Node3D) -> Dictionary:
	var h := roundi(origin.z - point.z)
	var x := roundi(point.x - origin.x)
	return {"supported": absi(x) < 28 and h >= -3 and h <= PASS + 2,
			"surface": sample(x, h).surface}


func sample(x: int, h: int) -> Dictionary:
	var at := Vector2(origin.x + x, origin.z - h)
	var y := height(at)
	var band := "edge" if h < 6 else ("bench" if h < 16 else ("windward" if h < 23 else "bare"))
	var ground := "snow"
	if h in [9, 10, 11] or (h > 23 and x < -4):
		ground = "rock"
	if h >= 23 and x >= 7:
		ground = "ice"
	var habitat: String = {"edge": "forest_edge", "bench": "sheltered_bench", "windward": "rock_line"}.get(band, "")
	if absi(x) < 10:
		habitat = "ledge" if x < 0 and h < 10 else ("snow_bowl" if h < 16 else "pack_range")
	if x == CHUTE and h == PASS:
		habitat = "roll_start"
	return {
		"at": Vector3(at.x, y, at.y), "profile": "alpine", "cold": true,
		"persistent_snow": true, "exposed": true, "band": band, "surface": ground,
		"water": "none", "water_level": 0.0, "owner": "snow", "excluded": false,
		"grade": absf(height(at + Vector2.UP * 0.1) - height(at - Vector2.UP * 0.1)) / 0.2,
		"clearance": 12.0, "radius": 2.8, "vegetation": clampf(1.0 - h / 26.0, 0, 1),
		"habitat": habitat, "runout": h <= 2, "ledge": h > 3 and h % 3 == 0,
	}
