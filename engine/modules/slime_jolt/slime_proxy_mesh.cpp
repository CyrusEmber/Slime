#include "slime_proxy_mesh.h"

#include "core/object/class_db.h"
#include "scene/resources/mesh.h"

void SlimeProxyMesh::_bind_methods() {
	ClassDB::bind_method(D_METHOD("merge", "pieces"), &SlimeProxyMesh::merge);
	ClassDB::bind_method(D_METHOD("crown_atlas", "surface", "bounds", "tile", "views"), &SlimeProxyMesh::crown_atlas);
}

Array SlimeProxyMesh::merge(const Array &p_pieces) const {
	PackedVector3Array positions, normals;
	PackedFloat32Array tangents;
	PackedVector2Array uv;
	PackedColorArray colors;
	PackedInt32Array indices, remap;
	for (int n = 0; n < p_pieces.size(); ++n) {
		if (p_pieces[n].get_type() != Variant::ARRAY) {
			return Array();
		}
		const Array item = p_pieces[n];
		if (item.size() != 2 || item[0].get_type() != Variant::TRANSFORM3D || item[1].get_type() != Variant::ARRAY) {
			return Array();
		}
		const Transform3D frame = item[0];
		const Array data = item[1];
		if (!frame.is_finite() || !frame.basis.is_rotation() || data.size() != Mesh::ARRAY_MAX) {
			return Array();
		}
		const PackedVector3Array p = data[Mesh::ARRAY_VERTEX], normal = data[Mesh::ARRAY_NORMAL];
		const PackedVector2Array chart = data[Mesh::ARRAY_TEX_UV];
		const PackedFloat32Array tangent = data[Mesh::ARRAY_TANGENT];
		const PackedColorArray tint = data[Mesh::ARRAY_COLOR];
		const PackedInt32Array triangles = data[Mesh::ARRAY_INDEX];
		const int count = p.size();
		if (count == 0 || normal.size() != count || chart.size() != count || tangent.size() != count * 4LL ||
				tint.size() != count || triangles.is_empty() || triangles.size() % 3) {
			return Array();
		}
		// Compact only referenced vertices. Preserve UV, normal and color seams.
		remap.resize(count);
		remap.fill(-1);
		int32_t *map = remap.ptrw();
		for (int32_t i : triangles) {
			if (i < 0 || i >= count) {
				return Array();
			}
			if (map[i] < 0) {
				map[i] = positions.size();
				positions.push_back(frame.xform(p[i]));
				normals.push_back(frame.basis.xform(normal[i]));
				const Vector3 u = frame.basis.xform(Vector3(tangent[4 * i], tangent[4 * i + 1], tangent[4 * i + 2]));
				tangents.push_back(u.x);
				tangents.push_back(u.y);
				tangents.push_back(u.z);
				tangents.push_back(tangent[4 * i + 3]);
				uv.push_back(chart[i]);
				colors.push_back(tint[i]);
			}
			indices.push_back(map[i]);
		}
	}
	Array result;
	if (!indices.is_empty()) {
		result.resize(Mesh::ARRAY_MAX);
		result[Mesh::ARRAY_VERTEX] = positions;
		result[Mesh::ARRAY_NORMAL] = normals;
		result[Mesh::ARRAY_TANGENT] = tangents;
		result[Mesh::ARRAY_TEX_UV] = uv;
		result[Mesh::ARRAY_COLOR] = colors;
		result[Mesh::ARRAY_INDEX] = indices;
	}
	return result;
}

