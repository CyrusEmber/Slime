#include "slime_activity_query.h"

#include "core/object/class_db.h"
#include "core/object/worker_thread_pool.h"
#include "core/os/os.h"
#include "core/os/thread.h"
#include "core/templates/hash_set.h"
#include "core/templates/local_vector.h"
#include "scene/3d/camera_3d.h"
#include "scene/3d/node_3d.h"
#include "scene/3d/physics/rigid_body_3d.h"
#include "scene/3d/skeleton_3d.h"
#include "scene/3d/visible_on_screen_notifier_3d.h"
#include "scene/main/viewport.h"

#if !defined(REAL_T_IS_DOUBLE) && (defined(__SSE2__) || defined(_M_X64))
#define SLIME_ACTIVITY_SSE2
#include <emmintrin.h>
#endif

namespace {
#ifdef SLIME_ACTIVITY_SSE2
// A 3-float Vector3 has no padding. Load four complete positions, never a
// fourth float from the last one. Keep the sum in Vector3::length_squared order.
_FORCE_INLINE_ __m128 squared(__m128 x, __m128 y, __m128 z, const Vector3 &p_origin) {
	x = _mm_sub_ps(_mm_set1_ps(p_origin.x), x);
	y = _mm_sub_ps(_mm_set1_ps(p_origin.y), y);
	z = _mm_sub_ps(_mm_set1_ps(p_origin.z), z);
	return _mm_add_ps(_mm_add_ps(_mm_mul_ps(x, x), _mm_mul_ps(y, y)), _mm_mul_ps(z, z));
}
#endif

struct ActivitySlices {
	const Vector3 *points;
	uint8_t *levels;
	Vector3 player;
	Vector3 eye;
	double near_sq;
	double far_sq;
	int size;
	int slices;
	Thread::ID *threads;
	bool vectorized;
	uint64_t *began;
	uint64_t *ended;

	static void run(void *p_data, uint32_t p_slice) {
		const ActivitySlices &job = *static_cast<ActivitySlices *>(p_data);
		const int begin = int64_t(job.size) * p_slice / job.slices;
		const int end = int64_t(job.size) * (p_slice + 1) / job.slices;
		job.threads[p_slice] = Thread::get_caller_id();
		if (job.began) {
			job.began[p_slice] = OS::get_singleton()->get_ticks_usec();
		}
		int i = begin;
#ifdef SLIME_ACTIVITY_SSE2
		if (job.vectorized) {
			static_assert(sizeof(Vector3) == 3 * sizeof(float));
			const __m128 near_limit = _mm_set1_ps(float(job.near_sq));
			const __m128 far_limit = _mm_set1_ps(float(job.far_sq));
			const bool same = job.player == job.eye;
			for (; i <= end - 4; i += 4) {
				const Vector3 *p = job.points + i;
				__m128 x = _mm_loadu_ps(&p[0].x);
				__m128 y = _mm_loadu_ps(&p[1].x);
				__m128 z = _mm_loadu_ps(&p[2].x);
				__m128 w = _mm_setr_ps(p[3].x, p[3].y, p[3].z, 0.0f);
				_MM_TRANSPOSE4_PS(x, y, z, w);
				__m128 d = squared(x, y, z, job.player);
				if (!same) {
					d = _mm_min_ps(d, squared(x, y, z, job.eye));
				}
				// A false <= comparison contributes one level, including NaN.
				const __m128i a = _mm_castps_si128(_mm_cmpnle_ps(d, near_limit));
				const __m128i b = _mm_castps_si128(_mm_cmpnle_ps(d, far_limit));
				const __m128i levels = _mm_sub_epi32(_mm_setzero_si128(), _mm_add_epi32(a, b));
				const __m128i words = _mm_packs_epi32(levels, levels);
				const int packed = _mm_cvtsi128_si32(_mm_packus_epi16(words, words));
				memcpy(job.levels + i, &packed, sizeof(packed));
			}
		}
#endif
		for (; i < end; ++i) {
			const Vector3 &point = job.points[i];
			const double d = MIN(point.distance_squared_to(job.player), point.distance_squared_to(job.eye));
			job.levels[i] = d <= job.near_sq ? 0 : (d <= job.far_sq ? 1 : 2);
		}
		if (job.ended) {
			job.ended[p_slice] = OS::get_singleton()->get_ticks_usec();
		}
	}
};
} // namespace

