#pragma once

#include "core/os/os.h"
#include <Jolt/Physics/SoftBody/SoftBodySharedSettings.h>

// One immutable rest configuration per physics space. The private Jolt
// update groups are part of the copy, as are our boundary extensions.
struct SlimeCageTemplate {
	Mutex mutex;
	JPH::RefConst<JPH::SoftBodySharedSettings> rest;
	PackedVector3Array points, vertices;
	PackedInt32Array cells, surface, opposite, indices;
	float compliance = 0;
	float shrink = 0;

	static bool enabled() {
		static const bool use_template = OS::get_singleton()->get_environment("SLIME_CAGE_TEMPLATE") != "0";
		return use_template;
	}
};
