// Optimize may reorder cells. Cache planes in the final solver order.
if (!settings->mSlimeBoundary.empty()) {
	for (auto &face : settings->mSlimeBoundary) {
		auto p = [&](int i) { return JPH::Vec3(physics_vertices[face.mVertex[i]].mPosition); };
		face.mSixRestVolume = (p(1)-p(0)).Dot((p(2)-p(0)).Cross(p(3)-p(0)));
	}
	if (cacheable) {
		MutexLock lock(cached.mutex);
		cached.points = points;
		cached.cells = cells;
		cached.surface = surface;
		cached.opposite = opposite;
		cached.vertices = mesh_vertices;
		cached.indices = mesh_indices;
		cached.compliance = inverse_stiffness;
		cached.shrink = shrinking_factor;
		cached.rest = new JPH::SoftBodySharedSettings(*settings);
	}
} else if (settings->mSlimeCage) {
	const JPH::Vec3 origin(physics_vertices.back().mPosition);
	const float radius = (JPH::Vec3(physics_vertices.front().mPosition) - origin).Length();
	bool spherical = true;
	for (unsigned i = 0; i + 1 < physics_vertices.size(); ++i) {
		float r = (JPH::Vec3(physics_vertices[i].mPosition) - origin).Length();
		spherical &= Math::abs(r - radius) < 1e-5f * radius;
	}
	settings->mSlimeRadius = spherical ? radius : 0;
	for (const auto &cell : settings->mVolumeConstraints) {
		auto point = [&](int i) { return JPH::Vec3(physics_vertices[cell.mVertex[i]].mPosition); };
		JPH::Vec3 n = (point(2)-point(1)).Cross(point(3)-point(1)).Normalized();
		for (const auto &v : physics_vertices) {
			if (n.Dot(JPH::Vec3(v.mPosition) - point(1)) > 1e-5f * radius) {
				delete settings;
				ERR_FAIL_V_MSG(nullptr, "Reference distance queries require a convex SlimeCage3D.");
			}
		}
		settings->mSlimeNormals.push_back(n);
	}
}
