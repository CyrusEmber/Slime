#pragma once

#include "core/math/aabb.h"
#include "core/object/ref_counted.h"

// Read-only PCG arrays in, one tightly packed surface out. No renderer access.
class SlimeProxyMesh : public RefCounted {
	GDCLASS(SlimeProxyMesh, RefCounted);

protected:
	static void _bind_methods();

public:
	Array merge(const Array &p_pieces) const;
	PackedByteArray crown_atlas(const Array &p_surface, const AABB &p_bounds, int p_tile, int p_views) const;
};
