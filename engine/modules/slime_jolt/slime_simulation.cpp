#include "slime_activity_query.h"

#include "core/config/engine.h"
#include "core/object/script_instance.h"
#include "scene/3d/physics/rigid_body_3d.h"
#include "scene/3d/skeleton_3d.h"

namespace {
Variant member(ScriptInstance *instance, const StringName &name) {
	Variant value;
	instance->get(name, value);
	return value;
}

// Only reuse an exact roof sample. A pickup's visual socket can move
// independently of its sleeping body. Contacts with waves need live sampling.
bool unchanged(ScriptInstance *item, Object *exposure, double level, int goal, bool contact) {
	const bool exposed = member(item, SNAME("exposed"));
	constexpr int dry = 1; // WeatherSurfaces.Settled.DRY
	if (int(member(item, SNAME("settled"))) != (exposed ? goal : dry) ||
			member(item, SNAME("shelter_map")).get_validated_object() != exposure ||
			bool(member(item, SNAME("open_sky"))) != exposed) {
		return false;
	}
	const Vector3 saved = member(item, SNAME("shelter_at"));
	if (saved.y <= level) {
		return false;
	}
	Node3D *socket = Object::cast_to<Node3D>(member(item, SNAME("pickup_mesh")).get_validated_object());
	if (socket) {
		return socket->is_inside_tree() && socket->get_global_position() == saved;
	}
	if (contact || bool(member(item, SNAME("uses_water_level"))) || bool(member(item, SNAME("uses_center")))) {
		return false;
	}
	Node3D *owner = Object::cast_to<Node3D>(member(item, SNAME("owner")).get_validated_object());
	return owner && owner->is_inside_tree() && owner->get_global_position() + Vector3(0, real_t(member(item, SNAME("height"))), 0) == saved;
}
Transform3D bone_link(const Vector3 &rest, const Vector3 &start, const Vector3 &a, const Vector3 &b) {
	const Vector3 posed = b - a;
	const Basis rotation(Quaternion(rest.normalized(), posed.normalized()));
	const double scale = double(posed.length()) / double(rest.length());
	const Basis scaled = rotation.scaled(Vector3(1, 1, 1) * real_t(scale));
	return Transform3D(scaled, a - scaled.xform(start));
}
} // namespace

// Preserve the two-link solve and the Skeleton3D pose round trip before
// gesture release. Foot placement, terrain samples and gait remain with the owner.
void SlimeActivityQuery::animal_leg(Skeleton3D *rig, Vector3 hip, Vector3 contact, double twist, double release,
		Vector3 ankle_rest, Vector3 sole, Vector3 knee_rest, Vector3 bend) const {
	ERR_FAIL_COND(!rig || rig->get_bone_count() < 3);
	const Basis paw(Vector3(0, 1, 0), real_t(twist));
	const Vector3 ankle = contact + paw.xform(ankle_rest - sole);
	Vector3 axis = ankle - hip;
	const double length = MAX(double(axis.length()), 0.001);
	axis /= real_t(length);
	const double upper = knee_rest.length();
	const double lower = ankle_rest.distance_to(knee_rest);
	const double along = (length * length + upper * upper - lower * lower) / (2.0 * length);
	const double radius = Math::sqrt(MAX(0.0, upper * upper - along * along));
	const Vector3 knee = hip + axis * real_t(along) + bend.slide(axis).normalized() * real_t(radius);
	rig->set_bone_pose(0, bone_link(knee_rest, Vector3(), hip, knee));
	rig->set_bone_pose(1, bone_link(ankle_rest - knee_rest, knee_rest, knee, ankle));
	rig->set_bone_pose(2, Transform3D(paw, contact - paw.xform(sole)));
	if (release > 0.0) {
		for (int i = 0; i < 3; ++i) {
			rig->set_bone_pose(i, rig->get_bone_pose(i).interpolate_with(Transform3D(), real_t(release)));
		}
	}
}

Array SlimeActivityQuery::weather_active(const Array &receivers, Object *exposure, double water_level, int goal, bool contact) const {
	Array active;
	for (int i = 0; i < receivers.size(); ++i) {
		Object *object = receivers[i].get_validated_object();
		ScriptInstance *item = object ? object->get_script_instance() : nullptr;
		if (!item || !unchanged(item, exposure, water_level, goal, contact)) {
			active.push_back(receivers[i]);
		}
	}
	return active;
}

