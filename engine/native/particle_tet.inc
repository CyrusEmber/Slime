// Adapted from PositionBasedDynamics 10a70bc, see ../PBD-LICENSE.txt.
// All contact geometry and impulses use the receiving cage's local frame.
struct Contact {
	SoftBodyVertex *sample;
	Motion *owner;
	SoftBodyVertex *support[4];
	float weight[4];
	Mat44 to_receiver;
	Vec3 normal;
	float effective_mass;
	float friction_limit;

	void ApplyFriction() const {
		Vec3 relative = to_receiver.Multiply3x3(sample->mVelocity);
		for (int i = 0; i < 4; ++i)
			relative -= support[i]->mVelocity * weight[i];
		Vec3 tangent = relative - normal * relative.Dot(normal);
		float speed = tangent.Length();
		if (speed < 1e-7f)
			return;
		// Clamp by both Coulomb friction and the impulse needed to stop slip.
		Vec3 impulse = -tangent * min(effective_mass, friction_limit / speed);
		sample->mVelocity += to_receiver.Multiply3x3Transposed(impulse) * sample->mInvMass;
		for (int i = 0; i < 4; ++i)
			support[i]->mVelocity -= impulse * (weight[i] * support[i]->mInvMass);
		// Measure actual slip after both sides receive the impulse. A
		// negative sentinel makes energy injection fail the regression.
		Vec3 after = to_receiver.Multiply3x3(sample->mVelocity);
		for (int i = 0; i < 4; ++i)
			after -= support[i]->mVelocity * weight[i];
		after -= normal * after.Dot(normal);
		float loss = speed * speed - after.LengthSq();
		float &metric = owner->mCage.slip_loss;
		if (!(loss >= -1e-6f) || impulse.Length() > friction_limit + 1e-6f)
			metric = -1;
		else if (metric >= 0)
			metric += 0.5f * effective_mass * max(0.0f, loss);
	}
};

// One scratch buffer per solver group. Rebuild for every directed pair and
// substep. Each bit records a separating plane of the source surface bounds.
struct ContactCells {
	AABox source;
	Array<uint8> outside;
	Array<uint> candidates;

	uint8 Mask(Vec3Arg position) const {
		return uint8((Vec3::sLess(position, source.mMin).GetTrues() & 7) |
				((Vec3::sGreater(position, source.mMax).GetTrues() & 7) << 3));
	}

	void Collect(const Motion &body) {
		const auto &vertices = body.GetVertices();
		outside.resize(vertices.size());
		for (uint i = 0; i < vertices.size(); ++i)
			outside[i] = Mask(vertices[i].mPosition);
		const auto &cells = body.GetSettings()->mVolumeConstraints;
		candidates.clear();
		for (uint i = 0; i < cells.size(); ++i) {
			const auto *v = cells[i].mVertex;
			if (!(outside[v[0]] & outside[v[1]] & outside[v[2]] & outside[v[3]]))
				candidates.push_back(i);
		}
	}
};

// Map the material point back through the first containing cell in solver order.
static bool ReferencePoint(const Motion &body, Vec3Arg point, Vec3 &out, const ContactCells *filter) {
	const auto &settings = *body.GetSettings();
	const uint count = uint(filter ? filter->candidates.size() : settings.mVolumeConstraints.size());
	for (uint i = 0; i < count; ++i) {
		const auto &cell = settings.mVolumeConstraints[filter ? filter->candidates[i] : i];
		const auto *id = cell.mVertex;
		Vec3 origin = body.GetVertex(id[0]).mPosition;
		Vec3 x = body.GetVertex(id[1]).mPosition - origin;
		Vec3 y = body.GetVertex(id[2]).mPosition - origin;
		Vec3 z = body.GetVertex(id[3]).mPosition - origin;
		float det = x.Dot(y.Cross(z));
		if (det <= 1e-6f * cell.mSixRestVolume)
			continue;
		Vec3 d = point - origin;
		float u = d.Dot(y.Cross(z)) / det;
		float v = d.Dot(z.Cross(x)) / det;
		float w = d.Dot(x.Cross(y)) / det;
		float t = 1 - u - v - w;
		if (min(min(u,v), min(w,t)) < -1e-5f)
			continue;
		auto rest = [&](int i) { return Vec3(settings.mVertices[id[i]].mPosition); };
		out = rest(0)*t + rest(1)*u + rest(2)*v + rest(3)*w;
		return true;
	}
	return false;
}

