// Damped recovery relative to the moving center, after material projection.
static void DrivePlayer(Motion &m, Context &context, uint steps) {
	auto &drive = m.mSlimePlayer;
	auto &vertices = m.GetVertices();
	const float dt = context.mSubStepDeltaTime;
	const float inv_count = 1.0f / float(vertices.size());
	Vec3 center = Vec3::sZero(), previous = Vec3::sZero();
	for (const auto &v : vertices) {
		center += v.mPosition;
		previous += v.mPreviousPosition;
	}
	center *= inv_count;
	previous *= inv_count;
	// The shape constraint is compliant, including at rest. Preserve the
	// center of mass, and let the subsequent collision projection win.
	const float spring = dt * dt / (0.0011f + dt * dt);
	const float damping = min(0.45f, dt * 32.0f);
	float strain = 0;
	Vec3 correction = Vec3::sZero();
	for (uint i = 0; i < vertices.size(); ++i) {
		auto &v = vertices[i];
		if (v.mInvMass == 0)
			continue;
		const Vec3 offset = v.mPosition - center;
		const Vec3 change = offset - (v.mPreviousPosition - previous);
		strain += abs(change.Dot(offset)) / max(0.0001f, offset.LengthSq());
		if (drive.chamber) {
			const Vec3 rest(m.GetSettings()->mVertices[i].mPosition);
			const bool stalk = rest.GetY() > 1;
			const bool paddle = drive.paddles && rest.LengthSq() > 1.001f;
			const float radius = drive.patch.GetY() > 1 ? 0.19f : 0.46f;
			const float w = stalk != (drive.patch.GetY() > 1) ? 0.0f : max(0.0f, 1.0f - (rest - drive.patch).LengthSq() / (radius * radius));
			// Suspend the body in the moving frame. Leave the stalk free to bend.
			const Vec3 change_local = (drive.targets[i] - offset) * ((stalk || paddle) ? dt * dt * 65 : spring)
					- change * (paddle ? dt * 12.0f : damping) + drive.load * (w * w * dt * dt);
			v.mPosition += change_local;
			correction += change_local;
			continue;
		}
		v.mPosition += (drive.targets[i] - offset) * spring - change * damping;
	}
	// Suspension is integrated separately by the chamber controller.
	if (drive.chamber)
		for (auto &v : vertices)
			v.mPosition -= correction * inv_count;
	drive.strain_rate += strain * inv_count / (dt * steps);
}
