extends RefCounted

## World material identities are independent of shader resources and sound cues.
## A missing contact is empty. A valid but unclassified solid is hard.
static func from_hit(hit: Dictionary) -> Dictionary:
	if not is_instance_valid(hit.get("collider")):
		return {}
	return sample(hit.collider, hit.position, hit.get("shape", -1))


## Preserve tagged subparts when forwarding a ray hit through a node-only event.
static func contact_part(collider: Object, shape: int) -> Object:
	if not is_instance_valid(collider):
		return null
	if shape >= 0 and collider is CollisionObject3D:
		var rid: RID = collider.get_rid()
		var count := PhysicsServer3D.area_get_shape_count(rid) if collider is Area3D else PhysicsServer3D.body_get_shape_count(rid)
		if shape >= count:
			return null
		var owner_id: int = collider.shape_find_owner(shape)
		var part: Object = collider.shape_owner_get_owner(owner_id)
		if part is Node3D and part.has_meta(&"surface_material"):
			return part
	return collider


static func sample(collider: Object, point: Vector3, shape := -1, weapon := false) -> Dictionary:
	if weapon and is_instance_valid(collider) and collider.has_meta(&"weapon_material"):
		return _solid(collider.get_meta(&"weapon_material"))
	collider = contact_part(collider, shape)
	if not is_instance_valid(collider):
		return {}
	if collider.has_meta(&"surface_material"):
		return _solid(collider.get_meta(&"surface_material"))
	if collider.has_meta(&"impact_material"):
		return _solid(collider.get_meta(&"impact_material"))
	if collider is Node3D and collider.has_meta(&"surface_sampler"):
		var sampler: Callable = collider.get_meta(&"surface_sampler")
		if sampler.is_valid():
			return sampler.call(collider.to_local(point))
	return _solid(&"hard")


static func _solid(material: StringName) -> Dictionary:
	return {material = material, water_depth = 0.0}