// Explicit meshes may be concave. ReferencePoint already classified this
// sample as inside. Minimize Euclidean distance over exterior triangles only.
static bool BoundarySurface(Motion &body, Vec3Arg ref, Contact &hit) {
	const auto &settings = *body.GetSettings();
	float best = FLT_MAX;
	for (const auto &face : settings.mSlimeBoundary) {
		const auto *id = face.mVertex;
		auto offset = [&](int i) { return Vec3(settings.mVertices[id[i]].mPosition) - ref; };
		Vec3 x = offset(1), y = offset(2), z = offset(3);
		// The nearest point of the triangle's enclosing box is a lower
		// bound. Keep ties and near-ties on the original triangle path.
		const Vec3 lo = Vec3::sMin(x, Vec3::sMin(y, z));
		const Vec3 hi = Vec3::sMax(x, Vec3::sMax(y, z));
		const Vec3 gap = Vec3::sMax(Vec3::sZero(), Vec3::sMax(lo, -hi));
		if (gap.LengthSq() * 0.999f > best)
			continue;
		uint32 set;
		Vec3 q = ClosestPoint::GetClosestPointOnTriangle<false>(x, y, z, set);
		float dist = q.LengthSq();
		if (dist >= best)
			continue;
		float u, v, w;
		if (!ClosestPoint::GetBaryCentricCoordinates(x-q, y-q, z-q, u, v, w))
			continue;
		auto point = [&](int i) { return body.GetVertex(id[i]).mPosition; };
		Vec3 n = (point(2)-point(1)).Cross(point(3)-point(1));
		if (n.Dot(point(1)-point(0)) <= 1e-6f * face.mSixRestVolume)
			continue;
		hit.normal = n.Normalized();
		for (int i = 0; i < 4; ++i)
			hit.support[i] = &body.GetVertex(id[i]);
		hit.weight[0] = 0;
		hit.weight[1] = u;
		hit.weight[2] = v;
		hit.weight[3] = w;
		best = dist;
	}
	return best < FLT_MAX;
}

// For a point inside a convex polyhedron the largest signed supporting
// plane distance is its exact signed distance. Test every exterior face,
// since the closest surface can be in a different tet from the sample.
static bool Surface(Motion &body, Vec3Arg ref, Contact &hit) {
	const auto &settings = *body.GetSettings();
	if (!settings.mSlimeBoundary.empty())
		return BoundarySurface(body, ref, hit);
	float best = -FLT_MAX;
	for (uint f = 0; f < settings.mVolumeConstraints.size(); ++f) {
		const auto &cell = settings.mVolumeConstraints[f];
		const auto *id = cell.mVertex;
		auto rest = [&](int i) { return Vec3(settings.mVertices[id[i]].mPosition); };
		Vec3 x = rest(1);
		Vec3 n = settings.mSlimeNormals[f];
		float distance = (ref-x).Dot(n);
		if (distance >= 0)
			return false;
		if (distance <= best)
			continue;
		Vec3 y = rest(2), z = rest(3);
		Vec3 q = ref - n * distance;
		float u, v, w;
		if (!ClosestPoint::GetBaryCentricCoordinates(x-q, y-q, z-q, u, v, w)
				|| min(u, min(v,w)) < -1e-5f)
			continue;
		Vec3 a = body.GetVertex(id[1]).mPosition;
		Vec3 b = body.GetVertex(id[2]).mPosition;
		Vec3 c = body.GetVertex(id[3]).mPosition;
		// The cross of mapped tangents implements the inverse transpose
		// for a positive determinant. Reject inverted or collapsed cells.
		Vec3 mapped = (b-a).Cross(c-a);
		if (mapped.Dot(a-body.GetVertex(id[0]).mPosition) <= 1e-6f * cell.mSixRestVolume)
			continue;
		hit.normal = mapped.Normalized();
		if (settings.mSlimeRadius > 0) {
			// The reference sphere gives a continuous gradient at shared
			// corners. Keep the support on the physical cage. Transform
			// the gradient by Ds^-T Dm^T, cancelling scale on normalization.
			Vec3 gradient = ref - rest(0);
			Vec3 o = body.GetVertex(id[0]).mPosition;
			Vec3 normal = (b-o).Cross(c-o) * (x-rest(0)).Dot(gradient)
					+ (c-o).Cross(a-o) * (y-rest(0)).Dot(gradient)
					+ (a-o).Cross(b-o) * (z-rest(0)).Dot(gradient);
			if (normal.Dot(mapped) > 0)
				hit.normal = normal.Normalized();
		}
		for (int i = 0; i < 4; ++i)
			hit.support[i] = &body.GetVertex(id[i]);
		hit.weight[0] = 0; // The center lies off the exterior face.
		hit.weight[1] = u;
		hit.weight[2] = v;
		hit.weight[3] = w;
		best = distance;
	}
	return best > -FLT_MAX;
}

