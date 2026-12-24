#include "register_types.h"

#include "slime_cage_3d.h"
#include "slime_sun_shadows.h"
#include "../../native/snapshot.h"
#include "core/os/mutex.h"
#include "core/object/class_db.h"
#include "core/object/worker_thread_pool.h"
#include "scene/resources/mesh.h"

namespace {
Mutex registry_mutex;
struct CageState {
	PackedVector3Array points;
	PackedInt32Array cells;
	PackedInt32Array surface;
	PackedInt32Array opposite;
	float height = 1;
	float softness = 1;
	SlimeDrive drive;
	SlimeSnapshot sample;
};
HashMap<ObjectID, CageState> registered_cages;
}

bool slime_is_cage(ObjectID p_id) {
	MutexLock lock(registry_mutex);
	return registered_cages.has(p_id);
}

bool slime_is_player(ObjectID id) {
	MutexLock lock(registry_mutex);
	const CageState *state = registered_cages.getptr(id);
	return state && !state->drive.side.is_zero_approx();
}

SlimeCage3D::SlimeCage3D() {
	MutexLock lock(registry_mutex);
	registered_cages.insert(get_instance_id(), CageState());
}

SlimeCage3D::~SlimeCage3D() {
	MutexLock lock(registry_mutex);
	registered_cages.erase(get_instance_id());
}

void SlimeCage3D::_bind_methods() {
	ClassDB::bind_method(D_METHOD("set_tetrahedra", "points", "cells"), &SlimeCage3D::set_tetrahedra);
	ClassDB::bind_method(D_METHOD("set_stretch", "height", "softness"), &SlimeCage3D::set_stretch);
	ClassDB::bind_method(D_METHOD("set_drive", "side", "width", "height", "shear", "belly_compression", "rear_strain", "belly_start", "ground_normal", "belly_up", "rest_height"),
			&SlimeCage3D::set_drive, DEFVAL(0.0f), DEFVAL(0.0f), DEFVAL(0.0f), DEFVAL(0.0f), DEFVAL(Vector3()), DEFVAL(Vector3()), DEFVAL(1.0f));
	ClassDB::bind_method(D_METHOD("get_metrics"), &SlimeCage3D::get_metrics);
}

// Enable active reference deformation before adding the body to its physics space.
void SlimeCage3D::set_drive(Vector3 p_side, float p_width, float p_height, float p_shear, float p_belly,
		float p_rear, float p_belly_start, Vector3 p_ground_normal, Vector3 p_belly_up, float p_rest_height) {
	ERR_FAIL_COND(!Math::is_finite(p_rest_height) || p_rest_height <= 0 || p_rest_height > 1);
	p_side.y = 0;
	ERR_FAIL_COND(!p_ground_normal.is_finite() || !p_belly_up.is_finite());
	ERR_FAIL_COND(!Math::is_finite(p_shear) || !Math::is_finite(p_belly) || !Math::is_finite(p_rear));
	ERR_FAIL_COND(!Math::is_finite(p_belly_start));
	ERR_FAIL_COND(!p_side.is_finite() || p_side.is_zero_approx() || !Math::is_finite(p_width) || !Math::is_finite(p_height));
	{
		MutexLock lock(registry_mutex);
		SlimeDrive &drive = registered_cages[get_instance_id()].drive;
		const Vector3 side = p_side.normalized();
		Vector3 direction = side.cross(Vector3(0, 1, 0));
		if (p_ground_normal.y > 0 && (p_ground_normal.x != 0 || p_ground_normal.z != 0)) {
			direction = direction.slide(p_ground_normal.normalized()).normalized();
		}
		const Vector3 belly_up = p_belly_up.y > 0 ? p_belly_up.normalized() : Vector3(0, 1, 0);
		if (drive.side.is_equal_approx(side) && drive.shear_direction.is_equal_approx(direction) &&
				drive.belly_up.is_equal_approx(belly_up) &&
				drive.width == p_width && drive.height == p_height && drive.rest_height == p_rest_height &&
				drive.shear == p_shear && drive.belly == p_belly && drive.rear == p_rear && drive.belly_start == p_belly_start)
			return;
		drive.shear = CLAMP(p_shear, -0.5f, 0.5f);
		drive.belly = CLAMP(p_belly, 0.0f, 0.25f);
		drive.rear = CLAMP(p_rear, -0.25f, 0.35f);
		drive.belly_start = CLAMP(p_belly_start, 0.0f, 1.0f);
		drive.side = side;
		drive.shear_direction = direction;
		drive.belly_up = belly_up;
		drive.rest_height = p_rest_height;
		drive.width = CLAMP(p_width, 0.2f, 2.0f);
		drive.height = CLAMP(p_height, 0.35f, 2.0f);
	}
	if (is_inside_tree())
		PhysicsServer3D::get_singleton()->soft_body_set_state(get_physics_rid(), PhysicsServer3D::BODY_STATE_SLEEPING, false);
}

