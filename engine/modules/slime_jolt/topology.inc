// An explicit boundary is already welded. Preserve the directed triangle
// order used by the script fallback, including the order of hinge impulses.
Dictionary SlimeCage3D::get_rest_neighbors() const {
	const Array rest = get_rest_surface();
	if (rest.is_empty()) {
		return Dictionary();
	}
	const PackedVector3Array points = rest[Mesh::ARRAY_VERTEX];
	const PackedInt32Array faces = rest[Mesh::ARRAY_INDEX];
	PackedInt32Array vertices;
	vertices.resize(points.size());
	Vector<PackedInt32Array> rings;
	rings.resize(points.size());
	PackedInt32Array *neighbors = rings.ptrw();
	HashMap<Vector2i, int> edges;
	edges.reserve(faces.size() / 2);
	TypedArray<Vector4i> hinges;
	for (int i = 0; i < faces.size(); i += 3) {
		for (int j = 0; j < 3; ++j) {
			const int a = faces[i + j];
			const int b = faces[i + (j + 1) % 3];
			const int c = faces[i + (j + 2) % 3];
			neighbors[a].push_back(b);
			const int *opposite = edges.getptr(Vector2i(b, a));
			if (opposite) {
				hinges.push_back(Vector4i(a, b, c, *opposite));
			} else {
				edges.insert(Vector2i(a, b), c);
			}
		}
	}
	TypedArray<PackedInt32Array> result;
	result.resize(points.size());
	for (int i = 0; i < points.size(); ++i) {
		vertices.write[i] = i;
		result[i] = neighbors[i];
	}
	Dictionary topology;
	topology["vertices"] = vertices;
	topology["neighbors"] = result;
	topology["hinges"] = hinges;
	return topology;
}

// Validate before publishing anything to the physics thread. Compact only
// exterior particles into Godot mesh order. Preserve the original cell IDs.
bool SlimeCage3D::set_tetrahedra(const PackedVector3Array &p_points, const PackedInt32Array &p_cells) {
	if (is_inside_tree() || p_points.size() < 4 || p_cells.is_empty() || p_cells.size() % 4) {
		return false;
	}
	HashSet<Vector3> unique;
	for (const Vector3 &p : p_points) {
		if (!p.is_finite() || unique.has(p)) {
			return false;
		}
		unique.insert(p);
	}
	struct Face {
		Vector3i tri;
		int opposite;
		bool shared;
	};
	HashMap<Vector3i, Face> faces;
	HashSet<int> used;
	faces.reserve(p_cells.size() / 2);
	used.reserve(p_points.size());
	PackedInt32Array cells = p_cells;
	int32_t *indices_ptr = cells.ptrw();
	for (int offset = 0; offset < cells.size(); offset += 4) {
		int *t = indices_ptr + offset;
		for (int i = 0; i < 4; ++i) {
			if (t[i] < 0 || t[i] >= p_points.size()) {
				return false;
			}
			used.insert(t[i]);
		}
		const Vector3 o = p_points[t[0]];
		const real_t det = (p_points[t[1]] - o).dot((p_points[t[2]] - o).cross(p_points[t[3]] - o));
		if (!Math::is_finite(det) || Math::abs(det) <= 1e-9f) {
			return false;
		}
		if (det < 0) {
			SWAP(t[2], t[3]);
		}
		for (int i = 0; i < 4; ++i) {
			Vector3i tri(t[(i+1)%4], t[(i+2)%4], t[(i+3)%4]);
			if (i & 1) {
				SWAP(tri.y, tri.z);
			}
			Vector3i key = tri;
			if (key.x > key.y) SWAP(key.x, key.y);
			if (key.y > key.z) SWAP(key.y, key.z);
			if (key.x > key.y) SWAP(key.x, key.y);
			Face *prior = faces.getptr(key);
			if (prior) {
				// Adjacent tetrahedra must lie on opposite sides.
				const Vector3 x = p_points[tri.x];
				if (prior->shared || (p_points[tri.y]-x).cross(p_points[tri.z]-x).dot(p_points[prior->opposite]-x) <= 0) {
					return false;
				}
				prior->shared = true;
			} else {
				faces.insert(key, Face{tri, t[i], false});
			}
		}
	}
	if (used.size() != unique.size()) {
		return false;
	}
	HashMap<int, int> remap;
	HashMap<Vector2i, int> incidence;
	remap.reserve(p_points.size());
	incidence.reserve(p_points.size() * 2);
	PackedInt32Array surface, opposite, indices;
	PackedVector3Array vertices, normals;
	for (const auto &entry : faces) {
		const Face &f = entry.value;
		if (f.shared) {
			continue;
		}
		Vector3i tri = f.tri;
		Vector3 n = (p_points[tri.y]-p_points[tri.x]).cross(p_points[tri.z]-p_points[tri.x]);
		for (int j = 2; j >= 0; --j) {
			const int a = tri[j], b = tri[(j+1)%3];
			const Vector2i edge(MIN(a,b), MAX(a,b));
			if (!incidence.has(edge)) {
				incidence.insert(edge, 0);
			}
			if (++incidence[edge] > 2) {
				return false;
			}
			if (!remap.has(a)) {
				remap.insert(a, vertices.size());
				vertices.push_back(p_points[a]);
				normals.push_back(Vector3());
				surface.push_back(a);
			}
			int idx = remap[a];
			indices.push_back(idx);
			normals.write[idx] += n;
		}
		opposite.push_back(f.opposite);
	}
	if (indices.is_empty()) {
		return false;
	}
	for (int i = 0; i < normals.size(); ++i) {
		normals.write[i].normalize();
	}
	Array arrays;
	arrays.resize(Mesh::ARRAY_MAX);
	arrays[Mesh::ARRAY_VERTEX] = vertices;
	arrays[Mesh::ARRAY_INDEX] = indices;
	arrays[Mesh::ARRAY_NORMAL] = normals;
	Ref<ArrayMesh> boundary;
	boundary.instantiate();
	// Keep the first frame's validated CPU streams. Upload once, without
	// reading the same data back from the GPU for physics and render setup.
	RenderingServerTypes::SurfaceData upload;
	RID prepared;
	if (slime_uses_project_radius(get_instance_id())) {
		const Error err = RS::get_singleton()->mesh_create_surface_data_from_arrays(&upload, RSE::PRIMITIVE_TRIANGLES,
				arrays, TypedArray<Array>(), Dictionary(), Mesh::ARRAY_FLAG_USE_DYNAMIC_UPDATE);
		ERR_FAIL_COND_V(err != OK, false);
		boundary->add_surface(upload.format, Mesh::PRIMITIVE_TRIANGLES, upload.vertex_data, upload.attribute_data,
				upload.skin_data, upload.vertex_count, upload.index_data, upload.index_count, upload.aabb);
		prepared = boundary->get_rid();
	} else {
		boundary->add_surface_from_arrays(Mesh::PRIMITIVE_TRIANGLES, arrays);
	}
	{
		MutexLock lock(registry_mutex);
		auto &state = registered_cages[get_instance_id()];
		pending_uploads.erase(state.prepared_mesh);
		state.claimed = false;
		state.initialized = false;
		state.prepared_mesh = prepared;
		if (prepared.is_valid()) {
			pending_uploads.insert(prepared, upload);
			state.rest_vertices = vertices;
			state.rest_indices = indices;
		}
		state.points = p_points;
		state.cells = cells;
		state.surface = surface;
		state.opposite = opposite;
		state.sample = SlimeSnapshot();
	}
	set_mesh(boundary);
	return true;
}
