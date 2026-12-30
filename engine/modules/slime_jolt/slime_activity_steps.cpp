#include "slime_activity_query.h"
#include "slime_ecs.h"

#include "core/config/engine.h"
#include "core/object/script_instance.h"
#include "core/os/os.h"
#include "core/templates/local_vector.h"
#include "scene/3d/camera_3d.h"
#include "scene/3d/physics/rigid_body_3d.h"
#include "scene/3d/skeleton_3d.h"
#include "scene/3d/visible_on_screen_notifier_3d.h"
#include "scene/resources/curve.h"

namespace {
Variant read_field(ScriptInstance *script, const StringName &name) {
	Variant result;
	script->get(name, result);
	return result;
}

ScriptInstance *script_of(const Variant &value) {
	Object *object = value.get_validated_object();
	return object ? object->get_script_instance() : nullptr;
}

// Match Schedule.Level, ActorLOD.Mode and Schedule.due. Selecting a decision
// never advances the actual delivery tick.
enum Level { FULL, MEDIUM, FAR, BACKGROUND, DORMANT };
enum Mode { LEGACY, ACTIVE, PAUSABLE };
enum Step { NEARBY = 1, DECIDE = 2, POSE = 4, REFRESH = 8 };

bool scheduled(int64_t tick, int phase, int hz, int rate) {
	return hz > 0 && (hz >= rate || ((tick + phase) * hz) % rate < hz);
}

template <typename Rate>
Vector4i actor_schedule(Node3D *actor, Vector3 eye, int64_t tick, Vector3 player, bool urgent, int mode,
		double near_sq, double far_sq, Rate rate_for, int64_t last_tick,
		int64_t last_decision, int phase, int previous, int previous_visual, bool visibility_known,
		bool has_camera, ScriptInstance *camera = nullptr, int64_t added_draw = 0) {
	// x/y are simulation and visible levels, z is the pose rate tier even
	// when hidden. Flags in w match ActorLOD.Step.
	auto *notifier = Object::cast_to<VisibleOnScreenNotifier3D>(actor);
	ERR_FAIL_NULL_V(notifier, Vector4i());
	const Vector3 point = actor->get_global_position();
	const double player_sq = point.distance_squared_to(player);
	const double eye_sq = point.distance_squared_to(eye);
	const double distance = MIN(player_sq, eye_sq);
	const bool gap = last_tick != tick - 1;
	const bool available = last_decision != tick;
	const bool close = distance <= near_sq;
	if (close || urgent) {
		return Vector4i(FULL, FULL, -1, (close ? NEARBY : 0) | (available ? DECIDE : 0) | POSE | REFRESH);
	}
	if (camera) {
		visibility_known = bool(read_field(camera, SNAME("visibility_known"))) &&
				int64_t(read_field(camera, SNAME("draw"))) > added_draw;
		has_camera = mode != LEGACY && int64_t(read_field(camera, SNAME("camera_id")));
	}
	const bool hidden = visibility_known && !notifier->is_on_screen();
	const double pose_distance = mode != LEGACY && has_camera ? eye_sq : distance;
	const int base = pose_distance <= far_sq ? MEDIUM : FAR;
	const int visual = hidden ? BACKGROUND : base;
	int level = mode == LEGACY ? base : (player_sq <= far_sq ? MEDIUM : FAR);
	if (hidden) {
		level = mode == PAUSABLE && distance > far_sq ? DORMANT : BACKGROUND;
	}
	if (level == DORMANT) {
		return Vector4i(level, visual, base, 0);
	}
	const int rate = Engine::get_singleton()->get_physics_ticks_per_second();
	const bool due = available && (gap || level < previous || scheduled(tick, phase, rate_for(false, level), rate));
	int flags = due ? DECIDE : 0;
	if (!hidden) {
		if (gap || visual < previous_visual) {
			flags |= POSE | REFRESH;
		} else if (tick != -1 && scheduled(tick, phase, rate_for(true, base), rate)) {
			flags |= POSE;
		}
	}
	return Vector4i(level, visual, base, flags);
}
} // namespace

