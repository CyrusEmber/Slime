auto &motion = static_cast<JPH::SoftBodyMotionProperties &>(*jolt_body->GetMotionPropertiesUnchecked());
const auto *rest = motion.GetSettings();
if (rest->mSlimeCage) {
	extern void slime_exchange(ObjectID, float &, float &, uint64_t, float, uint64_t, float);
	auto &state = motion.mCage;
	float height = state.height, softness = state.softness;
	slime_exchange(get_instance_id(), height, softness, state.steps, state.min_volume, state.contacts, state.slip_loss);
	if (state.height != height || state.softness != softness) {
		// Keep the requested strain within a single step of what the cage
		// actually achieved. A blocked actuator cannot wind up indefinitely.
		unsigned top = 0, bottom = 0;
		for (unsigned i = 1; i < rest->mSlimeSurfaceCount; ++i) {
			float y = rest->mVertices[i].mPosition.y;
			if (y > rest->mVertices[top].mPosition.y) top = i;
			if (y < rest->mVertices[bottom].mPosition.y) bottom = i;
		}
		float span = rest->mVertices[top].mPosition.y - rest->mVertices[bottom].mPosition.y;
		// Use the same strain rate in both directions. A faster contraction
		// produces a cumulative rotation on repeated free-space cycles.
		float target = Math::move_toward(state.height, height, 0.85f * p_step);
		if (span > 1e-6f && height > state.height) {
			const auto axis = motion.GetVertex(top).mPosition - motion.GetVertex(bottom).mPosition;
			float achieved = axis.Length() / span;
			// An elastic load at a hard stop should not continue to turn the
			// cage. Back off to the achieved length until clearance returns.
			target = MIN(target, MAX(0.5f, achieved + 0.9f * p_step));
			if (state.confined) {
				// Keep a small preload against both supports so contact
				// doesn't alternate between full drive and a free rebound.
				target = MIN(target, MAX(0.5f, Math::abs(axis.GetY()) / span + 0.15f * p_step));
			}
		}
		state.height = target;
		state.softness = softness;
		if (state.edges.empty()) {
			state.edges = rest->mEdgeConstraints;
		}
		float horizontal = 1.0f / Math::sqrt(state.height);
		JPH::Vec3 stretch(horizontal, state.height, horizontal);
		for (size_t i = 0; i < state.edges.size(); ++i) {
			auto &edge = state.edges[i];
			const auto &vertices = rest->mVertices;
			JPH::Vec3 a(vertices[edge.mVertex[0]].mPosition);
			JPH::Vec3 b(vertices[edge.mVertex[1]].mPosition);
			edge.mRestLength = ((a - b) * stretch).Length();
			edge.mCompliance = softness * rest->mEdgeConstraints[i].mCompliance;
		}
	}
}
