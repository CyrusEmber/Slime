#pragma once

#include "core/object/ref_counted.h"
#include "core/templates/rid.h"

// Solely for the air attachment viewport whose compositor clears the opaque
// colour before transparency. Its depth and transparent draws stay intact.
class SlimeAirView : public RefCounted {
	GDCLASS(SlimeAirView, RefCounted);
	RID target;

protected:
	static void _bind_methods();

public:
	void set_viewport(RID p_viewport, bool p_unshaded = false);
	static bool unshaded(RID p_viewport);
	int get_skips() const;
	static bool clear_color_only(RID p_target);
	~SlimeAirView();
};