// Same integration order as WeatherSurfaces.Deposit, including bound water.
PackedFloat64Array SlimeActivityQuery::weather_deposit(const Dictionary &air, double dt, bool exposed, double wet, double snow, double liquid_only, double absorbed, double retention, double dry_rate, double capacity, bool slides_off) const {
	double liquid = exposed ? double(air["rain"]) : 0.0;
	const double flakes = exposed ? double(air["snow"]) : 0.0;
	const double temperature = air["temperature"];
	double drying = dt;
	if (temperature <= 0.0) {
		snow = MIN(retention, snow + 0.38 * retention * flakes * dt);
		if (slides_off && flakes == 0.0) {
			snow = MAX(0.0, snow - 0.30 * dt);
		}
	} else {
		liquid += flakes * 0.65;
		if (snow > 0.0) {
			const double rate = MIN(0.85, temperature * 0.06);
			const double lost = MIN(snow, rate * dt);
			snow -= lost;
			wet = MIN(1.0, wet + 0.78 * lost);
			drying = MAX(0.0, dt - lost / rate);
		}
	}
	if (liquid > 0.0) {
		const double gain = 0.72 * liquid * dt;
		wet = MIN(1.0, wet + gain);
		liquid_only = MIN(1.0, liquid_only + gain);
	} else {
		wet = MAX(0.0, wet - dry_rate * drying);
		liquid_only = MAX(0.0, liquid_only - dry_rate * dt);
	}
	absorbed = MIN(wet, Math::move_toward(absorbed, capacity, dt * capacity * 1.8));
	return { wet, snow, liquid_only, absorbed };
}

// Each move observes the preceding commits, including prey removed in this tick.
// Read the two original dictionaries in place. No per-frame roster or position copy.
bool SlimeActivityQuery::overlaps_clearance(Vector3 at, Vector3 current, bool allow_exit, const Dictionary &locations, const Dictionary &clearance) const {
	for (const KeyValue<Variant, Variant> &entry : locations) {
		const Variant *gap_limit = clearance.getptr(entry.key);
		if (!gap_limit || double(*gap_limit) <= 0.0) {
			continue;
		}
		const Vector3 other = entry.value;
		const double gap = at.distance_to(other);
		if (gap < double(*gap_limit) && (!allow_exit || gap <= current.distance_to(other))) {
			return true;
		}
	}
	return false;
}

PackedFloat64Array SlimeActivityQuery::animal_steer(Vector3 offset, double heading, double speed, double turn_speed, double pace, double acceleration, double turn_rate, double delta, double ramp) const {
	const double distance = Vector2(offset.x, offset.z).length();
	if (distance > 0.0001) {
		const double bearing = Math::atan2(double(offset.x), double(offset.z));
		const double limit = turn_rate / (1.0 + 0.25 * speed);
		if (ramp > 0.0) {
			const double error = Math::angle_difference(heading, bearing);
			const double rate = turn_rate / ramp;
			const double wanted = SIGN(error) * MIN(limit, Math::sqrt(2.0 * rate * Math::abs(error)));
			turn_speed = Math::move_toward(turn_speed, wanted, rate * delta);
			const double turn = turn_speed * delta;
			if (turn * error >= 0.0 && Math::abs(turn) >= Math::abs(error)) {
				turn_speed = 0.0;
				heading += error;
			} else {
				heading += turn;
			}
		} else {
			heading = Math::rotate_toward(heading, bearing, limit * delta);
		}
		pace *= MAX(0.0, Math::cos(bearing - heading));
	}
	speed = Math::move_toward(speed, MIN(pace, Math::sqrt(2.0 * acceleration * distance)), acceleration * delta);
	const Vector3 step = Vector3(Math::sin(heading), 0, Math::cos(heading)) * real_t(MIN(distance, speed * delta));
	return { heading, speed, turn_speed, double(step.x), double(step.z) };
}