Vector4i SlimeActivityQuery::actor_step(Node3D *actor, Object *view, Vector3 player, bool urgent, int mode,
		double near_sq, double far_sq, const Dictionary &profile, int64_t added_draw, int64_t last_tick,
		int64_t last_decision, int phase, int previous, int previous_visual) const {
	ERR_FAIL_COND_V(!view || !view->get_script_instance(), Vector4i());
	ScriptInstance *camera = view->get_script_instance();
	auto rate_for = [&](bool pose, int level) -> int {
		const Array rates = profile[pose ? SNAME("pose") : SNAME("routine")];
		ERR_FAIL_INDEX_V(level, rates.size(), 0);
		return rates[level];
	};
	return actor_schedule(actor, read_field(camera, SNAME("eye")), read_field(camera, SNAME("tick")),
			player, urgent, mode, near_sq, far_sq, rate_for, last_tick, last_decision, phase, previous,
			previous_visual, false, false, camera, added_draw);
}

const SlimeECS::Slot *SlimeECS::actor_slot(const Query *q, int64_t id, Node3D *actor) const {
	if (!actors.query || !q || (q->all & actors.mask) != actors.mask || !alive(id) || !actor || !actor->is_inside_tree() || !actor->get_parent()) {
		return nullptr;
	}
	const Slot &slot = slots[uint32_t(id)];
	const Archetype &a = layouts[slot.group];
	if (!q->matches(a.mask)) {
		return nullptr;
	}
	const Chunk &chunk = a.blocks[slot.row / block_size];
	const int row = slot.row % block_size;
	if (chunk.columns[a.index[actors.host]].ints[row] != int64_t(actor->get_parent()->get_instance_id()) ||
			chunk.columns[a.index[actors.notifier]].ints[row] != int64_t(actor->get_instance_id())) {
		return nullptr;
	}
	return &slot;
}

Vector4i SlimeECS::step_actor(int64_t query, int64_t id, Node3D *actor, Vector3 eye, int64_t tick, bool visibility_known,
		bool has_camera, Vector3 player, bool urgent, int mode, int64_t last_tick,
		int64_t last_decision, int previous, int previous_visual) const {
	const Vector4i invalid(-1, -1, -1, 0);
	const Slot *slot = query == actors.query ? actor_slot(queries.getptr(query), id, actor) : nullptr;
	if (!slot) {
		return invalid;
	}
	const Archetype &a = layouts[slot->group];
	const Chunk &chunk = a.blocks[slot->row / block_size];
	const int row = slot->row % block_size;
	const int64_t offset = chunk.columns[a.index[actors.phase]].ints[row];
	if (offset < 0 || offset >= 60) {
		return invalid;
	}
	auto rate_for = [&](bool pose, int level) { return pose ? actors.pose[level] : actors.routine[level]; };
	return actor_schedule(actor, eye, tick, player, urgent, mode, actors.near_sq, actors.far_sq, rate_for, last_tick,
			last_decision, offset, previous, previous_visual, visibility_known, has_camera);
}

Vector4i SlimeECS::step_actor_clocks(int64_t query, int64_t id, Node3D *actor, Vector3 eye, int64_t tick, bool visibility_known,
		bool has_camera, Vector3 player, bool urgent, int mode, int64_t last_tick,
		int previous, int previous_visual, double delta, Array output) {
	const Vector4i invalid(-1, -1, -1, 0);
	const Query *q = queries.getptr(query);
	const Slot *slot = actor_slot(q, id, actor);
	if (!slot || !Math::is_finite(delta) || delta < 0 || output.size() != 1 || output.is_read_only() || output.is_typed()) {
		return invalid;
	}
	const int decision = q->decision, elapsed = q->elapsed;
	if (decision < 0 || elapsed < 0) {
		return invalid;
	}
	const Archetype &a = layouts[slot->group];
	Chunk &chunk = layouts[slot->group].blocks[slot->row / block_size];
	const int row = slot->row % block_size;
	const int64_t phase = chunk.columns[a.index[actors.phase]].ints[row];
	if (phase < 0 || phase >= 60) {
		return invalid;
	}
	const int64_t last = chunk.columns[a.index[decision]].ints[row];
	auto rate_for = [&](bool pose, int level) { return pose ? actors.pose[level] : actors.routine[level]; };
	const Vector4i result = actor_schedule(actor, eye, tick, player, urgent, mode, actors.near_sq, actors.far_sq,
			rate_for, last_tick, last, phase, previous, previous_visual, visibility_known, has_camera);
	Column &clock = chunk.columns[a.index[elapsed]];
	const double total = (result.w & REFRESH) ? delta : clock.reals[row] + delta;
	if (!Math::is_finite(total)) {
		return invalid;
	}
	clock.set(row, result.y == BACKGROUND || (result.w & POSE) ? 0.0 : total);
	if (result.w & POSE) {
		output[0] = total;
	}
	return result;
}

