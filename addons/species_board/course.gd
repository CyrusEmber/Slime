@tool
extends MeshInstance3D

enum Terrain { FLAT, UP, DOWN, SIDE, STEPS, WAVES }
enum Path { STRAIGHT, LEFT, RIGHT, CIRCLE, EIGHT, RETURN }

var terrain := Terrain.FLAT
var slope := 8.0
var heading := 0.0
var distance := 0.0


func sample(point: Vector2, _radius := 0.0) -> float:
	var grade := tan(deg_to_rad(slope))
	match terrain:
		Terrain.UP: return grade * point.y
		Terrain.DOWN: return -grade * point.y
		Terrain.SIDE: return grade * point.x
		Terrain.STEPS:
			# Short bevels keep the test steps within the actor's grade limit.
			var z := point.y - 0.5
			return 0.06 * (floorf(z) + minf(fposmod(z, 1.0) * 5.0, 1.0))
		Terrain.WAVES: return 0.075 * sin(PI * point.y)
	return 0.0


func configure(kind: int, degrees: float) -> void:
	terrain = kind
	slope = degrees
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments := 800 if kind >= Terrain.STEPS else 1
	for i in segments:
		var z := -20.0 + i * 40.0 / segments
		var next := z + 40.0 / segments
		for xz in [Vector2(-20, z), Vector2(20, z), Vector2(-20, next),
				Vector2(20, z), Vector2(20, next), Vector2(-20, next)]:
			surface.add_vertex(Vector3(xz.x, sample(xz), xz.y))
	surface.generate_normals()
	mesh = surface.commit()


func follow(at: Vector3) -> void:
	# All non-planar profiles repeat every two metres, up to a vertical offset.
	var tile := Vector2(snappedf(at.x, 2.0), snappedf(at.z, 2.0))
	position = Vector3(tile.x, sample(tile), tile.y)


func direction(path: int, radius: float) -> Vector3:
	var angle := 0.0
	match path:
		Path.LEFT: angle = minf(distance, PI / 2)
		Path.RIGHT: angle = -minf(distance, PI / 2)
		Path.CIRCLE: angle = distance / radius
		Path.EIGHT: angle = pingpong(distance / 1.4, TAU)
		Path.RETURN: angle = minf(distance, PI)
	return Vector3.BACK.rotated(Vector3.UP, heading + angle)
