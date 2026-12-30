#pragma once

#include "core/object/ref_counted.h"
#include "core/variant/typed_array.h"
#include "servers/physics_3d/physics_server_3d.h"

class Camera3D;
class Node3D;
class RigidBody3D;
class Skeleton3D;

// Synchronous boundary: the caller owns the snapshot until all slices have joined.
class SlimeActivityQuery : public RefCounted {
	GDCLASS(SlimeActivityQuery, RefCounted);

	int threads_used = 0;
	bool vectorized = true;
	bool timed = false;
	Dictionary last_timing;

protected:
	static void _bind_methods();

public:
	bool overlaps_clearance(Vector3 at, Vector3 current, bool allow_exit, const Dictionary &locations, const Dictionary &clearance) const;
	Vector4i actor_step(Node3D *actor, Object *view, Vector3 player, bool urgent, int mode,
			double near_sq, double far_sq, const Dictionary &profile, int64_t added_draw, int64_t last_tick,
			int64_t last_decision, int phase, int previous, int previous_visual) const;
	Vector2i ordered_pickup(PhysicsDirectSpaceState3D *space, const Dictionary &loose_order, const Array &items,
			const PackedInt32Array &indices, const PackedFloat64Array &distances,
			Vector3 center, double limit, uint32_t mask, RID exclude) const;
	Vector3i ordered_food(Node3D *owner, Object *index, Vector3 center, double radius, bool local, Array output) const;
	void pickup_step(const Array &items, const PackedInt32Array &indices, Object *view,
			double delta, const Callable &special) const;
	Transform3D gait_step(Object *owner, double delta, Vector3 previous, Vector3 at, double facing, double turn,
			Transform3D body, const Callable &ground, double bound, double curl, double fore, double hop_phase) const;
	void animal_leg(Skeleton3D *rig, Vector3 hip, Vector3 contact, double twist, double release,
			Vector3 ankle_rest, Vector3 sole, Vector3 knee_rest, Vector3 bend) const;
	Array weather_active(const Array &receivers, Object *exposure, double water_level, int goal, bool contact) const;
	PackedFloat64Array weather_deposit(const Dictionary &air, double dt, bool exposed, double wet, double snow, double liquid_only, double absorbed, double retention, double dry_rate, double capacity, bool slides_off) const;
	PackedFloat64Array animal_steer(Vector3 offset, double heading, double speed, double turn_speed, double pace, double acceleration, double turn_rate, double delta, double ramp) const;
	bool pickup_hulls(RigidBody3D *body, Transform3D pose, Vector3 size, const Array &inputs, int base, const Dictionary &requests, Dictionary hulls) const;
	Array pickup_probes(RigidBody3D *body, Transform3D pose, Vector3 dims, const PackedVector3Array &offsets, const PackedFloat64Array &shares, const Dictionary &requests, const Dictionary &samples, const Dictionary &settings, double level, double gravity, double mass_scale, double area_scale) const;
	Dictionary first_hit(PhysicsDirectSpaceState3D *p_space, const PackedVector3Array &p_segments, uint32_t p_mask, const TypedArray<RID> &p_exclude);
	PackedFloat64Array arm_limits(PhysicsDirectSpaceState3D *p_space, const Ref<PhysicsRayQueryParameters3D> &p_ray, const Ref<PhysicsShapeQueryParameters3D> &p_probe, const PackedVector3Array &p_arms, double p_margin);
	PackedByteArray classify(const PackedVector3Array &p_points, Vector3 p_player, Vector3 p_eye, double p_near_sq, double p_far_sq, bool p_parallel);
	PackedByteArray view_levels(const Array &p_nodes, const Array &p_notifiers, Vector3 p_player, Vector3 p_eye, double p_near_sq, double p_far_sq) const;
	PackedInt32Array screen_changes(Camera3D *p_camera, const Array &p_nodes, const PackedFloat64Array &p_heights,
			const PackedByteArray &p_counts, const PackedByteArray &p_levels, const PackedFloat64Array &p_down, const PackedFloat64Array &p_up) const;
	PackedInt32Array waking_points(const PackedVector3Array &p_points, const Transform3D &p_frame, Vector3 p_player, Vector3 p_eye, Camera3D *p_camera, double p_far_sq, double p_margin) const;
	int get_threads_used() const { return threads_used; }
	void set_vectorized(bool p_enabled) { vectorized = p_enabled; }
	bool has_simd() const;
	void set_timed(bool p_enabled) { timed = p_enabled; }
	Dictionary get_timing() const { return last_timing; }
	PackedInt32Array mobile_indices(const Array &p_bodies) const;
	PackedInt32Array active_indices(const Array &p_bodies, const Dictionary &p_settled, const Vector3 &p_eye, double p_eye_sq, const Vector3 &p_player, double p_player_sq, double p_upper) const;
	bool all_frozen(const Array &p_bodies) const;
	PackedInt32Array detached_indices(const Array &p_seated, const Array &p_loose) const;
	Array nearby_visitors(const Array &p_nodes, const Vector3 &p_origin, real_t p_radius_squared) const;
	PackedInt32Array nearest_peers(const Array &p_nodes, real_t p_radius) const;
};
