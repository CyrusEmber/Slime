#include "register_types.h"

#include "slime_cage_3d.h"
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
	uint64_t substeps = 0;
	float min_volume = 1;
	uint64_t contacts = 0;
	float slip_loss = 0;
};
HashMap<ObjectID, CageState> registered_cages;
}

bool slime_is_cage(ObjectID p_id) {
	MutexLock lock(registry_mutex);
	return registered_cages.has(p_id);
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
	ClassDB::bind_method(D_METHOD("get_metrics"), &SlimeCage3D::get_metrics);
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
	d["steps"] = state.substeps;
	d["min_volume"] = state.min_volume;
	d["contacts"] = state.contacts;
	d["slip_loss"] = state.slip_loss;
	d["workers"] = WorkerThreadPool::get_singleton()->get_thread_count();
	d["particles"] = state.points.size();
	d["cells"] = state.cells.size() / 4;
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
void slime_exchange(ObjectID p_id, float &r_height, float &r_softness, uint64_t p_steps, float p_min, uint64_t p_contacts, float p_slip_loss) {
	MutexLock lock(registry_mutex);
	CageState *state = registered_cages.getptr(p_id);
	if (state) {
		state->substeps = p_steps;
		state->min_volume = p_min;
		state->contacts = p_contacts;
		state->slip_loss = p_slip_loss;
		r_height = state->height;
		r_softness = state->softness;
	}
}

void initialize_slime_jolt_module(ModuleInitializationLevel p_level) {
	if (p_level == MODULE_INITIALIZATION_LEVEL_SCENE) {
		GDREGISTER_CLASS(SlimeCage3D);
	}
}
void uninitialize_slime_jolt_module(ModuleInitializationLevel p_level) {}
