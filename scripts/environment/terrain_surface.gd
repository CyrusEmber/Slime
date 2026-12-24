extends RefCounted

const Field := preload("res://scripts/pcg/valley_field.gd")


static func island(local: Vector3, patches: PackedVector4Array, level: float) -> Dictionary:
	var at := Vector2(local.x, local.z)
	# The upper turf band starts between the 0.80 and 0.94 m land rings.
	var material := &"grass" if local.y >= 0.87 else &"sand"
	for patch in patches:
		if local.y <= level or material == &"grass":
			break
		if patch.z <= 0.0 or patch.w <= 0.0:
			continue
		var uv := (at - Vector2(patch.x, patch.y)) / Vector2(patch.z, patch.w)
		if uv.length_squared() <= 1.0:
			material = &"grass"
			break
	return {material = material, water_depth = maxf(0.0, level - local.y)}


## Sample the same two triangles as ValleyGround. At the outer grid edge
## stay in the last complete cell instead of wrapping to the next row.
static func valley(local: Vector3, field: Field, center: Vector2) -> Dictionary:
	var grid := (center + Vector2(local.x, local.z) - Field.ORIGIN) / Field.PITCH
	grid = grid.clamp(Vector2.ZERO, Vector2.ONE * (Field.SIDE - 1))
	var cell := Vector2i(grid).min(Vector2i.ONE * (Field.SIDE - 2))
	var i := cell.y * Field.SIDE + cell.x
	var f := grid - Vector2(cell)
	var step := 1
	if f.x + f.y > 1.0:
		i += Field.SIDE + 1
		f = Vector2.ONE - f
		step = -1
	var j := i + step
	var k := i + step * Field.SIDE
	var weights := Vector3(1.0 - f.x - f.y, f.x, f.y)
	var heights := Vector3(field.heights[i], field.heights[j], field.heights[k])
	var height := weights.dot(heights) - field.water_level
	var track := weights.dot(Vector3(field.track[i], field.track[j], field.track[k]))
	var paving := weights.dot(Vector3(field.paving[i], field.paving[j], field.paving[k]))
	var bank := weights.dot(Vector3(field.beds[i].w, field.beds[j].w, field.beds[k].w))
	var grade := Vector2(heights.y - heights.x, heights.z - heights.x) / Field.PITCH
	var up := 1.0 / sqrt(1.0 + grade.length_squared())
	# Midpoints of the meadow, cliff and path blends in valley_ground.gdshader.
	# Omit fragment grain so tiny motion cannot switch the contact on every step.
	var material := &"grass" if height + 0.22 * bank >= 0.52 else &"sand"
	var rock := maxf(smoothstep(12.0, 29.0, height + 1.5), 1.0 - smoothstep(0.58, 0.93, up))
	if rock * smoothstep(0.4, 1.8, height) >= 0.5:
		material = &"rock"
	if smoothstep(0.16, 0.83, track) * smoothstep(0.03, 0.39, height) >= 0.5:
		material = &"rock" if paving * 0.86 >= 0.58 else &"dirt"
	return {material = material, water_depth = maxf(0.0, -height)}
