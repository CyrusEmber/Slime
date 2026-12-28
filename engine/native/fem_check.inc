// Test-only checks, requested by xpbd_player. Never modify the live simulation.
// Walk the original incidence list of each particle in the order it is consumed.
static bool CheckFEMOrder(const Motion &m) {
	const auto &cells = m.GetSettings()->mVolumeConstraints;
	const auto &batches = m.mSlimePlayer.batches;
	Array<Array<uint>> pending(m.GetVertices().size());
	Array<uint> last(pending.size(), 0);
	for (uint i = uint(cells.size()); i > 0; --i)
		for (uint id : cells[i - 1].mVertex)
			pending[id].push_back(i - 1);
	for (uint i = 0; i < batches.size(); ++i) {
		const auto &e = batches[i];
		for (int lane = 0; lane < 4; ++lane) {
			const uint first = e.id[0][lane];
			if (lane && first == e.id[0][0]) {
				for (int j = 0; j < 4; ++j)
					if (e.id[j][lane] != e.id[j][0])
						return false;
				if (e.volume[lane] != e.volume[0] || e.min_six[lane] != e.min_six[0])
					return false;
				continue;
			}
			if (first >= pending.size() || pending[first].empty())
				return false;
			const uint index = pending[first].back();
			for (int j = 0; j < 4; ++j) {
				const uint id = e.id[j][lane];
				if (id != cells[index].mVertex[j] || last[id] == i + 1 || pending[id].empty() || pending[id].back() != index)
					return false;
				last[id] = i + 1;
				pending[id].pop_back();
			}
		}
	}
	for (const auto &remaining : pending)
		if (!remaining.empty())
			return false;
	return true;
}

// A mixed batch with a collapsing cell, a fixed one, a rest cell and padding.
// Only the apex is movable, so one projection must lift it to z = 0.2.
static bool CheckFEMGuards() {
	Motion::PlayerMotion test;
	test.particles.resize(12);
	auto &e = test.batches.emplace_back();
	e.volume = Vec4::sReplicate(1.0f / 6.0f);
	e.min_six = Vec4::sReplicate(0.2f);
	e.lambda = Vec4::sReplicate(1.0f);
	for (int j = 0; j < 3; ++j)
		for (int k = 0; k < 3; ++k)
			e.grad[j][k] = Vec4::sReplicate(j == k ? 1.0f : 0.0f);
	for (uint lane = 0; lane < 4; ++lane) {
		const uint base = 4 * (lane % 3);
		for (uint j = 0; j < 4; ++j)
			e.id[j][lane] = base + j;
		test.particles[base] = Vec4::sZero();
		test.particles[base + 1] = Vec4(1, 0, 0, 0);
		test.particles[base + 2] = Vec4(0, 1, 0, 0);
		test.particles[base + 3] = Vec4(0, 0, lane == 2 ? 1.0f : 0.1f, lane == 1 ? 0.0f : 1.0f);
	}
	SlimeTiming probe;
	SweepPlayerFEM<true>(test, 1.0f, &probe);
	return probe.fem_collapsed == 2 && e.lambda == Vec4::sZero() &&
			test.particles[3] == Vec4(0, 0, 0.2f, 1) && test.particles[7] == Vec4(0, 0, 0.1f, 0) &&
			test.particles[11] == Vec4(0, 0, 1, 1);
}

