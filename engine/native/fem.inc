// St Venant-Kirchhoff element adapted from PositionBasedDynamics 10a70bc,
// XPBD::solve_FEMTetraConstraint and computeGradCGreen (../PBD-LICENSE.txt).
// Each active rest matrix includes the player's volume-preserving drive.
struct FEMVector {
	Vec4 x, y, z;

	FEMVector operator+(const FEMVector &v) const { return {x + v.x, y + v.y, z + v.z}; }
	FEMVector operator-(const FEMVector &v) const { return {x - v.x, y - v.y, z - v.z}; }
	FEMVector operator-() const { return {-x, -y, -z}; }
	FEMVector operator*(Vec4Arg s) const { return {x * s, y * s, z * s}; }
	Vec4 Dot(const FEMVector &v) const { return x * v.x + y * v.y + z * v.z; }
	FEMVector Cross(const FEMVector &v) const {
		return {y * v.z - z * v.y, z * v.x - x * v.z, x * v.y - y * v.x};
	}
	static FEMVector Select(const FEMVector &a, const FEMVector &b, UVec4Arg mask) {
		return {Vec4::sSelect(a.x, b.x, mask), Vec4::sSelect(a.y, b.y, mask), Vec4::sSelect(a.z, b.z, mask)};
	}
};

template <bool Forward>
static void SweepPlayerFEM(Motion::PlayerMotion &player, float alpha, SlimeTiming *probe) {
	constexpr float poisson = 0.36f;
	constexpr float mu = 0.5f / (1.0f + poisson);
	const Vec4 twice_mu = Vec4::sReplicate(2.0f * mu);
	// For chamber DNA hold K = lambda + 2 mu / 3 fixed at the default modulus.
	constexpr float lambda0 = 2.0f * mu * poisson / (1.0f - 2.0f * poisson);
	const Vec4 lame = Vec4::sReplicate(player.chamber ?
			(lambda0 + 2 * mu / 3) * 1200.0f / player.young - 2 * mu / 3 : lambda0);
	const Vec4 one = Vec4::sReplicate(1.0f);
	const Vec4 zero = Vec4::sZero();
	auto *particles = player.particles.data();
	const uint count = uint(player.batches.size());
	for (uint k = 0; k < count; ++k) {
		auto &e = player.batches[Forward ? k : count - 1 - k];
		FEMVector p[4], g[4];
		Vec4 inv_mass[4];
		// Constant corner indices keep packet loads and transposes inline.
		auto gather = [&](int j) {
			const auto *id = e.id[j];
			const Mat44 rows = Mat44(particles[id[0]], particles[id[1]], particles[id[2]], particles[id[3]]).Transposed();
			p[j] = {rows.GetColumn4(0), rows.GetColumn4(1), rows.GetColumn4(2)};
			inv_mass[j] = rows.GetColumn4(3);
		};
		gather(0);
		gather(1);
		gather(2);
		gather(3);
		const auto a = p[1] - p[0], b = p[2] - p[0], c = p[3] - p[0];
		const auto bc = b.Cross(c);
		const Vec4 six = a.Dot(bc);
		const auto collapsed = Vec4::sLess(six, e.min_six);

		// F = Ds Dm^-1, E = (F^T F - I)/2. Only six strain entries are unique.
		auto column = [&](int j) { return a * e.grad[0][j] + b * e.grad[1][j] + c * e.grad[2][j]; };
		const auto u = column(0), v = column(1), w = column(2);
		const Vec4 xx = (u.Dot(u) - one) * 0.5f, yy = (v.Dot(v) - one) * 0.5f, zz = (w.Dot(w) - one) * 0.5f;
		const Vec4 xy = u.Dot(v) * 0.5f, xz = u.Dot(w) * 0.5f, yz = v.Dot(w) * 0.5f;
		const Vec4 tr = xx + yy + zz;
		const Vec4 norm = xx*xx + yy*yy + zz*zz + (xy*xy + xz*xz + yz*yz) * 2.0f;
		const Vec4 c2 = e.volume * (twice_mu*norm + lame*tr*tr);
		const auto skip = Vec4::sLess(c2, Vec4::sReplicate(1e-18f));

		// First Piola stress and gradient of energy normalized by Young's modulus.
		const auto px = u * (twice_mu*xx + lame*tr) + (v*xy + w*xz) * twice_mu;
		const auto py = v * (twice_mu*yy + lame*tr) + (u*xy + w*yz) * twice_mu;
		const auto pz = w * (twice_mu*zz + lame*tr) + (u*xz + v*yz) * twice_mu;
		auto gradient = [&](int j) {
			const auto *r = e.grad[j];
			return (px*r[0] + py*r[1] + pz*r[2]) * e.volume;
		};
		g[1] = gradient(0);
		g[2] = gradient(1);
		g[3] = gradient(2);
		g[0] = -g[1] - g[2] - g[3];
		Vec4 denom = c2 * alpha;
		for (int j = 0; j < 4; ++j)
			denom += inv_mass[j] * g[j].Dot(g[j]);

		// Mask inactive lanes before division. Only the forward sweep publishes lambda.
		const Vec4 constraint = Vec4::sSelect(c2, zero, skip).Sqrt();
		denom = Vec4::sSelect(denom, one, skip);
		Vec4 scale;
		if constexpr (Forward) {
			scale = -constraint * constraint / denom;
			e.lambda = scale * constraint;
		} else {
			scale = -constraint * (constraint + e.lambda * alpha) / denom;
		}

		// Green strain cannot distinguish reflections. Replace only collapsed
		// lanes with the unilateral signed-volume projection.
		if (collapsed.TestAnyTrue()) {
			if (probe) {
				// Unused lanes duplicate corner zero of the first real cell.
				for (int lane = 0; lane < 4; ++lane)
					if (collapsed[lane] && (lane == 0 || e.id[0][lane] != e.id[0][0]))
						++probe->fem_collapsed;
			}
			FEMVector floor[4];
			floor[1] = bc;
			floor[2] = c.Cross(a);
			floor[3] = a.Cross(b);
			floor[0] = -floor[1] - floor[2] - floor[3];
			Vec4 weight = zero;
			for (int j = 0; j < 4; ++j) {
				weight += inv_mass[j] * floor[j].Dot(floor[j]);
				g[j] = FEMVector::Select(g[j], floor[j], collapsed);
			}
			const auto fixed = Vec4::sLess(weight, Vec4::sReplicate(1e-20f));
			const Vec4 correction = Vec4::sSelect(e.min_six - six, zero, fixed) / Vec4::sSelect(weight, one, fixed);
			scale = Vec4::sSelect(scale, correction, collapsed);
			if constexpr (Forward)
				e.lambda = Vec4::sSelect(e.lambda, zero, collapsed);
		}
		auto scatter = [&](int j) {
			const auto next = p[j] + g[j] * (scale * inv_mass[j]);
			const Mat44 rows = Mat44(next.x, next.y, next.z, inv_mass[j]).Transposed();
			for (int lane = 0; lane < 4; ++lane)
				particles[e.id[j][lane]] = rows.GetColumn4(lane);
		};
		scatter(0);
		scatter(1);
		scatter(2);
		scatter(3);
	}
}