void SlimeActivityQuery::_bind_methods() {
	ClassDB::bind_method(D_METHOD("overlaps_clearance", "at", "current", "allow_exit", "locations", "clearance"),
			&SlimeActivityQuery::overlaps_clearance);
	ClassDB::bind_method(D_METHOD("actor_step", "actor", "view", "player", "urgent", "mode",
			"near_sq", "far_sq", "profile", "added_draw", "last_tick", "last_decision", "phase",
			"previous", "previous_visual"), &SlimeActivityQuery::actor_step);
	ClassDB::bind_method(D_METHOD("ordered_pickup", "space", "loose_order", "items", "indices", "distances",
			"center", "limit", "mask", "exclude"), &SlimeActivityQuery::ordered_pickup);
	ClassDB::bind_method(D_METHOD("ordered_food", "owner", "index", "center", "radius", "local", "output"),
			&SlimeActivityQuery::ordered_food);
	ClassDB::bind_method(D_METHOD("pickup_step", "items", "indices", "view", "delta", "special"), &SlimeActivityQuery::pickup_step);
	ClassDB::bind_method(D_METHOD("gait_step", "owner", "delta", "previous", "at", "facing", "turn",
			"body", "ground", "bound", "curl", "fore", "hop_phase"), &SlimeActivityQuery::gait_step);
	ClassDB::bind_method(D_METHOD("animal_leg", "rig", "hip", "contact", "twist", "release",
			"ankle_rest", "sole", "knee_rest", "bend"), &SlimeActivityQuery::animal_leg);
	ClassDB::bind_method(D_METHOD("weather_active", "receivers", "exposure", "water_level", "goal", "contact"), &SlimeActivityQuery::weather_active);
	ClassDB::bind_method(D_METHOD("weather_deposit", "air", "dt", "exposed", "wet", "snow", "liquid_only", "absorbed", "retention", "dry_rate", "capacity", "slides_off"), &SlimeActivityQuery::weather_deposit);
	ClassDB::bind_method(D_METHOD("animal_steer", "offset", "heading", "speed", "turn_speed", "pace", "acceleration", "turn_rate", "delta", "ramp"), &SlimeActivityQuery::animal_steer);
	ClassDB::bind_method(D_METHOD("pickup_hulls", "body", "pose", "size", "inputs", "base", "requests", "hulls"), &SlimeActivityQuery::pickup_hulls);
	ClassDB::bind_method(D_METHOD("pickup_probes", "body", "pose", "dims", "offsets", "shares", "requests", "samples", "settings", "level", "gravity", "mass_scale", "area_scale"), &SlimeActivityQuery::pickup_probes);
	ClassDB::bind_method(D_METHOD("first_hit", "space", "segments", "mask", "exclude"), &SlimeActivityQuery::first_hit);
	ClassDB::bind_method(D_METHOD("arm_limits", "space", "ray", "probe", "arms", "margin"), &SlimeActivityQuery::arm_limits);
	ClassDB::bind_method(D_METHOD("classify", "points", "player", "eye", "near_sq", "far_sq", "parallel"), &SlimeActivityQuery::classify);
	ClassDB::bind_method(D_METHOD("view_levels", "nodes", "notifiers", "player", "eye", "near_sq", "far_sq"), &SlimeActivityQuery::view_levels);
	ClassDB::bind_method(D_METHOD("screen_changes", "camera", "nodes", "heights", "counts", "levels", "down", "up"), &SlimeActivityQuery::screen_changes);
	ClassDB::bind_method(D_METHOD("waking_points", "points", "frame", "player", "eye", "camera", "far_sq", "margin"), &SlimeActivityQuery::waking_points);
	ClassDB::bind_method(D_METHOD("get_threads_used"), &SlimeActivityQuery::get_threads_used);
	ClassDB::bind_method(D_METHOD("set_vectorized", "enabled"), &SlimeActivityQuery::set_vectorized);
	ClassDB::bind_method(D_METHOD("has_simd"), &SlimeActivityQuery::has_simd);
	ClassDB::bind_method(D_METHOD("set_timed", "enabled"), &SlimeActivityQuery::set_timed);
	ClassDB::bind_method(D_METHOD("get_timing"), &SlimeActivityQuery::get_timing);
	ClassDB::bind_method(D_METHOD("mobile_indices", "bodies"), &SlimeActivityQuery::mobile_indices);
	ClassDB::bind_method(D_METHOD("active_indices", "bodies", "settled", "eye", "eye_sq", "player", "player_sq", "upper"), &SlimeActivityQuery::active_indices);
	ClassDB::bind_method(D_METHOD("all_frozen", "bodies"), &SlimeActivityQuery::all_frozen);
	ClassDB::bind_method(D_METHOD("detached_indices", "seated", "loose"), &SlimeActivityQuery::detached_indices);
	ClassDB::bind_method(D_METHOD("nearby_visitors", "nodes", "origin", "radius_squared"), &SlimeActivityQuery::nearby_visitors);
	ClassDB::bind_method(D_METHOD("nearest_peers", "nodes", "radius"), &SlimeActivityQuery::nearest_peers);
}

