#pragma once

#include "core/math/aabb.h"
#include "core/math/projection.h"
#include "core/math/transform_3d.h"
#include "core/object/ref_counted.h"
#include "core/templates/rid.h"

// A per-viewport lease on the main color list. Never changes visibility layers.
class SlimeRoomView : public RefCounted {
	GDCLASS(SlimeRoomView, RefCounted);
	RID viewport;
	uint64_t serial = 0;

protected:
	static void _bind_methods();

public:
	void publish(RID p_viewport, const Transform3D &p_eye, const Projection &p_projection, const AABB &p_bounds, RID p_only);
	void clear();
	static bool read(RID p_viewport, const Transform3D &p_eye, const Projection &p_projection, AABB &r_bounds, RID &r_only);
	~SlimeRoomView();
};