#include "fem_check.inc"

static void SolvePlayerFEM(Motion &m, float dt, SlimeTiming &timing, uint64 start) {
	auto &player = m.mSlimePlayer;
	if (player.young <= 0)
		return;
	const float alpha = 1.0f / (player.young * dt * dt);
	auto &vertices = m.GetVertices();
	for (size_t i = 0; i < vertices.size(); ++i)
		player.particles[i] = Vec4(vertices[i].mPosition, vertices[i].mInvMass);
	auto *probe = SlimeTiming::enabled() ? &m.mSlimeTiming : nullptr;
	if (probe)
		probe->fem_visits += 2ULL * player.fem_cells;
	SweepPlayerFEM<true>(player, alpha, probe);
	if (probe)
		timing.fem_forward += SlimeTiming::now() - start;
	SweepPlayerFEM<false>(player, alpha, probe);
	// The original integrated positions are still available until scatter.
	if (player.verify_fem && player.fem_checks >= 0 && m.mCage.steps % 50 == 0) {
		if ((player.fem_checks == 0 && (!CheckFEMOrder(m) || !CheckFEMGuards())) || !CheckFEMReference(m, alpha))
			player.fem_checks = -1;
		else
			++player.fem_checks;
	}
	for (size_t i = 0; i < vertices.size(); ++i)
		vertices[i].mPosition = Vec3(player.particles[i]);
}
