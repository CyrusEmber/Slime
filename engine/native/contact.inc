// Compiled inside the Jolt namespace in PhysicsSystem.cpp.
class SlimeContactGroup {
	using Context = SoftBodyUpdateContext;
	using Motion = SoftBodyMotionProperties;

	static bool SplitQuery(const Context &c) {
		return c.mMotionProperties->GetVertices().size() > Context::cVertexCollisionBatch;
	}

	static uint QueryBatch(uint jobs) {
		// Give fast workers a second chance to pick up triangle-heavy ranges.
		return jobs > 4 ? Context::cVertexCollisionBatch / 2 : Context::cVertexCollisionBatch;
	}

	static bool Allowed(const Context &a, const Context &b, const PhysicsSystem &world) {
		const Body &x = *a.mBody, &y = *b.mBody;
		return world.GetObjectLayerPairFilter().ShouldCollide(x.GetObjectLayer(), y.GetObjectLayer())
				&& x.GetCollisionGroup().CanCollide(y.GetCollisionGroup());
	}

	static AABox Swept(const Body &body, const Motion &motion, float dt) {
		AABox box = body.GetWorldSpaceBounds();
		float speed = 0;
		for (const auto &v : motion.GetVertices())
			speed = max(speed, v.mVelocity.LengthSq());
		box.ExpandBy(Vec3::sReplicate(sqrt(speed) * dt + motion.GetVertexRadius()));
		return box;
	}

	#include "particle_tet.inc"
	#include "player.inc"
	#include "fem.inc"

	// A sequence of edge/volume projections can introduce a small rigid
	// rotation even though every individual correction is internal. Remove
	// only the translation and rotation added *since* Jolt's prediction.
	// Use previous positions as lever arms: x1 x (x1-x0) = x0 x (x1-x0).
	static void BalanceActuation(Motion &m, float dt) {
		if (m.mCage.edges.empty())
			return;
		Vec3 center = Vec3::sZero();
		float mass = 0;
		for (const auto &v : m.GetVertices()) {
			if (v.mInvMass <= 0)
				return; // Pins can supply external torque.
			center += v.mPreviousPosition / v.mInvMass;
			mass += 1.0f / v.mInvMass;
		}
		center /= mass;
		Vec3 shift = Vec3::sZero(), turn = Vec3::sZero();
		Mat44 inertia = Mat44::sZero();
		for (const auto &v : m.GetVertices()) {
			Vec3 r = v.mPreviousPosition - center;
			Vec3 correction = (v.mPosition - v.mPreviousPosition - dt * v.mVelocity) / v.mInvMass;
			shift += correction;
			turn += r.Cross(correction);
			inertia += (Mat44::sScale(r.LengthSq()) - Mat44::sOuterProduct(r, r)) * (1.0f / v.mInvMass);
		}
		Mat44 inverse;
		if (!inverse.SetInversed3x3(inertia))
			return;
		shift /= mass;
		Vec3 angle = inverse.Multiply3x3(turn);
		for (auto &v : m.GetVertices())
			v.mPosition -= shift + angle.Cross(v.mPreviousPosition - center);
	}

	static void CheckVolume(Motion &m) {
		float current = 0, rest = 0;
		for (const auto &v : m.GetVertices())
			if (!std::isfinite(v.mPosition.LengthSq()) || !std::isfinite(v.mVelocity.LengthSq())) {
				m.mCage.min_volume = -1;
				return;
			}
		for (const auto &cell : m.GetSettings()->mVolumeConstraints) {
			auto point = [&](int i) { return m.GetVertex(cell.mVertex[i]).mPosition; };
			Vec3 o = point(0);
			float six = (point(1) - o).Dot((point(2) - o).Cross(point(3) - o));
			float ratio = six / cell.mSixRestVolume;
			if (!std::isfinite(ratio) || ratio <= 0) {
				m.mCage.min_volume = -1;
				return;
			}
			m.mCage.min_volume = min(m.mCage.min_volume, ratio);
			current += six;
			rest += cell.mSixRestVolume;
		}
		float total = current / rest;
		m.mSlimeMinTotalVolume = std::isfinite(total) ? min(m.mSlimeMinTotalVolume, total) : -1;
	}

public:
	static int QueryJobs(const Context &c, int maximum) {
		if (!SplitQuery(c))
			return 1;
		const uint size = uint(c.mMotionProperties->GetVertices().size());
		const uint batch = QueryBatch(maximum);
		return min(maximum, int((size + batch - 1) / batch));
	}

