extends RefCounted

## Mainland only. Sample in world XZ so adjacent cover cells share their edges.
const Field := preload("res://scripts/pcg/valley_field.gd")
const DIRECTIONS := [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN,
		Vector2(-0.707, -0.707), Vector2(0.707, -0.707),
		Vector2(-0.707, 0.707), Vector2(0.707, 0.707)]


## Grassland is the open space left between these four influences.
var coast: float
var wet: float
var hill: float
var woods: float


func _init(field: Field, at: Vector2, y: float, density: float) -> void:
	coast = (1.0 - smoothstep(16.0, 34.0, field.ocean_margin(at))) * (1.0 - smoothstep(2.5, 5.0, y))
	var low := y
	var high := y
	for dir: Vector2 in DIRECTIONS:
		low = minf(low, field.height(at + dir * 7.0) - field.water_level)
		high = maxf(high, field.height(at + dir * 16.0) - field.water_level)
	wet = (1.0 - coast) * (1.0 - smoothstep(0.48, 0.94, low)) * (1.0 - smoothstep(1.4, 2.4, y))
	var rise := maxf(smoothstep(2.4, 6.0, y), smoothstep(1.0, 3.8, high - y))
	hill = rise * (1.0 - coast - wet)
	woods = smoothstep(0.54, 0.78, density) * (1.0 - coast - wet - hill)


## The two dry edges can each support one wild oil plant (two fruits per plant).
## Rank existing legal sites, independently of the road sampler's RNG.
static func distribute(field: Field, plots: Dictionary, start: Vector2) -> void:
	var sheltered := Vector2.INF
	var foot := Vector2.INF
	var best_coast := 0.0
	var best_foot := 0.0
	for at: Vector2 in plots:
		if at.distance_squared_to(start) <= 12.0 * 12.0 or plots[at] != "near":
			continue
		var y := field.height(at) - field.water_level
		var density := field.vegetation[Field.nearest(at)]
		var mix = new(field, at, y, density)
		if mix.wet > 0.95 or (mix.wet > 0.45 and y < 1.2):
			plots[at] = "chia"
		elif y > 1.1 and density < 0.65:
			if mix.coast > 0.1 and mix.coast < 0.9:
				var shelter := 1.0 - absf(mix.coast - 0.5)
				if shelter > best_coast:
					best_coast = shelter
					sheltered = at
			elif mix.coast < 0.1 and mix.hill > 0.2 and mix.hill < 0.8:
				var shoulder := 1.0 - absf(mix.hill - 0.5)
				if shoulder > best_foot:
					best_foot = shoulder
					foot = at
	for at: Vector2 in [sheltered, foot]:
		if at.is_finite():
			plots[at] = "oil_fruit"