// Rasterize the existing distant crown into orthographic color/normal tiles.
// This runs once per shared recipe. Neither the sun nor fog is baked into it.
PackedByteArray SlimeProxyMesh::crown_atlas(const Array &p_surface, const AABB &p_bounds, int p_tile, int p_views) const {
	PackedByteArray image;
	if (p_surface.size() != Mesh::ARRAY_MAX || p_tile < 8 || p_tile > 128 || p_views < 4 || p_views > 24 ||
			!p_bounds.is_finite() || !p_bounds.has_volume()) {
		return image;
	}
	const PackedVector3Array points = p_surface[Mesh::ARRAY_VERTEX], normals = p_surface[Mesh::ARRAY_NORMAL];
	const PackedColorArray colors = p_surface[Mesh::ARRAY_COLOR];
	const PackedInt32Array faces = p_surface[Mesh::ARRAY_INDEX];
	if (points.is_empty() || normals.size() != points.size() || colors.size() != points.size() || faces.is_empty() || faces.size() % 3) {
		return image;
	}
	for (int32_t i : faces) {
		if (i < 0 || i >= points.size()) {
			return image;
		}
	}
	// Concentrate directions around typical travel elevations and keep both poles.
	constexpr int rows = 7;
	constexpr int degrees[rows] = { -90, -45, -18, 0, 18, 45, 90 };
	const int stride = p_views * p_tile;
	const int plane = stride * rows * p_tile;
	const real_t scale = (p_tile - 2) / p_bounds.size.length();
	const Vector3 center = p_bounds.get_center();
	image.resize(plane * 8);
	image.fill(0);
	uint8_t *pixels = image.ptrw();
	Vector<Vector3> projected;
	projected.resize(points.size());
	Vector3 *vertices = projected.ptrw();
	Vector<real_t> depth;
	depth.resize(p_tile * p_tile);
	for (int y = 0; y < rows; ++y) {
		const real_t pitch = degrees[y] * Math::PI / 180;
		for (int x = 0; x < p_views; ++x) {
			const real_t angle = x * Math::TAU / p_views;
			const Vector3 view(Math::sin(angle) * Math::cos(pitch), Math::sin(pitch), Math::cos(angle) * Math::cos(pitch));
			const Vector3 right(Math::cos(angle), 0.0, -Math::sin(angle));
			const Vector3 up = view.cross(right);
			depth.fill(-1e20f);
			real_t *z = depth.ptrw();
			for (int i = 0; i < points.size(); ++i) {
				const Vector3 p = (points[i] - center) * scale;
				vertices[i] = Vector3(right.dot(p) + p_tile * 0.5, up.dot(p) + p_tile * 0.5, view.dot(p));
			}
			for (int i = 0; i < faces.size(); i += 3) {
				const int a = faces[i], b = faces[i + 1], c = faces[i + 2];
				const Vector3 start = vertices[a];
				const Vector3 u = vertices[b] - start, v = vertices[c] - start;
				const real_t determinant = u.x * v.y - u.y * v.x;
				if (Math::is_zero_approx(determinant)) {
					continue;
				}
				const Vector3 lo = start.min(vertices[b]).min(vertices[c]);
				const Vector3 hi = start.max(vertices[b]).max(vertices[c]);
				const int x0 = MAX(0, int(lo.x)), x1 = MIN(p_tile - 1, int(hi.x));
				const int y0 = MAX(0, int(lo.y)), y1 = MIN(p_tile - 1, int(hi.y));
				for (int row = y0; row <= y1; ++row) {
					for (int col = x0; col <= x1; ++col) {
						const real_t px = col + 0.5 - start.x, py = row + 0.5 - start.y;
						const real_t s = (v.y * px - v.x * py) / determinant;
						const real_t t = (u.x * py - u.y * px) / determinant;
						if (s < 0 || t < 0 || s + t > 1.0) {
							continue;
						}
						const real_t d = start.z + s * u.z + t * v.z;
						real_t &old = z[row * p_tile + col];
						if (d <= old) {
							continue;
						}
						old = d;
						const Color tint = colors[a] * (1 - s - t) + colors[b] * s + colors[c] * t;
						Vector3 n = (normals[a] * (1 - s - t) + normals[b] * s + normals[c] * t).normalized();
						if (view.dot(n) < 0) {
							n = -n;
						}
						const int index = (row + y * p_tile) * stride + x * p_tile + col;
						for (int k = 0; k < 3; ++k) {
							pixels[index * 4 + k] = uint8_t(CLAMP(tint[k] * 255.0f + 0.5f, 0.0f, 255.0f));
							pixels[(plane + index) * 4 + k] = uint8_t(CLAMP(n[k] * 127.5f + 127.5f, 0.0f, 255.0f));
						}
						pixels[index * 4 + 3] = 255;
						pixels[(plane + index) * 4 + 3] = uint8_t(CLAMP(d * 255.0f / p_tile + 127.5f, 0.0f, 255.0f));
					}
				}
			}
		}
	}
	return image;
}
