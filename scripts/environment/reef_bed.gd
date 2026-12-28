extends RefCounted
## World-space rock caps at the Beach solver's 0.125 m sample centres.
## Sparse tiles stay independent of the view and of mesh rendering LOD.
const TILE := 8
const SIDE := 64
const EMPTY := -100000.0


static func build(faces: PackedVector3Array) -> Dictionary:
	var groups := {}
	for i in range(0, faces.size(), 3):
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		var low := (a.min(b).min(c) / TILE).floor()
		var high := (a.max(b).max(c) / TILE).floor()
		for z in range(int(low.z), int(high.z) + 1):
			for x in range(int(low.x), int(high.x) + 1):
				var key := Vector2i(x, z)
				if not groups.has(key):
					groups[key] = PackedVector3Array()
				groups[key].append(a)
				groups[key].append(b)
				groups[key].append(c)
	var tiles := {}
	for key: Vector2i in groups:
		var tile := Image.create_empty(SIDE, SIDE, false, Image.FORMAT_RGF)
		tile.fill(Color(EMPTY, EMPTY, 0))
		stamp(tile, groups[key], TILE, (Vector2(key) + Vector2.ONE * 0.5) * TILE)
		tiles[key] = tile
	return tiles


static func patch(tiles: Dictionary, center: Vector2, side: int) -> Image:
	var origin := Vector2i((center * (SIDE / TILE)).round()) - Vector2i.ONE * (side / 2)
	var bounds := Rect2i(origin, Vector2i.ONE * side)
	var image := Image.create_empty(side, side, false, Image.FORMAT_RGF)
	image.fill(Color(EMPTY, EMPTY, 0))
	for key: Vector2i in tiles:
		var rect := Rect2i(key * SIDE, Vector2i.ONE * SIDE)
		if bounds.intersects(rect):
			var overlap := bounds.intersection(rect)
			image.blit_rect(tiles[key], Rect2i(overlap.position - rect.position, overlap.size),
					overlap.position - origin)
	return image


static func stamp(image: Image, faces: PackedVector3Array, extent: float, center: Vector2) -> void:
	var side := image.get_width()
	var cell := extent / side
	for i in range(0, faces.size(), 3):
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		var xz := Vector2(a.x, a.z)
		var ab := Vector2(b.x, b.z) - xz
		var ac := Vector2(c.x, c.z) - xz
		xz -= center
		var det := ab.cross(ac)
		if absf(det) < 0.000001:
			continue
		var first := ((xz + ab.min(ac).min(Vector2.ZERO)) / cell + Vector2.ONE * (side * 0.5 - 0.5)).ceil()
		var last := ((xz + ab.max(ac).max(Vector2.ZERO)) / cell + Vector2.ONE * (side * 0.5 - 0.5)).floor()
		for row in range(maxi(0, int(first.y)), mini(side, int(last.y) + 1)):
			for col in range(maxi(0, int(first.x)), mini(side, int(last.x) + 1)):
				var p := (Vector2(col, row) + Vector2.ONE * (0.5 - side * 0.5)) * cell - xz
				var u := p.cross(ac) / det
				var v := ab.cross(p) / det
				if u >= 0 and v >= 0 and u + v <= 1:
					var y := a.y + u * (b.y - a.y) + v * (c.y - a.y)
					if y > image.get_pixel(col, row).r:
						image.set_pixel(col, row, Color(y, y, 0))
