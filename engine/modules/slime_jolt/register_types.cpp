#include "register_types.h"

#include "slime_cage_3d.h"
#include "slime_activity_query.h"
#include "slime_ecs.h"
#include "slime_water_query.h"
#include "slime_sun_shadows.h"
#include "slime_proxy_mesh.h"
#include "slime_temporal.h"
#include "slime_room_view.h"
#include "slime_air_view.h"
#include "../../native/snapshot.h"
#include "core/io/image.h"
#include "core/os/mutex.h"
#include "core/os/os.h"
#include "core/object/class_db.h"
#include "core/object/worker_thread_pool.h"
#include "core/variant/typed_array.h"
#include "scene/resources/mesh.h"
#include "servers/rendering/rendering_server.h"

namespace {
Mutex registry_mutex;
struct CageState {
	PackedVector3Array points;
	PackedInt32Array cells;
	PackedInt32Array surface;
	PackedInt32Array opposite;
	bool project_radius = false;
	RID prepared_mesh;
	PackedVector3Array rest_vertices;
	PackedInt32Array rest_indices;
	bool claimed = false;
	bool initialized = false;
	float height = 1;
	float softness = 1;
	SlimeDrive drive;
	SlimeSnapshot sample;
};
HashMap<ObjectID, CageState> registered_cages;
HashMap<RID, RenderingServerTypes::SurfaceData> pending_uploads;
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

bool slime_uses_project_radius(ObjectID id) {
	MutexLock lock(registry_mutex);
	const CageState *state = registered_cages.getptr(id);
	return state && state->project_radius;
}

void SlimeCage3D::use_project_point_radius() {
	ERR_FAIL_COND(is_inside_tree());
	MutexLock lock(registry_mutex);
	registered_cages[get_instance_id()].project_radius = true;
}

// Only the fresh, private dynamic surface produced by set_tetrahedra can
// bypass the ownership copy. Replaced meshes and subsequent space changes
// always use the renderer's current data.
bool slime_claim_surface(ObjectID p_id, RID p_mesh) {
	MutexLock lock(registry_mutex);
	CageState *state = registered_cages.getptr(p_id);
	if (!state || state->claimed || !p_mesh.is_valid() || state->prepared_mesh != p_mesh) {
		return false;
	}
	state->claimed = true;
	return true;
}

Array slime_rest_surface(ObjectID p_id, RID p_mesh, bool p_initialize) {
	MutexLock lock(registry_mutex);
	CageState *state = registered_cages.getptr(p_id);
	if (!state || !state->claimed || state->prepared_mesh != p_mesh || (p_initialize && state->initialized)) {
		return Array();
	}
	state->initialized |= p_initialize;
	Array data;
	data.resize(Mesh::ARRAY_MAX);
	data[Mesh::ARRAY_VERTEX] = state->rest_vertices;
	data[Mesh::ARRAY_INDEX] = state->rest_indices;
	return data;
}

Array SlimeCage3D::get_rest_surface() const {
	const Ref<Mesh> surface_mesh = get_mesh();
	return surface_mesh.is_valid() ? slime_rest_surface(get_instance_id(), surface_mesh->get_rid(), false) : Array();
}

// Physics samples and post-step rendering have different clocks. Read the
// current solver state at each call and preserve the render-index order.
Array SlimeCage3D::sample_surface() {
	const Ref<Mesh> source = get_mesh();
	if (!is_inside_tree() || source.is_null() || !source->get_surface_count()) {
		return Array();
	}
	const int count = source->surface_get_array_len(0);
	if (count <= 0) {
		return Array();
	}
	PackedVector3Array points;
	points.resize(count);
	Vector3 *dst = points.ptrw();
	Vector3 sum, lowest;
	for (int i = 0; i < count; ++i) {
		const Vector3 point = get_point_transform(i);
		dst[i] = point;
		sum += point;
		if (i == 0 || point.y < lowest.y) {
			lowest = point;
		}
	}
	Array sample;
	sample.resize(3);
	sample[0] = points;
	sample[1] = sum / count;
	sample[2] = lowest;
	return sample;
}

real_t SlimeCage3D::surface_extent(const PackedVector3Array &p_points, Vector3 p_center, Vector3 p_direction) const {
	real_t extent = 0;
	for (const Vector3 &point : p_points) {
		extent = MAX(extent, (point - p_center).dot(p_direction));
	}
	return extent;
}

AABB SlimeCage3D::write_skin_positions(const Ref<Image> &p_positions) {
	ERR_FAIL_COND_V(p_positions.is_null() || p_positions->get_format() != Image::FORMAT_RGBF ||
			p_positions->get_height() != 1 || p_positions->has_mipmaps(), AABB());
	const Ref<Mesh> source = get_mesh();
	const int count = p_positions->get_width();
	ERR_FAIL_COND_V(!is_inside_tree() || source.is_null() || !source->get_surface_count() ||
			count <= 0 || source->surface_get_array_len(0) != count, AABB());
	float *dst = reinterpret_cast<float *>(p_positions->ptrw());
	AABB bounds;
	for (int i = 0; i < count; ++i) {
		const Vector3 point = get_point_transform(i);
		if (i == 0) {
			bounds.position = point;
		} else {
			bounds.expand_to(point);
		}
		*dst++ = point.x;
		*dst++ = point.y;
		*dst++ = point.z;
	}
	return bounds;
}

bool slime_take_initial_buffer(RID p_mesh, RenderingServerTypes::SurfaceData &r_data) {
	MutexLock lock(registry_mutex);
	const auto *data = pending_uploads.getptr(p_mesh);
	if (!data) {
		return false;
	}
	r_data = *data;
	pending_uploads.erase(p_mesh);
	return true;
}

SlimeCage3D::SlimeCage3D() {
	CageState state;
	state.drive.verify_fem = OS::get_singleton()->get_environment("SLIME_VERIFY_FEM") == "1";
	MutexLock lock(registry_mutex);
	registered_cages.insert(get_instance_id(), state);
}

SlimeCage3D::~SlimeCage3D() {
	MutexLock lock(registry_mutex);
	pending_uploads.erase(registered_cages[get_instance_id()].prepared_mesh);
	registered_cages.erase(get_instance_id());
}

// Unit-radius material coordinates. The chamber supplies commands only.
void SlimeCage3D::set_chamber(Vector3 patch, Vector3 load, Vector3 fiber, float cut, float shortening) {
	ERR_FAIL_COND(!patch.is_finite() || !load.is_finite() || !fiber.is_normalized() ||
			!Math::is_finite(cut) || !Math::is_finite(shortening) || shortening < 0 || shortening > 0.5f);
	MutexLock lock(registry_mutex);
	auto &d = registered_cages[get_instance_id()].drive;
	d.chamber = true;
	d.patch = patch;
	d.load = load;
	d.fiber = fiber;
	d.cut = cut;
	d.shortening = shortening;
}

// A transverse vector selects a half-section. Its length is fractional shortening.
void SlimeCage3D::set_paddle_muscles(Vector3 left_axis, Vector3 right_axis, Vector3 left, Vector3 right, bool free_body) {
	ERR_FAIL_COND(!left_axis.is_normalized() || !right_axis.is_normalized() ||
			!left.is_finite() || !right.is_finite() || left.length() > 0.5f || right.length() > 0.5f);
	MutexLock lock(registry_mutex);
	auto &d = registered_cages[get_instance_id()].drive;
	ERR_FAIL_COND(!d.chamber);
	d.paddle_axis[0] = left_axis;
	d.paddle_axis[1] = right_axis;
	d.contraction[0] = left;
	d.contraction[1] = right;
	d.free_body = free_body;
}

void SlimeCage3D::_bind_methods() {
	ClassDB::bind_method(D_METHOD("set_paddle_muscles", "left_axis", "right_axis", "left", "right", "free_body"),
			&SlimeCage3D::set_paddle_muscles);
	ClassDB::bind_method(D_METHOD("set_chamber", "patch", "load", "fiber", "cut", "shortening"), &SlimeCage3D::set_chamber);
	ClassDB::bind_method(D_METHOD("set_tetrahedra", "points", "cells"), &SlimeCage3D::set_tetrahedra);
	ClassDB::bind_method(D_METHOD("use_project_point_radius"), &SlimeCage3D::use_project_point_radius);
	ClassDB::bind_method(D_METHOD("get_rest_surface"), &SlimeCage3D::get_rest_surface);
	ClassDB::bind_method(D_METHOD("get_rest_neighbors"), &SlimeCage3D::get_rest_neighbors);
	ClassDB::bind_method(D_METHOD("sample_surface"), &SlimeCage3D::sample_surface);
	ClassDB::bind_method(D_METHOD("surface_extent", "points", "center", "direction"), &SlimeCage3D::surface_extent);
	ClassDB::bind_method(D_METHOD("write_skin_positions", "positions"), &SlimeCage3D::write_skin_positions);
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
	d["fem_batches"] = state.sample.fem_batches;
	if (state.drive.verify_fem)
		d["fem_checks"] = state.sample.fem_checks;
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
		d["fem_visits"] = time.fem_visits;
		d["fem_collapsed"] = time.fem_collapsed;
		Dictionary ns;
		ns["targets"] = time.targets;
		ns["shape"] = time.shape;
		ns["batching"] = time.batching;
		ns["gradients"] = time.gradients;
		ns["edges"] = time.edges;
		ns["pairs"] = time.pairs;
		ns["query"] = time.query;
		ns["internal"] = time.internal;
		ns["iteration"] = time.iteration;
		ns["fem"] = time.fem;
		ns["fem_forward"] = time.fem_forward;
		ns["fem_reverse"] = time.fem - time.fem_forward;
		ns["drive"] = time.drive;
		ns["process_group"] = time.process_group;
		ns["balance"] = time.balance;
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
		GDREGISTER_CLASS(SlimeActivityQuery);
		GDREGISTER_CLASS(SlimeECS);
	GDREGISTER_CLASS(SlimeWaterQuery);
		GDREGISTER_CLASS(SlimeSunShadows);
		GDREGISTER_CLASS(SlimeRoomView);
		GDREGISTER_CLASS(SlimeAirView);
		GDREGISTER_CLASS(SlimeProxyMesh);
		GDREGISTER_CLASS(SlimeTemporal);
	}
}
void uninitialize_slime_jolt_module(ModuleInitializationLevel p_level) {}
