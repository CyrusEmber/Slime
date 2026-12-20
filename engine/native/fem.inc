// St Venant-Kirchhoff element adapted from PositionBasedDynamics 10a70bc,
// XPBD::solve_FEMTetraConstraint and computeGradCGreen (../PBD-LICENSE.txt).
// Each active rest matrix includes the player's volume-preserving drive.
static void SolvePlayerFEM(Motion &m, float dt) {
	const float young = m.mSlimePlayer.young;
	if (young <= 0)
		return;
	constexpr float poisson = 0.36f;
	constexpr float mu = 0.5f / (1.0f + poisson);
	constexpr float lame = 2.0f * mu * poisson / (1.0f - 2.0f * poisson);
	const float alpha = 1.0f / (young * dt * dt);
	const auto &cells = m.GetSettings()->mVolumeConstraints;
	auto &elements = m.mSlimePlayer.elements;
	auto &vertices = m.GetVertices();
	for (uint pass = 0; pass < 2; ++pass) {
		for (uint k = 0; k < cells.size(); ++k) {
			const uint i = pass == 0 ? k : uint(cells.size()) - 1 - k;
			auto &e = elements[i];
			if (pass == 0)
				e.lambda = 0;
			const auto &cell = cells[i];
			const auto *id = cell.mVertex;
			Vec3 x = vertices[id[0]].mPosition;
			Vec3 a = vertices[id[1]].mPosition - x;
			Vec3 b = vertices[id[2]].mPosition - x;
			Vec3 c = vertices[id[3]].mPosition - x;
			Vec3 g[4];
			float scale;
			// Green strain alone cannot distinguish a reflection from a rotation.
			// In a collapsing element project a unilateral signed-volume floor.
			float six = a.Dot(b.Cross(c));
			if (six < 0.2f * cell.mSixRestVolume) {
				g[1] = b.Cross(c);
				g[2] = c.Cross(a);
				g[3] = a.Cross(b);
				g[0] = -g[1] - g[2] - g[3];
				float weight = 0;
				for (int j = 0; j < 4; ++j)
					weight += vertices[id[j]].mInvMass * g[j].LengthSq();
				if (weight < 1e-20f)
					continue;
				scale = (0.2f * cell.mSixRestVolume - six) / weight;
				e.lambda = 0;
			} else {
				// F = Ds Dm^-1, E = (F^T F - I)/2. Only six strain entries are unique.
				auto column = [&](int j) { return a * e.grad[0][j] + b * e.grad[1][j] + c * e.grad[2][j]; };
				Vec3 u = column(0), v = column(1), w = column(2);
				float xx = 0.5f * (u.LengthSq() - 1), yy = 0.5f * (v.LengthSq() - 1), zz = 0.5f * (w.LengthSq() - 1);
				float xy = 0.5f * u.Dot(v), xz = 0.5f * u.Dot(w), yz = 0.5f * v.Dot(w);
				float tr = xx + yy + zz;
				float norm = xx*xx + yy*yy + zz*zz + 2*(xy*xy + xz*xz + yz*yz);
				float volume = cell.mSixRestVolume / 6.0f;
				float c2 = volume * (2*mu*norm + lame*tr*tr);
				if (c2 < 1e-18f)
					continue;
				// First Piola stress and gradient of energy normalized by Young's modulus.
				Vec3 px = u * (2*mu*xx + lame*tr) + (v*xy + w*xz) * (2*mu);
				Vec3 py = v * (2*mu*yy + lame*tr) + (u*xy + w*yz) * (2*mu);
				Vec3 pz = w * (2*mu*zz + lame*tr) + (u*xz + v*yz) * (2*mu);
				for (int j = 0; j < 3; ++j) {
					Vec3 r = e.grad[j];
					g[j+1] = (px*r.GetX() + py*r.GetY() + pz*r.GetZ()) * volume;
				}
				g[0] = -g[1] - g[2] - g[3];
				float denom = alpha * c2;
				for (int j = 0; j < 4; ++j)
					denom += vertices[id[j]].mInvMass * g[j].LengthSq();
				// C = sqrt(2 U/E). Apply grad U/E directly and store the true XPBD multiplier.
				float constraint = sqrt(c2);
				scale = -constraint * (constraint + alpha * e.lambda) / denom;
				e.lambda += scale * constraint;
			}
			for (int j = 0; j < 4; ++j) {
				auto &vertex = vertices[id[j]];
				vertex.mPosition += g[j] * (scale * vertex.mInvMass);
			}
		}
	}
}
