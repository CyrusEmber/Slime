extends RefCounted

## The GLB props are rigidly weighted to one hand. Use that same skin transform
## for the visible pose and contact samples, including during animation blends.
const WORLD_AND_PLAYER := 1 | 4
const DRAW := 6.0 / 24.0
const RELEASE := 14.0 / 24.0
const SWING_START := 9.0 / 24.0
const SWING_END := 17.0 / 24.0
const SWING_CENTER := (SWING_START + SWING_END) * 0.5

var skeleton: Skeleton3D
var hand: int
var inverse_rest: Transform3D
var club_points := PackedVector3Array()
var club_edges := PackedInt32Array()
var previous := PackedVector3Array()
var arrow_mesh: Mesh
var grip: Vector3


func _init(visual: Node3D, bow: bool) -> void:
	skeleton = visual.get_node("Patrol/Skeleton3D")
	hand = skeleton.find_bone("Hand.L" if bow else "Hand.R")
	inverse_rest = skeleton.get_bone_global_rest(hand).affine_inverse()
	if bow:
		# The Blender preview animates Sunbeam on the rig. In play it detaches.
		var preview := skeleton.get_node("Sunbeam") as MeshInstance3D
		preview.hide()
		arrow_mesh = preview.mesh
		grip = skeleton.get_node("Crescent").get_aabb().get_center()
		return
	var mesh: Mesh = skeleton.get_node("Acorn Club").mesh
	var indices := {}
	var edges := {}
	var faces := mesh.get_faces()
	for i in range(0, faces.size(), 3):
		var triangle := PackedInt32Array()
		for j in 3:
			var point := faces[i + j]
			if not indices.has(point):
				indices[point] = club_points.size()
				club_points.append(point)
			triangle.append(indices[point])
		for j in 3:
			var a := triangle[j]
			var b := triangle[(j + 1) % 3]
			var edge := Vector2i(mini(a, b), maxi(a, b))
			if not edges.has(edge):
				edges[edge] = true
				club_edges.append(a)
				club_edges.append(b)


func skin_pose() -> Transform3D:
	return skeleton.global_transform * skeleton.get_bone_global_pose(hand) * inverse_rest


func swing_contact(player: RID) -> Vector3:
	var current := skin_pose() * club_points
	var space := skeleton.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = WORLD_AND_PLAYER
	ray.hit_from_inside = true
	# Jolt rays hit the live SoftBody3D surface. Sweep between consecutive
	# physics poses as well as testing the edges of the current mesh.
	for i in previous.size():
		ray.from = previous[i]
		ray.to = current[i]
		var hit := space.intersect_ray(ray)
		if hit.get("rid") == player:
			return hit.position
	previous = current
	for i in range(0, club_edges.size(), 2):
		ray.from = current[club_edges[i]]
		ray.to = current[club_edges[i + 1]]
		var hit := space.intersect_ray(ray)
		if hit.get("rid") == player:
			return hit.position
	return Vector3.INF