// -1 rejects the binding, 2 requests the full schedule without consuming time.
// A near pose consumes this step's delta directly. Selection is still pending.
int SlimeECS::near_actor(int64_t query, int64_t id, Node3D *actor, int64_t tick, Vector3 player) {
	const Query *q = queries.getptr(query);
	const Slot *slot = actor_slot(q, id, actor);
	if (!slot || q->decision < 0 || q->elapsed < 0) {
		return -1;
	}
	if (!(actor->get_global_position().distance_squared_to(player) <= actors.near_sq)) {
		return 2;
	}
	Archetype &a = layouts[slot->group];
	Chunk &chunk = a.blocks[slot->row / block_size];
	const int row = slot->row % block_size;
	const int64_t phase = chunk.columns[a.index[actors.phase]].ints[row];
	if (phase < 0 || phase >= 60) {
		return -1;
	}
	Column &clock = chunk.columns[a.index[q->elapsed]];
	if (clock.reals[row] != 0.0) {
		clock.set(row, 0.0);
	}
	return chunk.columns[a.index[q->decision]].ints[row] != tick;
}

// Return the start of the decision interval on the same clock as Time.get_ticks_usec().
// A rejected write leaves both the row and the caller's timing untouched.
int64_t SlimeECS::begin_actor_decision(int64_t query, int64_t id, Node3D *actor, int64_t tick) {
	const Query *q = queries.getptr(query);
	const Slot *slot = actor_slot(q, id, actor);
	if (!slot || q->delivered < 0) {
		return -1;
	}
	assign(*slot, q->delivered, tick);
	return OS::get_singleton()->get_ticks_usec();
}

// The script still commits the pose, trails and landing in that order.
bool SlimeECS::step_flight(int64_t query, int64_t id, Node3D *host, const Ref<Curve3D> &route, Camera3D *camera,
		double time, bool seek, double offset, double speed, double landing, double margin, Array output) {
	const Query *q = queries.getptr(query);
	if (!q || !alive(id) || !host || !host->is_inside_tree() || route.is_null() || (camera && !camera->is_inside_tree()) ||
			output.size() != 6 || output.is_typed() || output.is_read_only() ||
			!Math::is_finite(time) || !Math::is_finite(offset) || !Math::is_finite(speed) ||
			!Math::is_finite(landing) || !Math::is_finite(margin) || (!seek && time < 0.0)) {
		return false;
	}
	const Slot &s = slots[uint32_t(id)];
	Archetype &a = layouts[s.group];
	const int view = q->view, clock = q->flight;
	if (view < 0 || clock < 0 || !q->matches(a.mask)) {
		return false;
	}
	Chunk &chunk = a.blocks[s.row / block_size];
	const int row = s.row % block_size;
	if (chunk.columns[a.index[view]].ints[row] != int64_t(host->get_instance_id())) {
		return false;
	}
	Column &elapsed = chunk.columns[a.index[clock]];
	const double seconds = seek ? time : elapsed.reals[row] + time;
	const double length = route->get_baked_length();
	const double travel = offset + seconds * speed;
	if (!Math::is_finite(travel) || !(length > 0.0)) {
		return false;
	}
	const double distance = MIN(length, travel);
	const Vector3 at = route->sample_baked(distance);
	const Vector3 relative = camera ? host->get_global_transform().xform(at) - camera->get_global_position() : Vector3();
	const double range = relative.length();
	const double depth = camera ? -relative.dot(camera->get_global_basis().get_column(2)) : 0.0;
	const bool hidden = !seek && camera && range > landing && (depth < -margin || depth > camera->get_far() + margin);
	elapsed.set(row, seconds);
	output[0] = seconds;
	output[1] = distance;
	output[2] = length - distance;
	output[3] = at;
	output[4] = range;
	if (hidden) {
		output[5] = Variant();
	} else {
		output[5] = route->sample_baked(MIN(distance + 2.0, length)) - route->sample_baked(MAX(0.0, distance - 2.0));
	}
	return true;
}