void SlimeCage3D::set_stretch(float p_height, float p_softness) {
	ERR_FAIL_COND(!Math::is_finite(p_height) || !Math::is_finite(p_softness));
	{
		MutexLock lock(registry_mutex);
		CageState &state = registered_cages[get_instance_id()];
		state.height = CLAMP(p_height, 0.5f, 2.0f);
		state.softness = CLAMP(p_softness, 0.1f, 10.0f);
	}
	if (is_inside_tree()) {
		PhysicsServer3D::get_singleton()->soft_body_set_state(get_physics_rid(), PhysicsServer3D::BODY_STATE_SLEEPING, false);
	}
}

Dictionary SlimeCage3D::get_metrics() const {
	MutexLock lock(registry_mutex);
	const CageState &state = registered_cages[get_instance_id()];
	Dictionary d;
	d["jolt_version"] = state.sample.jolt_version;
	d["steps"] = state.sample.steps;
	d["min_volume"] = state.sample.min_volume;
	d["min_total_volume"] = state.sample.min_total_volume;
	d["supported"] = state.sample.supported;
	d["confined"] = state.sample.confined;
	d["contacts"] = state.sample.contacts;
	d["slip_loss"] = state.sample.slip_loss;
	d["floor_work"] = state.sample.floor_work;
	d["gravity_force"] = state.sample.gravity_force;
	d["floor_friction"] = state.sample.floor_friction;
	d["floor_support"] = state.sample.floor_support;
	d["floor_grip"] = state.sample.floor_grip;
	d["floor_usage"] = state.sample.floor_usage;
	d["contact_fraction"] = state.sample.contact_fraction;
	d["strain_rate"] = state.sample.strain_rate;
	d["workers"] = WorkerThreadPool::get_singleton()->get_thread_count();
	d["schedule"] = state.sample.schedule;
	d["reactions"] = state.sample.reactions.duplicate(true);
	d["particles"] = state.sample.particles ? state.sample.particles : state.points.size();
	d["fem_cells"] = state.sample.fem_cells;
	d["cells"] = state.sample.cells ? state.sample.cells : state.cells.size() / 4;
	d["edges"] = state.sample.edges;
	d["mass"] = state.sample.mass;
	d["com_velocity"] = state.sample.com_velocity;
	d["angular_momentum"] = state.sample.angular_momentum;
	d["target_height"] = state.sample.target_height;
	d["length_delta"] = state.sample.length_delta;
	d["compliance_delta"] = state.sample.compliance_delta;
	d["compliance"] = state.sample.compliance;
	const auto &time = state.sample.timing;
	if (time.update) {
		Dictionary ns;
		ns["targets"] = time.targets;
		ns["pairs"] = time.pairs;
		ns["query"] = time.query;
		ns["internal"] = time.internal;
		ns["contact"] = time.contact;
		ns["response"] = time.response;
		ns["writeback"] = time.writeback;
		ns["wait"] = time.wait;
		ns["update"] = time.update;
		d["ns"] = ns;
	}
	d["surface"] = state.surface;
	d["faces"] = state.opposite.size();
	return d;
}

bool slime_topology(ObjectID id, PackedVector3Array &points, PackedInt32Array &cells,
		PackedInt32Array &surface, PackedInt32Array &opposite) {
	MutexLock lock(registry_mutex);
	const CageState *s = registered_cages.getptr(id);
	if (!s || s->cells.is_empty()) {
		return false;
	}
	points = s->points;
	cells = s->cells;
	surface = s->surface;
	opposite = s->opposite;
	return true;
}

#include "topology.inc"

// The adapter snapshots commands before native jobs run. No worker touches a node.
void slime_exchange(ObjectID p_id, float &r_height, float &r_softness, SlimeDrive &r_drive, const SlimeSnapshot &p_sample) {
	MutexLock lock(registry_mutex);
	CageState *state = registered_cages.getptr(p_id);
	if (state) {
		state->sample = p_sample;
		r_height = state->height;
		r_softness = state->softness;
		r_drive = state->drive;
	}
}

void initialize_slime_jolt_module(ModuleInitializationLevel p_level) {
	if (p_level == MODULE_INITIALIZATION_LEVEL_SCENE) {
		GDREGISTER_CLASS(SlimeCage3D);
		GDREGISTER_CLASS(SlimeSunShadows);
	}
}
void uninitialize_slime_jolt_module(ModuleInitializationLevel p_level) {}