// Direct-space queries stay on the caller's physics step. Reuse the filter
// within this call only. Do not retain collision objects or cache results.
Dictionary SlimeActivityQuery::first_hit(PhysicsDirectSpaceState3D *p_space, const PackedVector3Array &p_segments, uint32_t p_mask, const TypedArray<RID> &p_exclude) {
	ERR_FAIL_NULL_V(p_space, Dictionary());
	ERR_FAIL_COND_V(p_segments.size() % 2 != 0, Dictionary());
	PhysicsDirectSpaceState3D::RayParameters ray;
	ray.collision_mask = p_mask;
	for (int i = 0; i < p_exclude.size(); ++i) {
		ray.exclude.insert(p_exclude[i]);
	}
	for (int i = 0; i < p_segments.size(); i += 2) {
		ray.from = p_segments[i];
		ray.to = p_segments[i + 1];
		PhysicsDirectSpaceState3D::RayResult hit;
		if (p_space->intersect_ray(ray, hit)) {
			Dictionary out;
			out["index"] = i / 2;
			out["position"] = hit.position;
			out["normal"] = hit.normal;
			out["rid"] = hit.rid;
			out["shape"] = hit.shape;
			return out;
		}
	}
	return Dictionary();
}

PackedFloat64Array SlimeActivityQuery::arm_limits(PhysicsDirectSpaceState3D *p_space, const Ref<PhysicsRayQueryParameters3D> &p_ray, const Ref<PhysicsShapeQueryParameters3D> &p_probe, const PackedVector3Array &p_arms, double p_margin) {
	ERR_FAIL_COND_V(!p_space || p_ray.is_null() || p_probe.is_null(), PackedFloat64Array());
	auto ray = p_ray->get_parameters();
	auto probe = p_probe->get_parameters();
	PackedFloat64Array limits;
	limits.resize(p_arms.size());
	double *out = limits.ptrw();
	for (int i = 0; i < p_arms.size(); ++i) {
		probe.motion = p_arms[i];
		ray.to = ray.from + probe.motion;
		PhysicsDirectSpaceState3D::RayResult hit;
		const bool blocked = p_space->intersect_ray(ray, hit);
		real_t safe = 1, unsafe = 1;
		ERR_FAIL_COND_V(!p_space->cast_motion(probe, safe, unsafe), PackedFloat64Array());
		double limit = double(safe) * probe.motion.length();
		if (blocked) {
			limit = MIN(limit, MAX(0.0, probe.transform.origin.distance_to(hit.position) - p_margin));
		}
		out[i] = limit;
	}
	return limits;
}

