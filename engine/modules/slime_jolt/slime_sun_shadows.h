#pragma once

#include "core/object/ref_counted.h"
#include "core/templates/rid.h"

// One lease per gameplay viewport. Rendering resources stay on the render thread.
class SlimeSunShadows : public RefCounted {
	GDCLASS(SlimeSunShadows, RefCounted);

	RID target;
	uint64_t generation = 0;

protected:
	static void _bind_methods();

public:
	void set_enabled(RID p_viewport, bool p_enabled);
	static uint64_t get_generation(RID p_target);
	~SlimeSunShadows();
};
