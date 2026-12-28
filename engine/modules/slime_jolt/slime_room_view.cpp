#include "slime_room_view.h"

#include "core/object/class_db.h"
#include "core/os/mutex.h"

namespace {
struct RoomCandidates {
	Transform3D eye;
	Projection projection;
	AABB bounds;
	RID only;
	uint64_t serial;
};
Mutex room_mutex;
HashMap<RID, RoomCandidates> room_views;
uint64_t room_serial = 0;
} // namespace

void SlimeRoomView::_bind_methods() {
	ClassDB::bind_method(D_METHOD("publish", "viewport", "eye", "projection", "bounds", "only"), &SlimeRoomView::publish, DEFVAL(RID()));
	ClassDB::bind_method(D_METHOD("clear"), &SlimeRoomView::clear);
}

void SlimeRoomView::publish(RID p_viewport, const Transform3D &p_eye, const Projection &p_projection, const AABB &p_bounds, RID p_only) {
	if (viewport != p_viewport) {
		clear();
	}
	MutexLock lock(room_mutex);
	viewport = p_viewport;
	if (viewport.is_valid()) {
		serial = ++room_serial;
		room_views.insert(viewport, { p_eye, p_projection, p_bounds, p_only, serial });
	}
}

void SlimeRoomView::clear() {
	MutexLock lock(room_mutex);
	const RoomCandidates *set = room_views.getptr(viewport);
	if (set && set->serial == serial) {
		room_views.erase(viewport);
	}
	viewport = RID();
}

bool SlimeRoomView::read(RID p_viewport, const Transform3D &p_eye, const Projection &p_projection, AABB &r_bounds, RID &r_only) {
	MutexLock lock(room_mutex);
	const RoomCandidates *set = room_views.getptr(p_viewport);
	if (!set || !set->eye.is_equal_approx(p_eye) || !set->bounds.has_point(p_eye.origin)) {
		return false;
	}
	for (int i = 0; i < 4; ++i) {
		if (!set->projection[i].is_equal_approx(p_projection[i])) {
			return false;
		}
	}
	r_bounds = set->bounds;
	r_only = set->only;
	return true;
}

SlimeRoomView::~SlimeRoomView() {
	clear();
}
