// Public diagnostics on SoftBodyMotionProperties. Only opted-in cages
// allocate records. Indices match Jolt's colliding shapes for this step.
struct SlimeReaction {
	BodyID target;
	uint hits = 0;
	Vec3 impulse = Vec3::sZero();
	Vec3 moment = Vec3::sZero();
	Vec3 expected_spin = Vec3::sZero();
	Vec3 linear = Vec3::sZero();
	Vec3 angular = Vec3::sZero();
};
Array<SlimeReaction> mSlimeReactions;

// Minimum over all substeps, including those between script samples.
float mSlimeMinTotalVolume = 1;
bool mSlimeSupported = false;
float mSlimeClearance = FLT_MAX;
SlimeTiming mSlimeTiming;

// Commands enter at pre-step, accumulators stay with the owning soft job.
struct PlayerMotion {
	bool chamber = false;
	bool free_body = false;
	bool paddles = false;
	Vec3 contraction[2] = { Vec3::sZero(), Vec3::sZero() };
	Vec3 paddle_axis[2] = { Vec3::sZero(), Vec3::sZero() };
	Vec3 patch = Vec3::sZero(), load = Vec3::sZero();
	float shortening = -1;
	// One lane per independent tetrahedron. Columns are laid out for SIMD.
	struct Batch {
		uint id[4][4]; // [corner][lane]
		Vec4 grad[3][3];
		Vec4 volume;
		Vec4 min_six;
		Vec4 lambda;
	};
	Array<Batch> batches;
	uint fem_cells = 0; // Exclude padding lanes.
	bool verify_fem = false;
	int fem_checks = 0; // Negative on first failed reference check.
	Array<Vec4> particles; // xyz and inverse mass
	float young = 0;
	Array<Vec3> targets;
	Vec3 side = Vec3::sZero();
	Vec3 shear_direction = Vec3::sZero();
	Vec3 belly_up = Vec3::sAxisY();
	float uphill_grip = 1.25f;
	float rest_height = 1;
	float width = 1;
	float height = 1;
	float shear = 0;
	float belly = 0;
	float rear = 0;
	float belly_start = 0;
	float floor_work = 0;
	Vec3 gravity_force = Vec3::sZero();
	Vec3 floor_friction = Vec3::sZero();
	Vec3 floor_support = Vec3::sZero();
	float floor_grip = 0;
	float floor_usage = 0;
	float contact_fraction = 0;
	float strain_rate = 0;
} mSlimePlayer;
