#pragma once

#include "core/object/object_id.h"
#include "core/variant/variant.h"
#include "timing.h"

// Copied by the Godot adapter at the next active pre-step. Jolt workers
// never access the registry or construct Godot containers.
struct SlimeSnapshot {
	uint32_t jolt_version = 0;
	uint64_t steps = 0;
	uint64_t contacts = 0;
	float min_volume = 1;
	float min_total_volume = 1;
	bool supported = false;
	bool confined = false;
	float slip_loss = 0;
	float floor_work = 0;
	Vector3 gravity_force;
	Vector3 floor_friction;
	Vector3 floor_support;
	float floor_grip = 0;
	float floor_usage = 0;
	float contact_fraction = 0;
	float strain_rate = 0;
	int particles = 0;
	int cells = 0;
	int fem_cells = 0;
	int fem_batches = 0;
	int fem_checks = 0;
	int edges = 0;
	float mass = 0;
	Vector3 com_velocity;
	Vector3 angular_momentum;
	float target_height = 1;
	float length_delta = 0;
	float compliance_delta = 0;
	float compliance = 0;
	PackedInt64Array schedule;
	Array reactions;
	SlimeTiming timing;
};

struct SlimeDrive {
	bool chamber = false;
	bool free_body = false;
	Vector3 paddle_axis[2];
	Vector3 contraction[2];
	Vector3 patch, load, fiber;
	float cut = 0;
	float shortening = 0;
	bool verify_fem = false;
	Vector3 side;
	Vector3 shear_direction;
	Vector3 belly_up = Vector3(0, 1, 0);
	float rest_height = 1;
	float width = 1;
	float height = 1;
	float shear = 0;
	float belly = 0;
	float rear = 0;
	float belly_start = 0;
};

void slime_exchange(ObjectID p_id, float &r_height, float &r_softness, SlimeDrive &r_drive, const SlimeSnapshot &p_sample);