// CrestContacts handles new registrations. Validate the complete socket range
// before touching any request, including when a recycled low ID matches.
bool SlimeActivityQuery::pickup_hulls(RigidBody3D *body, Transform3D pose, Vector3 size, const Array &inputs, int base, const Dictionary &requests, Dictionary hulls) const {
	if (!body || !body->is_inside_tree() || base < 0 || inputs.size() > INT32_MAX - base) {
		return false;
	}
	const int64_t owner = body->get_instance_id();
	const int key = owner & 0x7fffffff;
	for (int i = 0; i < inputs.size(); ++i) {
		const Variant *entry = requests.getptr(Vector2i(key, base + i));
		if (!entry || int64_t(Dictionary(*entry).get(SNAME("body"), 0)) != owner) {
			return false;
		}
	}
	const int64_t frame = Engine::get_singleton()->get_process_frames();
	const Vector3 linear = body->get_linear_velocity();
	const Vector3 angular = body->get_angular_velocity();
	const Vector3 origin = body->get_global_position();
	for (int i = 0; i < inputs.size(); ++i) {
		const Dictionary input = inputs[i];
		const Dictionary transform = input[SNAME("transform")];
		const Dictionary p = transform[SNAME("position")];
		const Dictionary settings = input[SNAME("settings")];
		// Same Boats_Probes conversion and operation order as submit_body.
		const Vector3 socket(double(p[SNAME("x")]) / 5.0, double(p[SNAME("y")]), -double(p[SNAME("z")]) / 12.0);
		const Vector3 position = pose.origin + pose.basis.xform(socket * size);
		const double radius = double(settings[SNAME("_Radius")]) * size.x / 5.0;
		const Vector2i id(key, base + i);
		Dictionary request = *requests.getptr(id);
		request[SNAME("position")] = Vector2(position.x, position.z);
		request[SNAME("width")] = radius;
		request[SNAME("frame")] = frame;
		Dictionary sphere = settings.duplicate();
		sphere[SNAME("query_id")] = id;
		sphere[SNAME("position")] = position;
		sphere[SNAME("radius")] = radius;
		sphere[SNAME("velocity")] = linear + angular.cross(position - origin);
		hulls[id] = sphere;
	}
	return true;
}

// First registration and readback transitions stay with CrestPreview. Check
// every key before writing requests or applying forces, so fallback is atomic.
Array SlimeActivityQuery::pickup_probes(RigidBody3D *body, Transform3D pose, Vector3 dims, const PackedVector3Array &offsets, const PackedFloat64Array &shares, const Dictionary &requests, const Dictionary &samples, const Dictionary &settings, double level, double gravity, double mass_scale, double area_scale) const {
	if (!body || !body->is_inside_tree() || offsets.is_empty() || offsets.size() != shares.size() || dims.y <= 0) {
		return {};
	}
	const int64_t owner = body->get_instance_id();
	const int key = owner & 0x7fffffff;
	for (int i = 0; i < offsets.size(); ++i) {
		const Variant *entry = requests.getptr(Vector2i(key, i));
		if (!entry || int64_t(Dictionary(*entry).get("body", 0)) != owner) {
			return {};
		}
	}
	const double strength = settings["_BuoyancyForceStrength"];
	const double maximum = settings["_MaximumBuoyancyForce"];
	const int64_t frame = Engine::get_singleton()->get_process_frames();
	double immersion = 0.0;
	bool wet = false;
	for (int i = 0; i < offsets.size(); ++i) {
		const Vector2i id(key, i);
		const Vector3 point = pose.origin + pose.basis.xform(offsets[i] * dims);
		Dictionary request = *requests.getptr(id);
		request["position"] = Vector2(point.x, point.z);
		request["width"] = double(dims.x) * 0.5;
		request["frame"] = frame;
		const Variant *value = samples.getptr(id);
		if (!value) {
			continue;
		}
		const Dictionary sample = *value;
		if (sample.is_empty() || Vector4(sample["ClipLod"]).x >= 0.5) {
			continue;
		}
		const double height = Vector4(sample["AnimatedWavesLod"]).y;
		const double difference = level + height - point.y;
		if (Vector4(sample["DepthLod"]).x + height <= 0.0 || difference <= 0.0) {
			continue;
		}
		wet = true;
		immersion += shares[i] * CLAMP(difference / dims.y, 0.0, 1.0);
		const double force = strength * shares[i] * 1000.0 * gravity * difference;
		const double lift = MIN(force, maximum) * mass_scale * area_scale;
		body->apply_force(Vector3(0, real_t(lift), 0), point - body->get_global_position());
	}
	Array result;
	result.push_back(wet);
	result.push_back(immersion);
	return result;
}