// Read the existing SpatialIndex buckets directly. Do not build a second
// roster or modify player sampling, BVH warmup or scheduling state.
Vector3i SlimeActivityQuery::ordered_food(Node3D *owner, Object *index, Vector3 center, double radius,
		bool local, Array output) const {
	Vector3i work; // cells, spatial candidates, membership probes
	ERR_FAIL_COND_V(!owner || !index || !output.is_empty() || output.is_read_only(), work);
	ScriptInstance *resource = owner->get_script_instance();
	ScriptInstance *grid = index->get_script_instance();
	ERR_FAIL_COND_V(!resource || !grid || read_field(resource, SNAME("_pickup_index")).get_validated_object() != index, work);
	const double width = read_field(grid, SNAME("_size"));
	ERR_FAIL_COND_V(!(width > 0) || radius < 0 || !Math::is_finite(radius) || !center.is_finite(), work);
	const Dictionary cells = read_field(grid, SNAME("_cells"));
	const Dictionary slots = read_field(grid, SNAME("_slots"));
	const Array members = read_field(grid, SNAME("members"));
	const Dictionary loose_order = read_field(resource, SNAME("_loose_order"));
	Vector3 extent(radius, 0, radius);
	if (!local) {
		const Transform3D inverse = owner->get_global_transform().affine_inverse();
		center = inverse.xform(center);
		extent = Vector3(inverse.basis[0].length(), 0, inverse.basis[2].length()) * radius;
	}
	auto cell = [width](Vector3 point) {
		return Vector2i(Math::floor(point.x / width), Math::floor(point.z / width));
	};
	const Vector2i first = cell(center - extent);
	const Vector2i last = cell(center + extent);
	struct Ranked {
		int64_t rank;
		int index;
		bool operator<(const Ranked &other) const { return rank < other.rank; }
	};
	LocalVector<Ranked> matches;
	bool sorted = true;
	auto visit = [&](int64_t handle) {
		++work.y;
		const Variant *slot = slots.getptr(handle);
		if (!slot || slot->get_type() != Variant::INT) {
			return;
		}
		const int64_t i = *slot;
		if (i < 0 || i >= members.size()) {
			return;
		}
		++work.z;
		const Variant &member = members[i];
		const Variant *rank = loose_order.getptr(member);
		if (!rank || rank->get_type() != Variant::INT) {
			return;
		}
		auto *item = Object::cast_to<RigidBody3D>(member.get_validated_object());
		if (!item || item->get_parent() != owner || item->is_queued_for_deletion() ||
				!item->get_script_instance() || int64_t(read_field(item->get_script_instance(), SNAME("entity"))) != handle) {
			return;
		}
		const int64_t order = *rank;
		if (!matches.is_empty() && order < matches[matches.size() - 1].rank) {
			sorted = false;
		}
		matches.push_back({ order, int(i) });
	};
	for (int64_t z = first.y; z <= last.y; ++z) {
		for (int64_t x = first.x; x <= last.x; ++x) {
			++work.x;
			const Variant *bucket = cells.getptr(Vector2i(x, z));
			if (bucket) {
				const Dictionary rows = *bucket;
				for (const KeyValue<Variant, Variant> &entry : rows) {
					visit(entry.key);
				}
			}
		}
	}
	if (!sorted) {
		matches.sort();
	}
	for (const Ranked &entry : matches) {
		output.push_back(members[entry.index]);
	}
	return work;
}

// Return the winning sample index and the exact number of membership probes.
// Release order is monotonic and independent of both dense rows and the sample.
Vector2i SlimeActivityQuery::ordered_pickup(PhysicsDirectSpaceState3D *space, const Dictionary &loose_order, const Array &items,
		const PackedInt32Array &indices, const PackedFloat64Array &distances,
		Vector3 center, double limit, uint32_t mask, RID exclude) const {
	ERR_FAIL_NULL_V(space, Vector2i(-1, 0));
	PhysicsDirectSpaceState3D::RayParameters ray;
	ray.from = center;
	ray.collision_mask = mask;
	ray.exclude.insert(exclude);
	Vector2i result(-1, 0);
	int64_t best_order = -1;
	for (int i : indices) {
		ERR_FAIL_INDEX_V(i, distances.size(), Vector2i(-1, result.y));
		ERR_FAIL_INDEX_V(i, items.size(), Vector2i(-1, result.y));
		if (distances[i] > limit) {
			continue;
		}
		auto *item = Object::cast_to<RigidBody3D>(items[i].get_validated_object());
		if (!item || item->is_queued_for_deletion()) {
			continue;
		}
		++result.y;
		const Variant *order = loose_order.getptr(items[i]);
		if (!order || order->get_type() != Variant::INT || (distances[i] == limit && int64_t(*order) < best_order)) {
			continue;
		}
		PhysicsDirectSpaceState3D::RayResult hit;
		ray.to = item->get_global_position();
		if (!space->intersect_ray(ray, hit)) {
			limit = distances[i];
			best_order = *order;
			result.x = i;
		}
	}
	return result;
}

