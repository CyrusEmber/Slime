// Compiled inside the Jolt namespace in PhysicsSystem.cpp.
class SlimeContactGroup {
	using Context = SoftBodyUpdateContext;
	using Motion = SoftBodyMotionProperties;

	static bool Allowed(const Context &a, const Context &b, const PhysicsSystem &world) {
		const Body &x = *a.mBody, &y = *b.mBody;
		return world.GetObjectLayerPairFilter().ShouldCollide(x.GetObjectLayer(), y.GetObjectLayer())
				&& x.GetCollisionGroup().CanCollide(y.GetCollisionGroup());
	}

	static AABox Swept(const Context &c) {
		AABox box = c.mBody->GetWorldSpaceBounds();
		float speed = 0;
		for (const auto &v : c.mMotionProperties->GetVertices())
			speed = max(speed, v.mVelocity.LengthSq());
		box.ExpandBy(Vec3::sReplicate(sqrt(speed) * c.mDeltaTime + c.mMotionProperties->GetVertexRadius()));
		return box;
	}

	#include "particle_tet.inc"

public:
	// Called before contexts are allocated. Only the prepare job writes
	// the active set. Never activate from inside a broad phase callback.
	static void Wake(BodyIDVector &active, BodyManager &manager, const PhysicsSystem &world, float dt) {
		JPH_IF_ENABLE_ASSERTS(BodyManager::GrantActiveBodiesAccess grant_active(true, false);)
		for (size_t i = 0; i < active.size(); ++i) {
			Body &source = manager.GetBody(active[i]);
			auto *mp = static_cast<Motion *>(source.GetMotionProperties());
			if (!mp->GetSettings()->mSlimeCage)
				continue;
			AABox area = source.GetWorldSpaceBounds();
			float speed = 0;
			for (const auto &v : mp->GetVertices())
				speed = max(speed, v.mVelocity.LengthSq());
			area.ExpandBy(Vec3::sReplicate(sqrt(speed) * dt));
			AllHitCollisionCollector<CollideShapeBodyCollector> hits;
			world.GetBroadPhaseQuery().CollideAABox(area, hits);
			for (const auto &id : hits.mHits) {
				Body &candidate = manager.GetBody(id);
				if (!candidate.IsSoftBody() || candidate.IsActive() ||
						!world.GetObjectLayerPairFilter().ShouldCollide(source.GetObjectLayer(), candidate.GetObjectLayer()) ||
						!source.GetCollisionGroup().CanCollide(candidate.GetCollisionGroup()))
					continue;
				if (static_cast<Motion *>(candidate.GetMotionProperties())->GetSettings()->mSlimeCage) {
					manager.ActivateBodies(&id, 1);
					active.push_back(id);
				}
			}
		}
	}

	static void Prepare(Context *all, uint count, const PhysicsSystem &world) {
		// Contexts are job-local to this world step. Freeze ownership before
		// collision jobs launch. No shared writes during the simulation pass.
		for (uint i = 0; i < count; ++i) {
			if (!all[i].mMotionProperties->GetSettings()->mSlimeCage)
				continue;
			all[i].mSlimeLeader = int(i);
			const AABox bounds = Swept(all[i]);
			for (uint j = 0; j < i; ++j) {
				if (all[j].mSlimeLeader < 0 || !Allowed(all[i], all[j], world) || !bounds.Overlaps(Swept(all[j])))
					continue;
				int old = all[j].mSlimeLeader;
				int leader = all[i].mSlimeLeader;
				if (old != leader)
					for (uint k = 0; k <= i; ++k)
						if (all[k].mSlimeLeader == old)
							all[k].mSlimeLeader = leader;
			}
		}
	}

	static void Solve(Context *all, uint count, uint leader, const PhysicsSystem &world) {
		Array<Context *> group;
		uint steps = 1;
		for (uint i = 0; i < count; ++i)
			if (all[i].mSlimeLeader == int(leader)) {
				group.push_back(all + i);
				steps = max(steps, all[i].mMotionProperties->GetNumIterations());
			}
		std::sort(group.begin(), group.end(), [](Context *a, Context *b) {
			return a->mBody->GetID() < b->mBody->GetID();
		});
		for (auto *c : group) {
			auto &m = *c->mMotionProperties;
			c->mSubStepDeltaTime = c->mDeltaTime / float(steps);
			m.DetermineCollisionPlanes(0, uint(m.GetVertices().size()));
			for (auto &sensor : m.mCollidingSensors)
				m.DetermineSensorCollisions(sensor);
		}
		Array<Contact> contacts;
		for (uint step = 0; step < steps; ++step) {
			contacts.clear();
			for (auto *c : group) {
				auto &m = *c->mMotionProperties;
				c->mNextIteration.store(step + 1, memory_order_relaxed);
				m.StartNextIteration(*c);
				for (uint g = 0; g < m.GetSettings()->mUpdateGroups.size(); ++g)
					m.ProcessGroup(*c, g);
			}
			for (uint i = 0; i < group.size(); ++i)
				for (uint j = i + 1; j < group.size(); ++j)
					if (Allowed(*group[i], *group[j], world)) {
						Project(*group[i], *group[j], contacts);
						Project(*group[j], *group[i], contacts);
					}
			for (auto *c : group) {
				auto &m = *c->mMotionProperties;
				m.ApplyCollisionConstraintsAndUpdateVelocities(*c);
				++m.mCage.steps;
				for (const auto &cell : m.GetSettings()->mVolumeConstraints) {
					auto point = [&](int i) { return m.GetVertex(cell.mVertex[i]).mPosition; };
					Vec3 o = point(0);
					float ratio = (point(1)-o).Dot((point(2)-o).Cross(point(3)-o)) / cell.mSixRestVolume;
					m.mCage.min_volume = ratio > 0 ? min(m.mCage.min_volume, ratio) : -1;
				}
			}
			// Jolt reconstructs velocities from positions. Friction applied
			// earlier would be lost. No lambdas survive a substep boundary.
			for (const auto &contact : contacts)
				contact.ApplyFriction();
		}
		// Jolt 5.5 compares max_v_sq directly to a speed in m/s.
		// Convert units only for the opt-in cage's sleep test.
		PhysicsSettings cage_settings = world.GetPhysicsSettings();
		cage_settings.mPointVelocitySleepThreshold = Square(cage_settings.mPointVelocitySleepThreshold);
		for (auto *c : group) {
			auto &m = *c->mMotionProperties;
			bool floor = false, roof = false;
			for (auto &vertex : m.GetVertices()) {
				if (vertex.mHasContact) {
					float y = vertex.mCollisionPlane.GetNormal().GetY();
					floor |= y > 0.7f;
					roof |= y < -0.7f;
				}
			}
			m.mCage.confined = floor && roof;
			m.UpdateSoftBodyState(*c, cage_settings);
			// Native soft-body sleep checks only inspect the per-body flag.
			// Respect the world's switch, including conservation fixtures.
			if (!world.GetPhysicsSettings().mAllowSleeping)
				c->mCanSleep = ECanSleep::CannotSleep;
			c->mState.store(Context::EState::Done, memory_order_release);
		}
	}
};
