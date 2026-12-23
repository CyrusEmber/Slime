#include "slime_sun_shadows.h"

#include "core/object/class_db.h"
#include "core/os/mutex.h"
#include "servers/rendering/rendering_server.h"

namespace {
Mutex sun_mutex;
HashMap<RID, uint64_t> active_targets;
uint64_t next_generation = 0;
} // namespace

void SlimeSunShadows::_bind_methods() {
	ClassDB::bind_method(D_METHOD("set_enabled", "viewport", "enabled"), &SlimeSunShadows::set_enabled);
}

void SlimeSunShadows::set_enabled(RID p_viewport, bool p_enabled) {
	// Query the renderer before locking: it may be reading the previous generation.
	RID requested = p_enabled ? RenderingServer::get_singleton()->viewport_get_render_target(p_viewport) : RID();
	MutexLock lock(sun_mutex);
	const uint64_t *previous = active_targets.getptr(target);
	if (previous && *previous == generation) {
		active_targets.erase(target);
	}
	target = requested;
	if (target.is_valid()) {
		generation = ++next_generation;
		active_targets.insert(target, generation);
	}
}

uint64_t SlimeSunShadows::get_generation(RID p_target) {
	MutexLock lock(sun_mutex);
	const uint64_t *value = active_targets.getptr(p_target);
	return value ? *value : 0;
}

SlimeSunShadows::~SlimeSunShadows() {
	set_enabled(RID(), false);
}