namespace {
// Only refresh existing centre requests. First registration, changes of
// ownership, full queues and remote sleepers stay with the script provider.
bool refresh_pickup(RigidBody3D *body, ScriptInstance *motion, Object *view, bool &wet) {
	if (bool(read_field(motion, SNAME("_resting")))) {
		return false;
	}
	ScriptInstance *crest = script_of(read_field(motion, SNAME("_crest")));
	ScriptInstance *field = script_of(read_field(motion, SNAME("_ripple_field")));
	if (!crest || !field) {
		return false;
	}
	const Variant host = read_field(field, SNAME("sea"));
	if (body->is_sleeping()) {
		// A sleeping pickup can only enter remote rest beyond BOTH ranges.
		// Keep boundary ties and uninitialised/foreign views with the adapter.
		ScriptInstance *batch = view ? view->get_script_instance() : nullptr;
		if (!batch || !bool(read_field(batch, SNAME("available"))) || read_field(batch, SNAME("source")) != host) {
			return false;
		}
		const Vector3 point = body->get_global_position();
		if (point.distance_squared_to(read_field(batch, SNAME("eye"))) >= double(read_field(batch, SNAME("distance_sq"))) &&
				point.distance_squared_to(read_field(batch, SNAME("player"))) >= double(read_field(batch, SNAME("player_distance_sq")))) {
			return false;
		}
	}
	ScriptInstance *sea = script_of(host);
	ScriptInstance *preview = sea ? script_of(read_field(sea, SNAME("crest_preview"))) : nullptr;
	if (!preview || !bool(read_field(preview, SNAME("ready")))) {
		return false;
	}
	const Dictionary requests = read_field(preview, SNAME("_requests"));
	const int64_t id = body->get_instance_id();
	const Variant *entry = requests.getptr(id);
	if (!entry) {
		return false;
	}
	Dictionary request = *entry;
	auto *collider = Object::cast_to<Node3D>(read_field(motion, SNAME("_collider")).get_validated_object());
	if (!collider || !collider->is_inside_tree() || int64_t(request[SNAME("body")]) != id) {
		return false;
	}
	const Vector3 at = collider->get_global_position();
	const Vector3 size = read_field(motion, SNAME("_size"));
	request[SNAME("position")] = Vector2(at.x, at.z);
	request[SNAME("width")] = size.x * 0.5;
	request[SNAME("frame")] = Engine::get_singleton()->get_process_frames();
	const Dictionary samples = read_field(preview, SNAME("_samples"));
	const Variant *sample = samples.getptr(id);
	wet = false;
	if (sample) {
		const Dictionary result = *sample;
		if (!result.is_empty() && Vector4(result[SNAME("ClipLod")]).x < 0.5) {
			const double lift = Vector4(result[SNAME("AnimatedWavesLod")]).y;
			wet = Vector4(result[SNAME("DepthLod")]).x + lift > 0.0 &&
					at.y - size.y * 0.5 < double(read_field(field, SNAME("level"))) + lift;
		}
	}
	if (!wet) {
		// FloatRest.reset must still clear the timer on every dry step.
		Object *rest = read_field(motion, SNAME("_float_rest")).get_validated_object();
		if (!rest) {
			return false;
		}
		rest->call(SNAME("reset"), body);
		crest->set(SNAME("fraction"), 0.0);
		crest->set(SNAME("flow_velocity"), Vector3());
		motion->set(SNAME("flow_velocity"), Vector3());
	}
	return true;
}
} // namespace

void SlimeActivityQuery::pickup_step(const Array &items, const PackedInt32Array &indices, Object *view,
		double delta, const Callable &special) const {
	for (int index : indices) {
		ERR_FAIL_INDEX(index, items.size());
		auto *body = Object::cast_to<RigidBody3D>(items[index].get_validated_object());
		ERR_FAIL_COND(!body || !body->get_script_instance());
		const Variant water = read_field(body->get_script_instance(), SNAME("water_motion"));
		ScriptInstance *motion = script_of(water);
		// Resource owner excludes soaking seeds and offset visuals from DryPickups.
		if (!motion || !read_field(motion, SNAME("dry_pickups")).get_validated_object()) {
			special.call(body);
			continue;
		}
		Object *adapter = water.get_validated_object();
		bool wet = false;
		if (!refresh_pickup(body, motion, view, wet)) {
			wet = adapter->call(SNAME("pickup_touches_water"), view);
		}
		if (wet) {
			adapter->call(SNAME("step"), delta, true);
		}
	}
}