	// Called before contexts are allocated. Only the prepare job writes
	// the active set. Never activate from inside a broad phase callback.
	static void Wake(BodyIDVector &active, BodyManager &manager, const PhysicsSystem &world, float dt) {
		JPH_IF_ENABLE_ASSERTS(BodyManager::GrantActiveBodiesAccess grant_active(true, false);)
		for (size_t i = 0; i < active.size(); ++i) {
			Body &source = manager.GetBody(active[i]);
			auto *mp = static_cast<Motion *>(source.GetMotionProperties());
			if (!mp->GetSettings()->mSlimeCage)
				continue;
			AABox area = Swept(source, *mp, dt);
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
		// Jolt sorted active bodies by ID. Visit each unordered pair once,
		// keeping only higher indices on the lower endpoint for this tick.
		uint64 start = SlimeTiming::now();
		Array<AABox> bounds;
		Array<uint> cages;
		for (uint i = 0; i < count; ++i) {
			if (!all[i].mMotionProperties->GetSettings()->mSlimeCage)
				continue;
			all[i].mSlimeLeader = int(i);
			auto &m = *all[i].mMotionProperties;
			m.mSlimePartners.clear();
			const AABox box = Swept(*all[i].mBody, m, all[i].mDeltaTime);
			for (size_t n = 0; n < cages.size(); ++n) {
				uint j = cages[n];
				if (!box.Overlaps(bounds[n]) || !Allowed(all[i], all[j], world))
					continue;
				all[j].mMotionProperties->mSlimePartners.push_back(i);
				int old = all[j].mSlimeLeader;
				int leader = all[i].mSlimeLeader;
				if (old != leader)
					for (uint k = 0; k <= i; ++k)
						if (all[k].mSlimeLeader == old)
							all[k].mSlimeLeader = leader;
			}
			cages.push_back(i);
			bounds.push_back(box);
		}
		// Leaders are final only after transitive merges. Small cages stay
		// with the original group owner, including in mixed-size groups.
		for (uint i : cages)
			if (SplitQuery(all[i]))
				++all[all[i].mSlimeLeader].mSlimeQueryMembers;
		if (!cages.empty())
			all[cages.front()].mMotionProperties->mSlimeTiming.pairs = SlimeTiming::now() - start;
	}

	// The collide jobs have finished collecting immutable shape lists. Use
	// Jolt's own per-vertex partition, preserving the full shape traversal
	// and tie order for each particle. No job waits on another queued job.
	static void Dispatch(Context *all, uint count, const PhysicsSystem &world, uint job, uint jobs) {
		for (uint k = 0; k < count; ++k) {
			uint i = (job + k) % count;
			auto &c = all[i];
			if (c.mSlimeLeader < 0)
				continue;
			uint leader = uint(c.mSlimeLeader);
			auto &group = all[leader];
			if (!group.mSlimeQueryMembers) {
				if (i == leader && i % jobs == job)
					Solve(all, count, leader, world, job);
				continue;
			}
			if (!SplitQuery(c))
				continue;
			auto &m = *c.mMotionProperties;
			const uint vertices = uint(m.GetVertices().size());
			const uint batch = QueryBatch(jobs);
			while (c.mNextCollisionVertex.load(memory_order_relaxed) < vertices) {
				uint offset = c.mNextCollisionVertex.fetch_add(batch, memory_order_relaxed);
				if (offset >= vertices)
					break;
				auto &timing = m.mSlimeTiming;
				if (offset == 0) {
					uint64 start = SlimeTiming::now();
					timing.wait = start - timing.stamp;
					timing.stamp = start;
				}
				uint n = min(batch, vertices - offset);
				m.DetermineCollisionPlanes(offset, n);
				// Publish disjoint ranges to the last batch, then completed
				// cages to the one solver. Neither counter is a dispatch claim.
				if (c.mNumCollisionVerticesProcessed.fetch_add(n, memory_order_acq_rel) + n == vertices) {
					uint64 end = SlimeTiming::now();
					timing.query += end - timing.stamp;
					timing.stamp = end;
					if (group.mSlimeQueriesDone.fetch_add(1, memory_order_acq_rel) + 1 == group.mSlimeQueryMembers)
						Solve(all, count, leader, world, job);
					break;
				}
			}
		}
	}

	static void Solve(Context *all, uint count, uint leader, const PhysicsSystem &world, uint job) {
		// A single simulation job owns sensors and all response phases.
		// Duplicate dispatch must never start a second writer.
		if (all[leader].mSlimeClaims.fetch_add(1, memory_order_relaxed) != 0)
			return;
		auto &timing = all[leader].mMotionProperties->mSlimeTiming;
		const bool probing = SlimeTiming::enabled();
		uint64 dispatch = SlimeTiming::now();
		Array<Context *> group;
		uint steps = 1;
		for (uint i = 0; i < count; ++i)
			if (all[i].mSlimeLeader == int(leader)) {
				group.push_back(all + i);
				steps = max(steps, all[i].mMotionProperties->GetNumIterations());
			}
		auto id = [](const Context &c) { return c.mBody->GetID().GetIndexAndSequenceNumber(); };
		for (auto *c : group) {
			auto &m = *c->mMotionProperties;
			uint64 wait = dispatch - m.mSlimeTiming.stamp;
			m.mSlimeTiming.wait = SplitQuery(*c) ? m.mSlimeTiming.wait + wait : wait;
			m.mSlimePlayer.floor_work = 0;
			m.mSlimePlayer.floor_friction = Vec3::sZero();
			m.mSlimePlayer.floor_support = Vec3::sZero();
			m.mSlimePlayer.floor_grip = 0;
			m.mSlimePlayer.floor_usage = 0;
			m.mSlimePlayer.contact_fraction = 0;
			m.mSlimePlayer.strain_rate = 0;
			if (probing) {
				m.mSlimeReactions.clear();
				m.mSlimeReactions.resize(m.mCollidingShapes.size());
				auto &trace = m.mSlimeTrace;
				trace.clear();
				trace.push_back(id(*c));
				trace.push_back(id(all[leader]));
				trace.push_back(job);
				trace.push_back(uint(group.size()));
				trace.push_back(uint(m.mSlimePartners.size()));
				for (uint peer : m.mSlimePartners)
					trace.push_back(id(all[peer]));
			}
			c->mSubStepDeltaTime = c->mDeltaTime / float(steps);
			uint64 start = SlimeTiming::now();
			if (!SplitQuery(*c))
				m.DetermineCollisionPlanes(0, uint(m.GetVertices().size()));
			for (auto &sensor : m.mCollidingSensors)
				m.DetermineSensorCollisions(sensor);
			m.mSlimeTiming.query += SlimeTiming::now() - start;
		}
		Array<Contact> contacts;
		ContactCells contact_cells;
		uint order = 0;
		for (uint step = 0; step < steps; ++step) {
			contacts.clear();
			uint64 start = SlimeTiming::now();
			for (auto *c : group) {
				auto &m = *c->mMotionProperties;
				c->mNextIteration.store(step + 1, memory_order_relaxed);
				uint64 iteration_start = probing ? SlimeTiming::now() : 0;
				m.StartNextIteration(*c);
				uint64 solve_start = probing ? SlimeTiming::now() : 0;
				if (!m.mSlimePlayer.batches.empty()) {
					SolvePlayerFEM(m, c->mSubStepDeltaTime, timing, solve_start);
				} else {
					for (uint g = 0; g < m.GetSettings()->mUpdateGroups.size(); ++g)
						m.ProcessGroup(*c, g);
				}
				uint64 drive_start = probing ? SlimeTiming::now() : 0;
				if (!m.mSlimePlayer.targets.empty() && !m.mSlimePlayer.free_body)
					DrivePlayer(m, *c, steps);
				else
					BalanceActuation(m, c->mSubStepDeltaTime);
				if (probing) {
					uint64 drive_end = SlimeTiming::now();
					timing.iteration += solve_start - iteration_start;
					(m.mSlimePlayer.batches.empty() ? timing.process_group : timing.fem) += drive_start - solve_start;
					(m.mSlimePlayer.targets.empty() ? timing.balance : timing.drive) += drive_end - drive_start;
					m.mSlimeTrace.push_back(step);
					m.mSlimeTrace.push_back(++order);
				}
			}
			uint64 projected = SlimeTiming::now();
			timing.internal += projected - start;
			uint begin = ++order;
			for (auto *c : group)
				for (uint peer : c->mMotionProperties->mSlimePartners) {
					Project(*c, all[peer], contacts, contact_cells);
					Project(all[peer], *c, contacts, contact_cells);
				}
			uint end = ++order;
			uint64 response = SlimeTiming::now();
			timing.contact += response - projected;
			for (auto *c : group) {
				auto &m = *c->mMotionProperties;
				m.ApplyCollisionConstraintsAndUpdateVelocities(*c);
				if (probing) {
					m.mSlimeTrace.push_back(begin);
					m.mSlimeTrace.push_back(end);
					m.mSlimeTrace.push_back(++order);
				}
				++m.mCage.steps;
			}
			// Jolt reconstructs velocities from positions. Friction applied
			// earlier would be lost. No lambdas survive a substep boundary.
			uint64 friction = SlimeTiming::now();
			timing.response += friction - response;
			for (const auto &contact : contacts)
				contact.ApplyFriction();
			timing.contact += SlimeTiming::now() - friction;
			++order;
			for (auto *c : group) {
				CheckVolume(*c->mMotionProperties);
				if (probing)
					c->mMotionProperties->mSlimeTrace.push_back(order);
			}
		}
		// Jolt 5.5 compares max_v_sq directly to a speed in m/s.
		// Convert units only for the opt-in cage's sleep test.
		PhysicsSettings cage_settings = world.GetPhysicsSettings();
		cage_settings.mPointVelocitySleepThreshold = Square(cage_settings.mPointVelocitySleepThreshold);
		for (auto *c : group) {
			auto &m = *c->mMotionProperties;
			bool floor = false, roof = false;
			float lower = -FLT_MAX, upper = FLT_MAX;
			for (auto &vertex : m.GetVertices()) {
				if (vertex.mHasContact) {
					float y = vertex.mCollisionPlane.GetNormal().GetY();
					floor |= y > 0.7f;
					roof |= y < -0.7f;
				}
				// Retain the hard stop even on a tick with zero impulse. Only
				// parallel, fixed planes bound the vertical actuator this way.
				int shape = vertex.mCollidingShapeIndex;
				if (shape < 0 || m.mCollidingShapes[shape].mMotionType != EMotionType::Static)
					continue;
				const Plane &plane = vertex.mCollisionPlane;
				float y = plane.GetNormal().GetY();
				if (abs(y) < 0.999f)
					continue;
				float stop = vertex.mPosition.GetY() - (plane.SignedDistance(vertex.mPosition) - m.GetVertexRadius()) / y;
				if (y > 0)
					lower = max(lower, stop);
				else
					upper = min(upper, stop);
			}
			m.mCage.confined = floor && roof;
			if ((m.mCage.confined || m.mSlimeClearance < FLT_MAX) && lower > -FLT_MAX && upper < FLT_MAX && lower < upper)
				m.mSlimeClearance = upper - lower;
			else
				m.mSlimeClearance = FLT_MAX;
			m.mSlimeSupported = floor;
			m.UpdateSoftBodyState(*c, cage_settings);
			// Native soft-body sleep checks only inspect the per-body flag.
			// Respect the world's switch, including conservation fixtures.
			if (!world.GetPhysicsSettings().mAllowSleeping)
				c->mCanSleep = ECanSleep::CannotSleep;
			c->mState.store(Context::EState::Done, memory_order_release);
		}
		uint64 done = SlimeTiming::now();
		for (auto *c : group)
			c->mMotionProperties->mSlimeTiming.stamp = done;
	}

	// Jolt finalizes only after every simulation job has returned.
	static void Finish(Context &c, BodyInterface &bodies) {
		if (c.mSlimeLeader < 0)
			return;
		auto &m = *c.mMotionProperties;
		m.mSlimePartners.clear();
		if (!SlimeTiming::enabled())
			return;
		uint64 start = SlimeTiming::now();
		m.mSlimeTiming.wait += start - m.mSlimeTiming.stamp;
		m.mSlimeTiming.stamp = start;
		m.mSlimeTrace.push_back(c.mSlimeClaims.load(memory_order_relaxed));
		for (size_t i = 0; i < m.mSlimeReactions.size(); ++i) {
			auto &r = m.mSlimeReactions[i];
			if (!r.hits)
				continue;
			r.target = m.mCollidingShapes[i].mBodyID;
			bodies.GetLinearAndAngularVelocity(r.target, r.linear, r.angular);
			r.expected_spin = bodies.GetInverseInertia(r.target).Multiply3x3(r.moment);
		}
	}

	// Finalization is serial. Bracket just this cage's native writeback,
	// before the next cage can contribute to the same rigid body.
	static void AfterWrite(Context &c, BodyInterface &bodies) {
		if (c.mSlimeLeader < 0 || !SlimeTiming::enabled())
			return;
		for (auto &r : c.mMotionProperties->mSlimeReactions) {
			if (!r.hits)
				continue;
			Vec3 linear, angular;
			bodies.GetLinearAndAngularVelocity(r.target, linear, angular);
			r.linear = linear - r.linear;
			r.angular = angular - r.angular;
		}
		auto &timing = c.mMotionProperties->mSlimeTiming;
		timing.writeback = SlimeTiming::now() - timing.stamp;
	}
};