static void Project(Context &a, Context &b, Array<Contact> &contacts, ContactCells &scratch) {
	auto &va = a.mMotionProperties->GetVertices();
	auto &receiver = *b.mMotionProperties;
	const Mat44 rotation = b.mCenterOfMassTransform.GetRotation().Transposed3x3() *
			a.mCenterOfMassTransform.GetRotation();
	const Vec3 origin = b.mCenterOfMassTransform.Multiply3x3Transposed(
			Vec3(a.mCenterOfMassTransform.GetTranslation() - b.mCenterOfMassTransform.GetTranslation()));
	AABox bounds;
	for (const auto &vertex : receiver.GetVertices())
		bounds.Encapsulate(vertex.mPosition);
	const uint samples = a.mMotionProperties->GetSettings()->mSlimeSurfaceCount;
	ContactCells *filter = nullptr;
	bool dirty = false;
	if (!receiver.mSlimePlayer.batches.empty() && samples >= Context::cVertexCollisionBatch) {
		scratch.source = AABox();
		for (uint i = 0; i < samples; ++i)
			scratch.source.Encapsulate(origin + rotation.Multiply3x3(va[i].mPosition));
		// Up to three negative barycentric weights of 1e-5 can put a
		// supported point just outside the cell. Leave extra rounding room.
		scratch.source.ExpandBy(bounds.GetSize() * 1e-4f);
		if (!bounds.Overlaps(scratch.source))
			return;
		filter = &scratch;
		dirty = true;
	}
	const float mu = sqrt(a.mBody->GetFriction() * b.mBody->GetFriction());
	for (uint i = 0; i < samples; ++i) {
		auto &sample = va[i];
		Vec3 local = origin + rotation.Multiply3x3(sample.mPosition);
		if (!bounds.Contains(local))
			continue;
		if (dirty) {
			filter->Collect(receiver);
			dirty = false;
		}
		Vec3 ref;
		Contact hit;
		if (!ReferencePoint(receiver, local, ref, filter) || !Surface(receiver, ref, hit))
			continue;
		hit.sample = &sample;
		hit.owner = a.mMotionProperties;
		hit.to_receiver = rotation;
		Vec3 boundary = Vec3::sZero();
		float inv = sample.mInvMass;
		for (int j = 0; j < 4; ++j) {
			boundary += hit.support[j]->mPosition * hit.weight[j];
			inv += Square(hit.weight[j]) * hit.support[j]->mInvMass;
		}
		float penetration = hit.normal.Dot(boundary-local);
		if (penetration <= 0 || inv <= 0)
			continue;
		hit.effective_mass = 1 / inv;
		float lambda = penetration * hit.effective_mass;
		Vec3 correction = hit.normal * lambda;
		sample.mPosition += rotation.Multiply3x3Transposed(correction) * sample.mInvMass;
		for (int j = 0; j < 4; ++j) {
			auto &v = *hit.support[j];
			v.mPosition -= correction * (hit.weight[j] * v.mInvMass);
			bounds.Encapsulate(v.mPosition);
			// A corrected receiver vertex can bring previously omitted
			// cells back into reach. Recheck before the next sample.
			if (filter && (filter->outside[&v - receiver.GetVertices().data()] & ~filter->Mask(v.mPosition)))
				dirty = true;
		}
		// Convert the position multiplier into impulse units for Jolt.
		hit.friction_limit = mu * lambda / a.mSubStepDeltaTime;
		contacts.push_back(hit);
		++a.mMotionProperties->mCage.contacts;
		++receiver.mCage.contacts;
	}
}