// Presentation only. Read live transforms and notifier state in the owner's
// original main-thread phase. Missing notifiers request one conservative pass.
PackedByteArray SlimeActivityQuery::view_levels(const Array &p_nodes, const Array &p_notifiers, Vector3 p_player, Vector3 p_eye, double p_near_sq, double p_far_sq) const {
	ERR_FAIL_COND_V(!Thread::is_main_thread() || p_nodes.size() != p_notifiers.size(), PackedByteArray());
	enum { FULL, MEDIUM, FAR_RANGE, BACKGROUND, DORMANT };
	PackedByteArray levels;
	levels.resize(p_nodes.size());
	uint8_t *out = levels.ptrw();
	for (int i = 0; i < p_nodes.size(); ++i) {
		Node3D *node = Object::cast_to<Node3D>(p_nodes[i].get_validated_object());
		if (!node || !node->is_inside_tree() || !node->is_visible_in_tree()) {
			out[i] = DORMANT;
			continue;
		}
		const Vector3 at = node->get_global_position();
		const double d = MIN(at.distance_squared_to(p_player), at.distance_squared_to(p_eye));
		if (d <= p_near_sq) {
			out[i] = FULL;
		} else {
			auto *notifier = Object::cast_to<VisibleOnScreenNotifier3D>(p_notifiers[i].get_validated_object());
			out[i] = notifier && !notifier->is_on_screen() ? BACKGROUND : (d <= p_far_sq ? MEDIUM : FAR_RANGE);
		}
	}
	return levels;
}

// Preserve Camera3D's projection, near-plane and ruler calculations, including
// viewport stretch and off-axis cameras. Return only changes to the caller.
PackedInt32Array SlimeActivityQuery::screen_changes(Camera3D *p_camera, const Array &p_nodes, const PackedFloat64Array &p_heights,
		const PackedByteArray &p_counts, const PackedByteArray &p_levels, const PackedFloat64Array &p_down, const PackedFloat64Array &p_up) const {
	PackedInt32Array result;
	ERR_FAIL_COND_V(!Thread::is_main_thread() || !p_camera || !p_camera->is_inside_tree(), result);
	const int count = p_nodes.size();
	ERR_FAIL_COND_V(count != p_heights.size() || count != p_counts.size() || count != p_levels.size() || p_down.size() != p_up.size(), result);
	const double viewport_height = p_camera->get_viewport()->get_visible_rect().size.height;
	if (viewport_height <= 0.0) {
		return result;
	}
	const Vector3 up = p_camera->get_global_basis().get_column(1).normalized();
	for (int i = 0; i < count; ++i) {
		Node3D *node = Object::cast_to<Node3D>(p_nodes[i].get_validated_object());
		if (!node || !node->is_inside_tree() || !node->is_visible_in_tree() || !node->can_process()) {
			continue;
		}
		const int levels = p_counts[i];
		int next = p_levels[i];
		if (next >= levels || levels > p_down.size() + 1) {
			continue;
		}
		const Transform3D transform = node->get_global_transform();
		const Vector3 center = transform.xform(Vector3(0, p_heights[i] * 0.5, 0));
		if (p_camera->is_position_behind(center)) {
			continue;
		}
		const Vector3 span = up * transform.basis.get_column(1).length() * p_heights[i];
		const double fraction = p_camera->unproject_position(center).distance_to(p_camera->unproject_position(center + span)) / viewport_height;
		while (next + 1 < levels && fraction < p_down[next]) {
			++next;
		}
		while (next > 0 && fraction > p_up[next - 1]) {
			--next;
		}
		if (next != p_levels[i]) {
			result.push_back(i);
			result.push_back(next);
		}
	}
	return result;
}

