#include "slime_air_view.h"

#include "core/object/class_db.h"
#include "core/os/mutex.h"
#include "servers/rendering/rendering_server.h"

namespace {
struct AirCapture {
	ObjectID owner;
	RID viewport;
	bool unshaded;
	int skips;
};
Mutex air_mutex;
HashMap<RID, AirCapture> captures;
} // namespace

void SlimeAirView::_bind_methods() {
	ClassDB::bind_method(D_METHOD("set_viewport", "viewport", "unshaded"), &SlimeAirView::set_viewport, DEFVAL(false));
	ClassDB::bind_method(D_METHOD("get_skips"), &SlimeAirView::get_skips);
}

void SlimeAirView::set_viewport(RID p_viewport, bool p_unshaded) {
	const RID next = p_viewport.is_valid() ? RenderingServer::get_singleton()->viewport_get_render_target(p_viewport) : RID();
	MutexLock lock(air_mutex);
	const AirCapture *old = captures.getptr(target);
	if (old && old->owner == get_instance_id()) {
		captures.erase(target);
	}
	target = next;
	if (target.is_valid()) {
		captures.insert(target, { get_instance_id(), p_viewport, p_unshaded, 0 });
	}
}

bool SlimeAirView::unshaded(RID p_viewport) {
	MutexLock lock(air_mutex);
	for (const auto &capture : captures) {
		if (capture.value.viewport == p_viewport) {
			return capture.value.unshaded;
		}
	}
	return false;
}

int SlimeAirView::get_skips() const {
	MutexLock lock(air_mutex);
	const AirCapture *item = captures.getptr(target);
	return item && item->owner == get_instance_id() ? item->skips : 0;
}

bool SlimeAirView::clear_color_only(RID p_target) {
	MutexLock lock(air_mutex);
	AirCapture *item = captures.getptr(p_target);
	if (!item) {
		return false;
	}
	++item->skips;
	return true;
}

SlimeAirView::~SlimeAirView() {
	set_viewport(RID());
}