namespace {
const Vector3 up(0, 1, 0);
const Vector3 flat(1, 0, 1);

// Terrain remains the actor's original sampler, in its parent coordinates.
Vector3 foot_rest(Vector3 rest, double size, Vector3 at, const Basis &facing, const Callable &ground) {
	Vector3 point = at + facing.xform(rest * real_t(size));
	if (ground.is_valid()) {
		const double y = ground.call(Vector2(point.x, point.z), 0.04);
		if (Math::is_finite(y)) {
			point.y = CLAMP(y, at.y - 0.08, at.y + 0.08);
		}
	}
	return point;
}

Transform3D transfer_weight(ScriptInstance *state, const String &pattern, Vector3 center, double delta, double rate,
		double turn, int group, bool swing, double progress, double pivot_x, Transform3D body) {
	Vector3 shift, tilt;
	double nod = 0.0, tail = 0.0;
	if (swing) {
		const double effort = Math::smoothstep(0.0, 2.2, rate);
		const double arc = Math::sin(Math::PI * progress);
		const double support = -arc * SIGN(pivot_x);
		const double lean = CLAMP(turn / (delta * 6.0), -1.0, 1.0);
		const double rise = 0.077 * arc * arc - 0.052;
		shift = Vector3(0.023 * support + 0.031 * lean, rise, 0) * center.y * real_t(effort);
		tilt = Vector3(0.036 * Math::sin(Math::TAU * progress), 0.073 * support, -0.052 * support - 0.095 * lean) * real_t(effort);
		if (pattern == "scurry") {
			shift *= Vector3(1.7, 0.65, 1);
			tilt *= Vector3(0.45, 0.48, 0.9);
			nod = 0.04 * arc * effort;
		} else if (pattern == "bound") {
			const double rock = arc * (group == 0 ? 1.0 : -1.0) * effort;
			shift = Vector3(0, 0.13 * arc - 0.075, 0) * center.y * real_t(effort);
			tilt = Vector3(-0.14 * rock, 0, -0.08 * lean);
			tail = 0.23 * rock;
		} else if (pattern == "amble") {
			const double sway = Math::sin((group + progress) * Math::PI * 0.5) * effort;
			shift.x = 0.078 * center.y * sway;
			tilt = Vector3(0.025 * arc * effort, 0.075 * sway, -0.092 * sway - 0.06 * lean);
		} else if (pattern == "crawl") {
			shift *= Vector3(3, 0.24, 1);
			tilt *= Vector3(0.15, 0.62, 0.28);
			nod = -0.035 * arc * effort;
		} else if (pattern == "biped") {
			shift.x = 0.12 * center.y * support * effort;
			tilt.z = (-0.09 * support - 0.075 * lean) * effort;
			nod = Math::sin(Math::TAU * progress) * 0.11 * effort;
		}
	}
	const double blend = 1.0 - Math::exp(-24.0 * delta);
	state->set(SNAME("head_drive"), Math::lerp(double(read_field(state, SNAME("head_drive"))), nod, blend));
	state->set(SNAME("tail_drive"), Math::lerp(double(read_field(state, SNAME("tail_drive"))), tail, blend));
	shift = Vector3(read_field(state, SNAME("_shift"))).lerp(shift, real_t(blend));
	tilt = Vector3(read_field(state, SNAME("_tilt"))).lerp(tilt, real_t(blend));
	state->set(SNAME("_shift"), shift);
	state->set(SNAME("_tilt"), tilt);
	const Basis rotation = Basis::from_euler(tilt);
	return body * Transform3D(rotation, center - rotation.xform(center) + shift);
}
} // namespace

