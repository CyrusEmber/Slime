extends RefCounted

## Sample the full-detail mesh once per recipe variant. Placement, ignition and
## wind are applied later, so the same vertices serve every copy on the island.
const FireSurfaceMesh := preload("res://scripts/environment/fire_surface_mesh.gd")


class Site:
	var point: Vector3
	var zone: int
	var reach: float
	var leaflet: float

	func _init(p: Vector3, section: int, distance := -1.0, u := 0.0) -> void:
		point = p
		zone = section
		reach = distance
		leaflet = u


var tips: Dictionary[ArrayMesh, Array] = {}
var surfaces: Dictionary[ArrayMesh, FireSurfaceMesh] = {}
var wind: Dictionary[String, Vector2] = {}


func bind(mesh: ArrayMesh, joint: Vector3, role: String, material: ShaderMaterial) -> void:
	if tips.has(mesh):
		return
	wind[role] = Vector2(material.get_shader_parameter("wind_response"),
			material.get_shader_parameter("wind_stiffness"))
	var parts: Dictionary = mesh.get_meta(&"part_ranges")
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var volumes: Array[Site] = []
	match role:
		"grass":
			# Follow up to three distinct blades. Keep one volume on the middle sample.
			var surface := FireSurfaceMesh.new()
			var blades: Array = parts.blade
			var count := mini(3, blades.size())
			for i in count:
				var blade: Vector2i = blades[i * blades.size() / count]
				var midrib: Dictionary[float, Vector3] = {}
				var middle := i == count / 2
				var best := blade.x
				var target := 0.22 + 0.10 * i
				for k in range(blade.x, blade.x + blade.y):
					if is_equal_approx(uv[k].y, 0.5):
						midrib[uv[k].x] = points[k]
					if middle and absf(uv[k].x - target) < absf(uv[best].x - target):
						best = k
				_blade(surface, midrib)
				if middle:
					volumes.append(Site.new(points[best], 0, -2.0))
			surfaces[mesh] = surface
		"trunk":
			var sites: Array[Site] = []
			for root: Vector2i in parts.root:
				# The highest vertex of the whole root is buried in the stem.
				# Pick the top ridge halfway along its grain instead.
				var best := root.x
				var score := -INF
				for k in range(root.x, root.x + root.y):
					var ridge := points[k].y - 2.0 * absf(uv[k].y + 0.27)
					if ridge > score:
						score = ridge
						best = k
				sites.append(Site.new(points[best], 0))
			_bark(sites, parts.bark[0], points, uv, joint.y)
			# Retain every third root and the first tongue on each stem section.
			var next_zone := 1
			for i in sites.size():
				if sites[i].zone == 0 and i % 3 == 0:
					volumes.append(sites[i])
				elif sites[i].zone == next_zone:
					volumes.append(sites[i])
					next_zone += 1
		"crown":
			var surface := FireSurfaceMesh.new()
			for frond: Vector2i in parts.frond:
				var sites: Array[Site] = []
				_frond(sites, frond, points, uv, joint)
				if sites.is_empty():
					continue
				surface.add_strip(joint, sites)
				var fraction := 0.36 + 0.19 * (surface.strips % 3)
				volumes.append(sites[roundi((sites.size() - 1) * fraction)])
			surfaces[mesh] = surface
	tips[mesh] = volumes


func _blade(surface: FireSurfaceMesh, midrib: Dictionary[float, Vector3]) -> void:
	# Triangle order repeats vertices. Follow UV.x from root to tip even where
	# the blade folds back towards the ground.
	var rows := midrib.keys()
	rows.sort()
	var root := midrib[rows[0]]
	var previous := root
	var distance := 0.0
	var path: Array[Site] = []
	for i in range(1, rows.size()):
		var point := midrib[rows[i]]
		distance += previous.distance_to(point)
		previous = point
		if i % 2 == 0 or i == rows.size() - 1:
			path.append(Site.new(point, 0, distance))
	surface.add_strip(root, path)


func _bark(sites: Array[Site], bark: Vector2i, points: PackedVector3Array,
		uv: PackedVector2Array, height: float) -> void:
	# Stagger the flames around the bent stem. Grain U wraps around the
	# unbent stem, so adjacent rows can turn slightly without leaving the bark.
	const SIDES := 3
	var rows := ceili(height / 0.13)
	var best := PackedInt32Array()
	best.resize(rows * SIDES)
	best.fill(-1)
	var scores := PackedFloat32Array()
	scores.resize(best.size())
	scores.fill(INF)
	for k in range(bark.x, bark.x + bark.y):
		var level := points[k].y / height * rows
		var turn := (uv[k].x - 0.056 * level) * SIDES
		var side := posmod(roundi(turn), SIDES)
		level -= (side - 1.0) / SIDES
		var row := clampi(floori(level), 0, rows - 1)
		var slot := row * SIDES + side
		var score := absf(turn - roundf(turn)) + absf(level - row - 0.5)
		if score < scores[slot]:
			best[slot] = k
			scores[slot] = score
	for slot in best.size():
		if best[slot] >= 0:
			var row := slot / SIDES
			sites.append(Site.new(points[best[slot]], 1 + row * 3 / rows))


func _frond(sites: Array[Site], frond: Vector2i, points: PackedVector3Array,
		uv: PackedVector2Array, joint: Vector3) -> void:
	# The bases of the individual leaflets trace the curved spine. Walk each
	# frond separately so two crossing leaves never form a bridge through air.
	var roots: Dictionary[float, int] = {}
	for k in range(frond.x, frond.x + frond.y):
		if is_zero_approx(uv[k].x):
			roots[points[k].distance_to(joint)] = k
	var distances := roots.keys()
	distances.sort()
	var previous := joint
	for reach: float in distances:
		var k := roots[reach]
		if points[k].distance_to(previous) < 0.095:
			continue
		sites.append(Site.new(points[k], 4, reach, uv[k].x))
		previous = points[k]
