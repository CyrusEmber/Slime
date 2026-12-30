// Explicit tetrahedra supply all their own edges. Only regular surfaces and
// center-fan cages need Jolt's skin constraints before Optimize remaps them.
extern bool slime_is_cage(ObjectID);
extern bool slime_is_player(ObjectID);
extern bool slime_topology(ObjectID, PackedVector3Array &, PackedInt32Array &, PackedInt32Array &, PackedInt32Array &);
PackedVector3Array points;
PackedInt32Array cells, surface, opposite;
const bool explicit_volume = slime_topology(get_instance_id(), points, cells, surface, opposite);
// Surface welding and mesh_to_physics belong to this particular body.
// Only the expensive rest constraints and their solver order can be reused.
auto &cached = space->slime_cage_template;
const bool cacheable = explicit_volume && pinned_vertices.is_empty() &&
		body_position == JPH::RVec3::sZero() && slime_is_player(get_instance_id()) && SlimeCageTemplate::enabled();
if (cacheable) {
	MutexLock lock(cached.mutex);
	if (cached.rest != nullptr && cached.compliance == inverse_stiffness && cached.shrink == shrinking_factor &&
			cached.points == points && cached.cells == cells && cached.surface == surface && cached.opposite == opposite &&
			cached.vertices == mesh_vertices && cached.indices == mesh_indices) {
		*settings = *cached.rest;
		return settings;
	}
}
if (!explicit_volume) {
	settings->CreateConstraints(&vertex_attrib, 1, JPH::SoftBodySharedSettings::EBendType::None);
}
if (explicit_volume) {
	if (surface.size() != int(physics_vertices.size()) || opposite.size() != int(physics_faces.size())) {
		delete settings;
		ERR_FAIL_V_MSG(nullptr, "Slime cage boundary changed after binding.");
	}
	settings->mSlimeCage = true;
	settings->mSlimeSurfaceCount = unsigned(physics_vertices.size());
	PackedInt32Array ids;
	ids.resize(points.size());
	ids.fill(-1);
	for (int i = 0; i < surface.size(); ++i) {
		ids.write[surface[i]] = mesh_to_physics[i];
	}
	for (int i = 0; i < points.size(); ++i) {
		if (ids[i] < 0) {
			ids.write[i] = int(physics_vertices.size());
			auto p = points[i];
			physics_vertices.emplace_back(JPH::Float3(float(p.x-body_position.GetX()),
					float(p.y-body_position.GetY()), float(p.z-body_position.GetZ())));
		}
	}
	HashSet<Vector2i> edges;
	edges.reserve(cells.size() / 2);
	settings->mEdgeConstraints.reserve(cells.size() / 2);
	settings->mVolumeConstraints.reserve(cells.size() / 4);
	for (int i = 0; i < cells.size(); i += 4) {
		auto v = [&](int j) { return ids[cells[i+j]]; };
		settings->mVolumeConstraints.emplace_back(v(0), v(1), v(2), v(3), 1e-7f);
		for (int a = 0; a < 4; ++a) {
			for (int b = a+1; b < 4; ++b) {
				Vector2i edge(MIN(v(a), v(b)), MAX(v(a), v(b)));
				if (!edges.has(edge)) {
					settings->mEdgeConstraints.emplace_back(edge.x, edge.y, inverse_stiffness);
					edges.insert(edge);
				}
			}
		}
	}
	for (int i = 0; i < opposite.size(); ++i) {
		const auto *tri = physics_faces[i].mVertex;
		settings->mSlimeBoundary.push_back({{unsigned(ids[opposite[i]]), tri[0], tri[1], tri[2]}, 0});
	}
	settings->CalculateEdgeLengths();
	settings->CalculateVolumeConstraintVolumes();
} else if (slime_is_cage(get_instance_id())) {
	JPH::Vec3 center = JPH::Vec3::sZero();
	for (const auto &v : physics_vertices) {
		center += JPH::Vec3(v.mPosition);
	}
	const unsigned count = (unsigned)physics_vertices.size();
	const bool player = slime_is_player(get_instance_id());
	settings->mSlimeSurfaceCount = count;
	ERR_FAIL_COND_V(count < 4, nullptr);
	center /= float(count);
	for (const auto &face : physics_faces) {
		const unsigned *ids = face.mVertex;
		auto local = [&](unsigned i) { return JPH::Vec3(physics_vertices[i].mPosition) - center; };
		const float det = local(ids[0]).Dot(local(ids[1]).Cross(local(ids[2])));
		if (!Math::is_finite(det) || det <= 1e-9f) {
			delete settings;
			ERR_FAIL_V_MSG(nullptr, "SlimeCage3D requires an outward, convex, nondegenerate skin.");
		}
		settings->mVolumeConstraints.emplace_back(count, ids[0], ids[1], ids[2], player ? 0.00015f : 1e-7f);
	}
	JPH::Float3 origin;
	center.StoreFloat3(&origin);
	physics_vertices.emplace_back(origin);
	for (unsigned i = 0; i < count; ++i) {
		// Hundreds of spokes share one center. Distribute radial stiffness over the fan.
		settings->mEdgeConstraints.emplace_back(i, count, player ? inverse_stiffness * count : inverse_stiffness);
	}
	settings->CalculateEdgeLengths();
	settings->CalculateVolumeConstraintVolumes();
	settings->mSlimeCage = true;
}