Transform3D SlimeActivityQuery::gait_step(Object *owner, double delta, Vector3 previous, Vector3 at, double facing, double turn,
		Transform3D body, const Callable &ground, double bound, double curl, double fore, double hop_phase) const {
	ERR_FAIL_COND_V(!owner || !owner->get_script_instance() || delta <= 0.0, body);
	ScriptInstance *state = owner->get_script_instance();
	const Array legs = read_field(state, SNAME("legs"));
	const Array groups = read_field(state, SNAME("_groups"));
	const String pattern = read_field(state, SNAME("pattern"));
	const double size = read_field(state, SNAME("_size"));
	const double step = read_field(state, SNAME("_step"));
	const double height = read_field(state, SNAME("_lift"));
	const bool pivoting = read_field(state, SNAME("_pivoting"));
	int group = read_field(state, SNAME("_group"));
	bool swing = read_field(state, SNAME("_swing"));
	bool resting = read_field(state, SNAME("_at_rest"));
	double duration = read_field(state, SNAME("_duration"));
	double progress = read_field(state, SNAME("_progress"));
	const Vector3 center = read_field(state, SNAME("_center"));
	ERR_FAIL_INDEX_V(group, groups.size(), body);
	ERR_FAIL_COND_V(legs.is_empty() || legs.size() > 4 || size <= 0.0 || step <= 0.0, body);
	ScriptInstance *feet[4] = {};
	Vector3 anchors[4], rests[4], pivots[4];
	double angles[4] = {};
	for (int i = 0; i < legs.size(); ++i) {
		feet[i] = script_of(legs[i]);
		ERR_FAIL_NULL_V(feet[i], body);
		anchors[i] = read_field(feet[i], SNAME("anchor"));
		rests[i] = read_field(feet[i], SNAME("rest"));
		pivots[i] = read_field(feet[i], SNAME("pivot"));
		angles[i] = read_field(feet[i], SNAME("yaw"));
	}
	const Vector3 travel = (at - previous) * flat;
	const Basis heading(up, real_t(facing));
	const double turn_step = pivoting ? (pattern == "crawl" ? 0.21 : 0.28) : 0.52;
	const double rate = (travel.length() / step + Math::abs(turn) / turn_step) / delta;
	const bool moving = rate > 0.04;
	const double shortest = pivoting ? MAX(0.058, 2.0 * delta) : 0.075;
	const double seconds = moving ? CLAMP(1.0 / MAX(rate, 0.1), shortest, 0.32) : 0.15;
	const bool hop = pattern == "hop" && (bound > 0 || !travel.is_zero_approx());
	if (hop || bound > 0 || curl > 0) {
		swing = false;
		resting = true;
		const double free_weight = Math::smoothstep(0.04, 0.35, bound);
		const Vector3 reach = travel.normalized() * real_t(step * 0.45 * Math::smoothstep(Math::PI * 0.5, Math::PI * 0.8, hop_phase));
		for (int i = 0; i < legs.size(); ++i) {
			const Vector3 goal = foot_rest(rests[i], size, hop ? at + reach : at, heading, ground);
			anchors[i] = hop ? anchors[i].lerp(goal, real_t(free_weight)) : goal;
			angles[i] = hop ? Math::lerp_angle(angles[i], facing, free_weight) : facing;
		}
	} else if (!swing) {
		if (resting && Math::abs(turn) > 0.0001 && groups.size() == 2) {
			group = turn > 0 ? 1 : 0;
		}
		resting = !moving;
		for (int pass = 0; resting && pass < groups.size(); ++pass) {
			const Array candidates = groups[group];
			for (int i : candidates) {
				ERR_FAIL_INDEX_V(i, legs.size(), body);
				const Vector3 offset = at + heading.xform(rests[i] * real_t(size)) - anchors[i];
				if ((offset * flat).length() > 0.009 || Math::abs(Math::angle_difference(angles[i], facing)) > 0.04) {
					resting = false;
					break;
				}
			}
			if (resting) {
				group = (group + 1) % groups.size();
			}
		}
		if (!resting) {
			const Array active = groups[group];
			for (int i : active) {
				ERR_FAIL_INDEX_V(i, legs.size(), body);
				feet[i]->set(SNAME("takeoff"), anchors[i]);
				feet[i]->set(SNAME("takeoff_yaw"), angles[i]);
			}
			progress = 0;
			swing = true;
			duration = pivoting ? MIN(seconds, 0.10) : seconds;
		}
	}
	if (swing) {
		duration = Math::move_toward(duration, seconds, delta * 4.0);
		progress = MIN(1.0, progress + delta / duration);
		if (1.0 - progress < 0.5 * delta / duration) {
			progress = 1.0;
		}
	}
	const Array active = groups[group];
	ERR_FAIL_COND_V(active.is_empty(), body);
	const int first = active[0];
	ERR_FAIL_INDEX_V(first, legs.size(), body);
	body = transfer_weight(state, pattern, center, delta, rate, turn, group, swing, progress, pivots[first].x, body);
	if (pattern == "hop") {
		const Basis pitch(Vector3(1, 0, 0), real_t(-0.26 * bound * Math::cos(hop_phase)));
		body *= Transform3D(pitch, center - pitch.xform(center));
	}
	Vector3 landing;
	Basis landing_basis;
	double yaw = 0, t = 0, arc = 0;
	if (swing) {
		const double lead = duration * (1.0 + 0.44 * (groups.size() - 1) - progress) / delta;
		yaw = facing + CLAMP(turn * lead, -0.4, 0.4);
		landing_basis = Basis(up, real_t(yaw));
		landing = at + (travel * real_t(lead)).limit_length(real_t(step * (groups.size() - 1)));
		const double margin = pattern == "crawl" || pattern == "scurry" ? 0.12 : 0.04;
		t = Math::smoothstep(margin, 1.0 - margin, progress);
		arc = Math::sin(Math::PI * progress);
	}
	const Basis inverse(up, real_t(-facing));
	for (int i = 0; i < legs.size(); ++i) {
		ScriptInstance *leg = feet[i];
		const Vector3 pivot = pivots[i];
		const bool front = read_field(leg, SNAME("front"));
		double lift = 0;
		if (swing && active.has(i)) {
			const Vector3 goal = foot_rest(rests[i], size, landing, landing_basis, ground);
			const Vector3 takeoff = read_field(leg, SNAME("takeoff"));
			anchors[i] = takeoff.lerp(goal, real_t(t));
			angles[i] = Math::lerp_angle(double(read_field(leg, SNAME("takeoff_yaw"))), yaw, t);
			const double effort = Math::smoothstep(0.0, 0.5 * step, double(goal.distance_to(takeoff)));
			lift = arc * pivot.y * Math::lerp(0.045, height, effort);
		}
		const double release = MAX(curl, front ? fore : 0.0);
		Vector3 local = inverse.xform(anchors[i] - at) / real_t(size);
		const double reach = pivot.y * 0.45;
		const double side = SIGN(rests[i].x);
		Vector3 offset = (local - rests[i]) * flat;
		if (offset.length_squared() > reach * reach || local.x * side < 0.035) {
			offset = offset.limit_length(real_t(reach));
			local.x = side * MAX(0.035, side * (double(rests[i].x) + offset.x));
			local.z = double(rests[i].z) + offset.z;
			anchors[i] = at + (local * real_t(size)).rotated(up, real_t(facing));
		}
		local.y = double(local.y) + lift;
		if (pattern == "crawl") {
			local.x = double(local.x) + side * MAX(0.0, lift - 0.006 / size) * 1.65;
		} else if (pattern == "hop") {
			local.y = double(local.y) + (front ? 0.054 : 0.032) * bound;
			local.z = double(local.z) + (front ? 0.045 : -0.075 * Math::cos(hop_phase)) * MAX(bound - 0.04, 0.0);
		} else {
			local.z = double(local.z) + (front ? 0.24 : -0.24) * pivot.y * bound;
		}
		const double twist = CLAMP(Math::angle_difference(facing, angles[i]), -0.52, 0.52);
		const double support = (1.0 - release) * (1.0 - Math::smoothstep(0.04, 0.55, bound)) *
				(1.0 - Math::smoothstep(0.01, height, lift / pivot.y));
		leg->set(SNAME("anchor"), anchors[i]);
		leg->set(SNAME("yaw"), angles[i]);
		leg->set(SNAME("support"), support);
		auto *rig = Object::cast_to<Skeleton3D>(read_field(leg, SNAME("rig")).get_validated_object());
		animal_leg(rig, body.xform(pivot) - pivot, local - pivot, twist, release, read_field(leg, SNAME("_ankle")),
				read_field(leg, SNAME("sole")), read_field(leg, SNAME("_knee")), read_field(leg, SNAME("_bend")));
	}
	if (swing && progress >= 1.0) {
		swing = false;
		group = (group + 1) % groups.size();
	}
	state->set(SNAME("_swing"), swing);
	state->set(SNAME("_at_rest"), resting);
	state->set(SNAME("_group"), group);
	state->set(SNAME("_duration"), duration);
	state->set(SNAME("_progress"), progress);
	return body;
}