// Scalar XPBD in original Jolt order, independent of packed gradients and padding.
// Same St Venant-Kirchhoff formulation and license as fem.inc.
static void SweepReference(const Motion &m, Array<Vec3> &positions, Array<float> &lambda, float alpha, bool forward) {
	constexpr float poisson = 0.36f;
	constexpr float mu = 0.5f / (1.0f + poisson);
	constexpr float lame = 2.0f * mu * poisson / (1.0f - 2.0f * poisson);
	const auto &cells = m.GetSettings()->mVolumeConstraints;
	const auto &targets = m.mSlimePlayer.targets;
	const uint count = uint(cells.size());
	for (uint k = 0; k < count; ++k) {
		const uint i = forward ? k : count - 1 - k;
		const auto &cell = cells[i];
		const auto *id = cell.mVertex;
		const float min_six = 0.2f * cell.mSixRestVolume;
		Vec3 x = positions[id[0]];
		Vec3 a = positions[id[1]] - x;
		Vec3 b = positions[id[2]] - x;
		Vec3 c = positions[id[3]] - x;
		Vec3 g[4];
		float scale;
		// Green strain alone cannot distinguish a reflection from a rotation.
		// In a collapsing element project a unilateral signed-volume floor.
		const Vec3 bc = b.Cross(c);
		float six = a.Dot(bc);
		if (six < min_six) {
			g[1] = bc;
			g[2] = c.Cross(a);
			g[3] = a.Cross(b);
			g[0] = -g[1] - g[2] - g[3];
			float weight = 0;
			for (int j = 0; j < 4; ++j)
				weight += m.GetVertex(id[j]).mInvMass * g[j].LengthSq();
			if (weight < 1e-20f)
				continue;
			scale = (min_six - six) / weight;
		} else {
			// F = Ds Dm^-1, E = (F^T F - I)/2. Only six strain entries are unique.
			const auto a0 = targets[id[1]] - targets[id[0]];
			const auto b0 = targets[id[2]] - targets[id[0]];
			const auto c0 = targets[id[3]] - targets[id[0]];
			const float inv = 1.0f / a0.Dot(b0.Cross(c0));
			const Vec3 grad[] = { b0.Cross(c0) * inv, c0.Cross(a0) * inv, a0.Cross(b0) * inv };
			auto column = [&](int j) { return a * grad[0][j] + b * grad[1][j] + c * grad[2][j]; };
			Vec3 u = column(0), v = column(1), w = column(2);
			float xx = 0.5f * (u.LengthSq() - 1), yy = 0.5f * (v.LengthSq() - 1), zz = 0.5f * (w.LengthSq() - 1);
			float xy = 0.5f * u.Dot(v), xz = 0.5f * u.Dot(w), yz = 0.5f * v.Dot(w);
			float tr = xx + yy + zz;
			float norm = xx*xx + yy*yy + zz*zz + 2*(xy*xy + xz*xz + yz*yz);
			const float volume = (cell.mSixRestVolume / 6.0f);
			float c2 = volume * (2*mu*norm + lame*tr*tr);
			if (c2 < 1e-18f)
				continue;
			// First Piola stress and gradient of energy normalized by Young's modulus.
			Vec3 px = u * (2*mu*xx + lame*tr) + (v*xy + w*xz) * (2*mu);
			Vec3 py = v * (2*mu*yy + lame*tr) + (u*xy + w*yz) * (2*mu);
			Vec3 pz = w * (2*mu*zz + lame*tr) + (u*xz + v*yz) * (2*mu);
			for (int j = 0; j < 3; ++j) {
				const auto &r = grad[j];
				g[j+1] = (px*r[0] + py*r[1] + pz*r[2]) * volume;
			}
			g[0] = -g[1] - g[2] - g[3];
			float denom = alpha * c2;
			for (int j = 0; j < 4; ++j)
				denom += m.GetVertex(id[j]).mInvMass * g[j].LengthSq();
			// C = sqrt(2 U/E). Apply grad U/E directly and store the true XPBD multiplier.
			float constraint = sqrt(c2);
			scale = -constraint * (constraint + alpha * lambda[i]) / denom;
			lambda[i] += scale * constraint;
		}
		for (int j = 0; j < 4; ++j) {
			positions[id[j]] += g[j] * (scale * m.GetVertex(id[j]).mInvMass);
		}
	}
}

static bool CheckFEMReference(const Motion &m, float alpha) {
	const auto &vertices = m.GetVertices();
	Array<Vec3> positions(vertices.size());
	Array<float> lambda(m.GetSettings()->mVolumeConstraints.size(), 0.0f);
	for (size_t i = 0; i < vertices.size(); ++i)
		positions[i] = vertices[i].mPosition;
	SweepReference(m, positions, lambda, alpha, true);
	SweepReference(m, positions, lambda, alpha, false);
	for (size_t i = 0; i < vertices.size(); ++i)
		if (m.mSlimePlayer.particles[i] != Vec4(positions[i], vertices[i].mInvMass))
			return false;
	return true;
}
