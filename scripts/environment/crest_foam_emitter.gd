extends Marker3D
## Rasterize the supplied TrailRenderer and local particle emitter into FoamLod.
const SIDE := 128
const WIDTH := 32.0
const CELL := WIDTH / SIDE
var settings: Dictionary
var particles := false
var strength := 0.0
var clock := 0.0
var map_origin := Vector2.ZERO
var previous := Vector3.ZERO
var remainder := 0.0
var points: Array[Vector4] = []
var published := false


func configure(row: Dictionary, rows: Array, source: Dictionary) -> void:
	particles = row["class"] == "ParticleSystem"
	settings = row.settings
	previous = global_position
	if particles:
		for other in rows:
			if other["class"] == "ParticleSystemRenderer" and other.game_object == row.game_object:
				var material: Dictionary = source.materials[other.settings.materials[0].guid]
				strength = material._Crest_Strength


func update_map(dt: float, preview: RefCounted) -> void:
	clock += dt * settings.get("time_scale", 1.0)
	while not points.is_empty() and clock - points[0].w >= settings.lifetime:
		points.pop_front()
	var distance := previous.distance_to(global_position)
	var interval: float = 1.0 / settings.rate if particles else settings.spacing
	var advance := interval - remainder
	while advance <= distance and distance > 0.0:
		var fraction := advance / distance
		var p := previous.lerp(global_position, fraction)
		points.append(Vector4(p.x, p.y, p.z, clock - dt * (1.0-fraction) * settings.get("time_scale", 1.0)))
		advance += interval
	remainder = fposmod(remainder + distance, interval)
	previous = global_position
	var pixels := PackedVector4Array()
	pixels.resize(SIDE * SIDE)
	var counts := {}
	for point in points:
		var age := clock - point.w
		var pos := Vector3(point.x, point.y, point.z)
		if particles:
			# The example emits along local forward with quadratic drag.
			var k: float = settings.drag * settings.size
			var travel := log(1.0 + k*settings.speed*age)/k if k > 0 else float(settings.speed)*age
			pos = global_position - global_basis.z.normalized()*travel
			var cell := Vector2i((Vector2(pos.x,pos.z)/CELL).round())
			counts[cell] = counts.get(cell, 0) + 1
		else:
			var t: float = age/settings.lifetime
			var a: Dictionary = settings.curve[0]
			var b: Dictionary = settings.curve[1]
			var width: float = settings.width * (lerpf(a.value, b.value, smoothstep(0,1,t))
					+ t*(1.0-t)*((1.0-t)*a.outSlope-t*b.inSlope))
			_stamp(pixels, Vector2(pos.x,pos.z), width*0.5, 0.0)
	for cell in counts:
		_stamp(pixels, Vector2(cell)*CELL, settings.size*0.5, strength*counts[cell])
	published = published or not points.is_empty()
	preview.upload_foam(pixels)


func _stamp(pixels: PackedVector4Array, center: Vector2, radius: float, amount: float) -> void:
	var p := (center - map_origin) / CELL + Vector2.ONE * (SIDE*0.5-0.5)
	var r := maxf(0.5, radius/CELL)
	for y in range(maxi(0,ceili(p.y-r)), mini(SIDE,floori(p.y+r)+1)):
		for x in range(maxi(0,ceili(p.x-r)), mini(SIDE,floori(p.x+r)+1)):
			var weight := 1.0 - p.distance_squared_to(Vector2(x,y))/(r*r)
			if weight <= 0.0:
				continue
			if particles:
				pixels[y*SIDE+x].x += amount * weight
			else:
				pixels[y*SIDE+x].y = 1.0