// Keep jobs in their original order. Query the live camera once, avoiding a
// Plane Variant for each face of each site. No references survive this call.
PackedInt32Array SlimeActivityQuery::waking_points(const PackedVector3Array &p_points, const Transform3D &p_frame, Vector3 p_player, Vector3 p_eye, Camera3D *p_camera, double p_far_sq, double p_margin) const {
	ERR_FAIL_COND_V(!Thread::is_main_thread(), PackedInt32Array());
	const Vector<Plane> planes = p_camera && p_camera->is_inside_tree() ? p_camera->get_frustum() : Vector<Plane>();
	PackedInt32Array awake;
	for (int i = 0; i < p_points.size(); ++i) {
		const Vector3 point = p_frame.xform(p_points[i]);
		if (point.distance_squared_to(p_player) <= p_far_sq || point.distance_squared_to(p_eye) <= p_far_sq) {
			awake.append(i);
			continue;
		}
		if (!p_eye.is_finite()) {
			continue;
		}
		bool outside = false;
		for (const Plane &plane : planes) {
			if (plane.distance_to(point) > p_margin) {
				outside = true;
				break;
			}
		}
		if (!outside) {
			awake.append(i);
		}
	}
	return awake;
}

bool SlimeActivityQuery::has_simd() const {
#ifdef SLIME_ACTIVITY_SSE2
	return true;
#else
	return false;
#endif
}

// Main thread only. The input can change ownership outside this call. Return
// indices in loose-array order and never retain a body across physics steps.
PackedInt32Array SlimeActivityQuery::mobile_indices(const Array &p_bodies) const {
	PackedInt32Array indices;
	for (int i = 0; i < p_bodies.size(); ++i) {
		const RigidBody3D *body = Object::cast_to<RigidBody3D>(p_bodies[i].get_validated_object());
		if (body && !body->is_freeze_enabled()) {
			indices.append(i);
		}
	}
	return indices;
}

// A script owner explicitly marks inert bodies after a completed rest transition.
// Wake on the first changed input. Keep heights in double just like GDScript.
PackedInt32Array SlimeActivityQuery::active_indices(const Array &p_bodies, const Dictionary &p_settled, const Vector3 &p_eye, double p_eye_sq, const Vector3 &p_player, double p_player_sq, double p_upper) const {
	PackedInt32Array indices;
	for (int i = 0; i < p_bodies.size(); ++i) {
		const RigidBody3D *body = Object::cast_to<RigidBody3D>(p_bodies[i].get_validated_object());
		if (!body || body->is_freeze_enabled()) {
			continue;
		}
		if (body->is_sleeping() && body->is_inside_tree()) {
			const Variant *value = p_settled.getptr(p_bodies[i]);
			if (value && value->get_type() == Variant::VECTOR4) {
				const Vector4 saved = *value;
				const Vector3 at = body->get_global_position();
				if (at == Vector3(saved.x, saved.y, saved.z) && double(at.y) - saved.w > p_upper &&
						at.distance_squared_to(p_eye) >= p_eye_sq && at.distance_squared_to(p_player) >= p_player_sq) {
					continue;
				}
			}
		}
		indices.append(i);
	}
	return indices;
}

// Coarse pass only. Keep tree order and leave exact ranges, sight rays and
// danger to each observer. Never retain nodes between simulation phases.
Array SlimeActivityQuery::nearby_visitors(const Array &p_nodes, const Vector3 &p_origin, real_t p_radius_squared) const {
	Array matches;
	for (int i = 0; i < p_nodes.size(); ++i) {
		Node3D *node = Object::cast_to<Node3D>(p_nodes[i].get_validated_object());
		if (node && node->is_inside_tree() && node->get_global_position().distance_squared_to(p_origin) <= p_radius_squared) {
			matches.append(p_nodes[i]);
		}
	}
	return matches;
}

// Local positions are stationary during the herd's observation and warning
// passes. Visit each visible pair once. Strict improvement preserves the
// earliest member on equal distances for both sides of every pair.
PackedInt32Array SlimeActivityQuery::nearest_peers(const Array &p_nodes, real_t p_radius) const {
	struct Peer {
		Vector3 at;
		real_t best = 0;
		int index = -1;
	};
	PackedInt32Array result;
	result.resize(p_nodes.size());
	result.fill(-1);
	int32_t *nearest = result.ptrw();
	LocalVector<Peer> peers;
	peers.reserve(p_nodes.size());
	for (int i = 0; i < p_nodes.size(); ++i) {
		Node3D *node = Object::cast_to<Node3D>(p_nodes[i].get_validated_object());
		if (!node || !node->is_visible()) {
			continue;
		}
		Peer next = { node->get_position(), p_radius, i };
		for (Peer &other : peers) {
			real_t gap = next.at.distance_to(other.at);
			if (gap < next.best) {
				next.best = gap;
				nearest[i] = other.index;
			}
			if (gap < other.best) {
				other.best = gap;
				nearest[other.index] = i;
			}
		}
		peers.push_back(next);
	}
	return result;
}

