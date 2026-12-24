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
	struct Element {
		Vec3 grad[3]; // Gradients of the three non-origin shape functions.
		float lambda = 0;
	};
	Array<Element> elements;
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
