extends RefCounted

## Shared by wild foragers. The den rabbit and traveling companion have different diets.
static func berry(item: Variant, bag: Node, checked := false) -> bool:
	if not is_instance_valid(item) or item.is_queued_for_deletion() or item.kind != "berry":
		return false
	if item.collect_only or item.delivery_pending or item.cultivated or item.freeze or not item.sleeping:
		return false
	if not checked and not bag.can_take_loose(item):
		return false
	if bag.colony:
		var protected: Node = bag.colony.foraging
		if protected and item in [protected.cargo, protected.reserve, protected.fruit]:
			return false
	return true