// Called only after an inventory edit or a change of body state. A released
// body may still be in the loose list. Revalidate both conditions together.
PackedInt32Array SlimeActivityQuery::detached_indices(const Array &p_seated, const Array &p_loose) const {
	HashSet<const Object *> loose;
	loose.reserve(p_loose.size());
	for (int i = 0; i < p_loose.size(); ++i) {
		const Object *object = p_loose[i].get_validated_object();
		if (object) {
			loose.insert(object);
		}
	}
	PackedInt32Array indices;
	for (int i = 0; i < p_seated.size(); ++i) {
		const RigidBody3D *body = Object::cast_to<RigidBody3D>(p_seated[i].get_validated_object());
		if (!body || !body->is_freeze_enabled() || !loose.has(body)) {
			indices.append(i);
		}
	}
	return indices;
}

bool SlimeActivityQuery::all_frozen(const Array &p_bodies) const {
	for (int i = 0; i < p_bodies.size(); ++i) {
		const RigidBody3D *body = Object::cast_to<RigidBody3D>(p_bodies[i].get_validated_object());
		if (!body || !body->is_freeze_enabled()) {
			return false;
		}
	}
	return true;
}

PackedByteArray SlimeActivityQuery::classify(const PackedVector3Array &p_points, Vector3 p_player, Vector3 p_eye, double p_near_sq, double p_far_sq, bool p_parallel) {
	threads_used = 0;
	const uint64_t start = timed ? OS::get_singleton()->get_ticks_usec() : 0;
	if (timed) {
		last_timing = Dictionary();
	}
	PackedByteArray levels;
	const int count = p_points.size();
	if (count == 0) {
		return levels;
	}
	levels.resize(count);
	WorkerThreadPool *pool = WorkerThreadPool::get_singleton();
	Thread::ID threads[32];
	const int slices = p_parallel && pool->get_thread_count() > 1 ? MIN(32, count) : 1;
	uint64_t began[32], ended[32];
	const bool simd = vectorized && count >= 4 && has_simd() && p_near_sq <= p_far_sq &&
			double(float(p_near_sq)) == p_near_sq && double(float(p_far_sq)) == p_far_sq;
	ActivitySlices job{ p_points.ptr(), levels.ptrw(), p_player, p_eye, p_near_sq, p_far_sq, count, slices, threads,
		simd, timed ? began : nullptr, timed ? ended : nullptr };
	const uint64_t ready = timed ? OS::get_singleton()->get_ticks_usec() : 0;
	uint64_t queued = ready;
	if (slices == 1) {
		ActivitySlices::run(&job, 0);
	} else {
		const auto group = pool->add_native_group_task(ActivitySlices::run, &job, slices, -1, true, "World activity");
		if (timed) {
			queued = OS::get_singleton()->get_ticks_usec();
		}
		pool->wait_for_group_task_completion(group);
	}
	for (int i = 0; i < slices; ++i) {
		int j = 0;
		while (j < i && threads[j] != threads[i]) {
			++j;
		}
		threads_used += int(j == i);
	}
	if (timed) {
		const uint64_t joined = OS::get_singleton()->get_ticks_usec();
		uint64_t first = began[0], last = ended[0];
		for (int i = 1; i < slices; ++i) {
			first = MIN(first, began[i]);
			last = MAX(last, ended[i]);
		}
		last_timing["prepare_us"] = ready - start;
		last_timing["enqueue_us"] = queued - ready;
		last_timing["span_us"] = last - first;
		last_timing["join_us"] = slices > 1 ? joined - queued : 0;
		last_timing["total_us"] = joined - start;
		last_timing["simd"] = simd && count / slices >= 4;
	}
	return levels;
}
