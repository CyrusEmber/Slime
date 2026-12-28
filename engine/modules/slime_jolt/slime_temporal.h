#pragma once

#include "core/math/transform_3d.h"
#include "core/object/ref_counted.h"
#include "core/templates/rid.h"

// History belongs to a render target. A cut must never reset a second viewport.
class SlimeTemporal : public RefCounted {
	GDCLASS(SlimeTemporal, RefCounted);

	RID target;
	uint64_t owner = 0;

protected:
	static void _bind_methods();

public:
	void attach(RID p_viewport);
	void invalidate();
	int64_t get_reset_count() const;
	static void cut(RID p_target);
	static bool consume(RID p_target, const Transform3D &p_previous, const Transform3D &p_current, bool p_projection_jump);
	~SlimeTemporal();
};
