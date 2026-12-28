#include "slime_temporal.h"

#include "core/object/class_db.h"
#include "core/os/mutex.h"
#include "servers/rendering/rendering_server.h"

namespace {
struct History {
	uint64_t owner = 0;
	int64_t resets = 0;
	bool pending = true;
};
Mutex history_mutex;
HashMap<RID, History> histories;
uint64_t next_owner = 0;
} // namespace

void SlimeTemporal::_bind_methods() {
	ClassDB::bind_method(D_METHOD("attach", "viewport"), &SlimeTemporal::attach);
	ClassDB::bind_method(D_METHOD("invalidate"), &SlimeTemporal::invalidate);
	ClassDB::bind_method(D_METHOD("get_reset_count"), &SlimeTemporal::get_reset_count);
}

void SlimeTemporal::attach(RID p_viewport) {
	// Never call the rendering server while holding its reader lock.
	const RID next = p_viewport.is_valid() ? RenderingServer::get_singleton()->viewport_get_render_target(p_viewport) : RID();
	MutexLock lock(history_mutex);
	const History *previous = histories.getptr(target);
	if (previous && previous->owner == owner) {
		histories.erase(target);
	}
	target = next;
	if (target.is_valid()) {
		owner = ++next_owner;
		histories.insert(target, History{ owner });
	}
}

void SlimeTemporal::invalidate() {
	MutexLock lock(history_mutex);
	History *history = histories.getptr(target);
	if (history && history->owner == owner) {
		history->pending = true;
	}
}

int64_t SlimeTemporal::get_reset_count() const {
	MutexLock lock(history_mutex);
	const History *history = histories.getptr(target);
	return history && history->owner == owner ? history->resets : 0;
}

void SlimeTemporal::cut(RID p_target) {
	MutexLock lock(history_mutex);
	History *history = histories.getptr(p_target);
	if (history) {
		history->pending = true;
	}
}

bool SlimeTemporal::consume(RID p_target, const Transform3D &p_previous, const Transform3D &p_current, bool p_projection_jump) {
	MutexLock lock(history_mutex);
	History *history = histories.getptr(p_target);
	if (!history) {
		return false;
	}
	// Use the transforms actually rendered. A physics-frame comparison would miss late cuts.
	if (history->pending || p_projection_jump || p_current.origin.distance_squared_to(p_previous.origin) > 16.0f ||
			p_previous.basis.get_column(2).dot(p_current.basis.get_column(2)) < 0.707107f ||
			p_previous.basis.get_column(1).dot(p_current.basis.get_column(1)) < 0.707107f) {
		history->pending = false;
		history->resets++;
		return true;
	}
	return false;
}

SlimeTemporal::~SlimeTemporal() {
	attach(RID());
}
