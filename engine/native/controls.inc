auto &motion = static_cast<JPH::SoftBodyMotionProperties &>(*jolt_body->GetMotionPropertiesUnchecked());
const auto *rest = motion.GetSettings();
if (rest->mSlimeCage) {
	auto &state = motion.mCage;
	float height = state.height, softness = state.softness;
	SlimeSnapshot sample;
	sample.jolt_version = (JPH_VERSION_MAJOR << 16) | (JPH_VERSION_MINOR << 8) | JPH_VERSION_PATCH;
	sample.timing = motion.mSlimeTiming;
	sample.timing.update = space->get_slime_update_ns();
	motion.mSlimeTiming = {};
	sample.steps = state.steps;
	sample.min_volume = state.min_volume;
	sample.min_total_volume = motion.mSlimeMinTotalVolume;
	sample.supported = motion.mSlimeSupported;
	sample.confined = state.confined;
	sample.contacts = state.contacts;
	sample.slip_loss = state.slip_loss;
	sample.particles = int(motion.GetVertices().size());
	sample.cells = int(rest->mVolumeConstraints.size());
	sample.fem_cells = int(motion.mSlimePlayer.fem_cells);
	sample.fem_batches = int(motion.mSlimePlayer.batches.size());
	sample.fem_checks = motion.mSlimePlayer.fem_checks;
	sample.edges = int(rest->mEdgeConstraints.size());
	sample.target_height = state.height;
	JPH::Vec3 momentum = JPH::Vec3::sZero();
	JPH::Vec3 center = JPH::Vec3::sZero(), angular = JPH::Vec3::sZero();
	for (const auto &v : motion.GetVertices()) {
		if (v.mInvMass > 0) {
			sample.mass += 1.0f / v.mInvMass;
			momentum += v.mVelocity / v.mInvMass;
			center += v.mPosition / v.mInvMass;
			angular += v.mPosition.Cross(v.mVelocity) / v.mInvMass;
		}
	}
	if (sample.mass > 0) {
		const auto &transform = jolt_body->GetCenterOfMassTransform();
		sample.com_velocity = to_godot(transform.Multiply3x3(momentum / sample.mass));
		sample.angular_momentum = to_godot(transform.Multiply3x3(angular - (center / sample.mass).Cross(momentum)));
	}
	const auto &edges = state.edges.empty() ? rest->mEdgeConstraints : state.edges;
	for (size_t i = 0; i < edges.size(); ++i) {
		const auto &original = rest->mEdgeConstraints[i];
		sample.length_delta = MAX(sample.length_delta, Math::abs(edges[i].mRestLength - original.mRestLength));
		sample.compliance_delta = MAX(sample.compliance_delta, Math::abs(edges[i].mCompliance - original.mCompliance));
		sample.compliance = MAX(sample.compliance, edges[i].mCompliance);
	}
	if (!motion.mSlimeTrace.empty()) {
		sample.schedule.resize(int(motion.mSlimeTrace.size()));
		int64_t *out = sample.schedule.ptrw();
		for (size_t i = 0; i < motion.mSlimeTrace.size(); ++i)
			out[i] = motion.mSlimeTrace[i];
	}
	for (const auto &r : motion.mSlimeReactions) {
		if (!r.hits)
			continue;
		Dictionary reaction;
		reaction["target"] = r.target.GetIndexAndSequenceNumber();
		reaction["hits"] = r.hits;
		reaction["impulse"] = to_godot(r.impulse);
		reaction["moment"] = to_godot(r.moment);
		reaction["expected_spin"] = to_godot(r.expected_spin);
		reaction["linear"] = to_godot(r.linear);
		reaction["angular"] = to_godot(r.angular);
		sample.reactions.push_back(reaction);
	}
	auto &player = motion.mSlimePlayer;
	sample.floor_work = player.floor_work;
	sample.gravity_force = to_godot(player.gravity_force);
	sample.floor_friction = to_godot(player.floor_friction);
	sample.floor_support = to_godot(player.floor_support);
	sample.floor_grip = player.floor_grip;
	sample.floor_usage = player.floor_usage;
	sample.contact_fraction = player.contact_fraction;
	sample.strain_rate = player.strain_rate;
	SlimeDrive drive;
	slime_exchange(get_instance_id(), height, softness, drive, sample);
	if (!drive.side.is_zero_approx()) {
		// Keep the existing normalized stiffness control. The default 0.5 maps to 1200 Pa.
		player.young = 2400.0f * stiffness_coefficient;
		const JPH::Vec3 side = to_jolt(drive.side);
		const JPH::Vec3 shear_direction = to_jolt(drive.shear_direction);
		const JPH::Vec3 belly_up = to_jolt(drive.belly_up);
		// The belly target moves opposite to shear. Increasing shear pushes
		// backwards against the floor, decreasing shear recovers forwards.
		player.uphill_grip = drive.shear > player.shear ? 1.50f : (drive.shear < player.shear ? 1.00f : 1.25f);
		bool muscle_changed = false;
		if (drive.chamber) {
			player.free_body = drive.free_body;
			player.paddles = !drive.paddle_axis[0].is_zero_approx();
			for (int k = 0; k < 2; ++k) {
				auto signal = to_jolt(drive.contraction[k]);
				auto axis = to_jolt(drive.paddle_axis[k]);
				muscle_changed |= player.contraction[k] != signal || player.paddle_axis[k] != axis;
				player.contraction[k] = signal;
				player.paddle_axis[k] = axis;
			}
			player.chamber = true;
			player.patch = to_jolt(drive.patch);
			player.load = to_jolt(drive.load);
		}
		if (muscle_changed || (drive.chamber && player.shortening != drive.shortening) || player.side != side || player.shear_direction != shear_direction || player.belly_up != belly_up ||
				player.width != drive.width || player.height != drive.height || player.rest_height != drive.rest_height ||
				player.shear != drive.shear || player.belly != drive.belly || player.rear != drive.rear ||
				player.belly_start != drive.belly_start) {
			auto &timing = motion.mSlimeTiming;
			const uint64_t start = SlimeTiming::now();
			player.shortening = drive.shortening;
			player.side = side;
			player.shear_direction = shear_direction;
			player.belly_up = belly_up;
			player.rest_height = drive.rest_height;
			player.width = drive.width;
			player.shear = drive.shear;
			player.belly = drive.belly;
			player.rear = drive.rear;
			player.belly_start = drive.belly_start;
			state.height = player.height = drive.height;
			const JPH::Vec3 up = JPH::Vec3::sAxisY();
			const JPH::Vec3 forward = side.Cross(up);
			// The smoothed frame controls only the lower muscle. Grip still
			// uses the unsmoothed direction and whole-body strain stays upright.
			const JPH::Vec3 belly_forward = belly_up == up ? shear_direction :
					(forward - belly_up * forward.Dot(belly_up)).NormalizedOr(forward);
			const float length = 1.0f / (drive.height * drive.width);
			const float rest_spread = 1.0f / Math::sqrt(drive.rest_height);
			auto &targets = player.targets;
			targets.resize(rest->mVertices.size());
			JPH::Vec3 origin = JPH::Vec3::sZero();
			float bottom = FLT_MAX;
			for (const auto &vertex : rest->mVertices) {
				origin += JPH::Vec3(vertex.mPosition);
				bottom = MIN(bottom, vertex.mPosition.y);
			}
			origin /= float(targets.size());
			const float radius = MAX(1e-6f, origin.GetY() - bottom);
			const float belly_top = -radius * drive.belly_start;
			const float belly_height = radius + belly_top;
			JPH::Vec3 shift = JPH::Vec3::sZero();
			for (unsigned i = 0; i < targets.size(); ++i) {
				JPH::Vec3 p = JPH::Vec3(rest->mVertices[i].mPosition) - origin;
				if (drive.rear != 0) {
					// Ramp axial strain across the middle fifth. Its integral gives
					// travel, and the reciprocal cross-section preserves volume.
					const float aft = -p.Dot(forward) / radius;
					const float t = CLAMP((aft + 0.2f) / 0.4f, 0.0f, 1.0f);
					const float strain = drive.rear * t * t * (3 - 2 * t);
					const float travel = MAX(0.0f, aft - 0.2f) + 0.4f * t * t * t * (1 - 0.5f * t);
					const float lateral = 1 / (1 + 0.7f * strain);
					const float vertical = 1 / ((1 + strain) * lateral);
					p += side * (p.Dot(side) * (lateral - 1)) + up * (p.GetY() * (vertical - 1))
							- forward * (radius * drive.rear * travel);
				}
				// Slide and shorten the lower slices only. Quadratic travel fades
				// to zero with zero slope at the muscle boundary. Each slice expands in
				// area by the inverse vertical derivative to preserve volume.
				const float elevation = p.Dot(belly_up);
				if (elevation < belly_top && belly_height > 0 && (drive.shear != 0 || drive.belly != 0)) {
					const float depth = (belly_top - elevation) / belly_height;
					const float spread = 1.0f / Math::sqrt(1.0f - 2.0f * drive.belly * depth);
					const float travel = belly_height * depth * depth;
					// In a submerged stroke the middle of the wet band braces
					// against the tip. Both ends of the correction have zero slope.
					const float rim = 1.0f - depth;
					const float shear = drive.belly_start > 0 ? drive.shear * (1.0f - 7.0f * rim * rim) : drive.shear;
					const JPH::Vec3 offset = (p - belly_up * elevation) * (spread - 1.0f) +
							(belly_up * drive.belly - belly_forward * shear) * travel;
					p += offset;
				}
				targets[i] = length * p + side * (p.Dot(side) * (drive.width - length)) +
						up * (p.GetY() * (drive.height - length));
				// Scale the compliant target along the support normal. Both
				// tangents expand equally, keeping the determinant at one.
				if (drive.rest_height != 1.0f) {
					const JPH::Vec3 axial = belly_up * targets[i].Dot(belly_up);
					targets[i] = axial * drive.rest_height + (targets[i] - axial) * rest_spread;
				}
				shift += targets[i];
			}
			// The recovery constraint works in the center frame. Remove the
			// common translation so only contact can propel the body.
			if (drive.shear != 0 || drive.belly != 0 || drive.rear != 0) {
				shift /= float(targets.size());
				for (auto &target : targets)
					target -= shift;
			}
			uint64_t mark = SlimeTiming::now();
			timing.shape = mark - start;
			// Rebuild the inverse rest matrices only when the active shape changes.
			// Optimize has already placed the cells in their final solver order.
			if (!rest->mSlimeBoundary.empty()) {
				if (player.batches.empty()) {
					player.verify_fem = drive.verify_fem && !drive.chamber;
					// Prioritize long dependency chains so the last few packets
					// don't end up serving only one lane. Every shared particle
					// gives a strict depth difference in original Jolt order.
					const auto &cells = rest->mVolumeConstraints;
					const unsigned count = unsigned(cells.size());
					JPH::Array<unsigned> depth(targets.size(), 0);
					JPH::Array<unsigned> head(count + 1, count), sibling(count);
					unsigned longest = 0;
					for (unsigned i = count; i-- > 0;) {
						unsigned rank = 0;
						for (auto id : cells[i].mVertex)
							rank = MAX(rank, depth[id]);
						++rank;
						for (auto id : cells[i].mVertex)
							depth[id] = rank;
						sibling[i] = head[rank];
						head[rank] = i;
						longest = MAX(longest, rank);
					}
					JPH::Array<unsigned> next(targets.size(), 0);
					JPH::Array<unsigned> used;
					player.particles.resize(targets.size());
					player.batches.reserve((count + 3) / 4);
					unsigned first_open = 0;
					for (unsigned rank = longest; rank > 0; --rank) {
						for (unsigned i = head[rank]; i != count; i = sibling[i]) {
							const auto &cell = cells[i];
							unsigned batch = first_open;
							for (auto id : cell.mVertex)
								batch = MAX(batch, next[id]);
							while (batch < used.size() && used[batch] == 4)
								++batch;
							if (batch == used.size()) {
								used.push_back(0);
								player.batches.emplace_back();
							}
							for (auto id : cell.mVertex)
								next[id] = batch + 1;
							auto &packet = player.batches[batch];
							const unsigned lane = used[batch]++;
							++player.fem_cells;
							for (int j = 0; j < 4; ++j)
								packet.id[j][lane] = cell.mVertex[j];
							packet.volume[lane] = cell.mSixRestVolume / 6.0f;
							packet.min_six[lane] = 0.2f * cell.mSixRestVolume;
							while (first_open < used.size() && used[first_open] == 4)
								++first_open;
						}
					}
					// Pad with lane zero. The solver scatters absolute positions, so
					// duplicate lanes write identical results without adding twice.
					for (size_t i = 0; i < used.size(); ++i) {
						auto &packet = player.batches[i];
						for (unsigned lane = used[i]; lane < 4; ++lane) {
							for (int j = 0; j < 4; ++j)
								packet.id[j][lane] = packet.id[j][0];
							packet.volume[lane] = packet.volume[0];
							packet.min_six[lane] = packet.min_six[0];
						}
					}
					const uint64_t built = SlimeTiming::now();
					timing.batching = built - mark;
					mark = built;
				}
				// Form four inverse rest matrices directly in the solver's lane order.
				// Columns 0..2 hold x, y and z for the four independent cells.
				auto corners = [&](const unsigned *id) {
					return JPH::Mat44(JPH::Vec4(targets[id[0]]), JPH::Vec4(targets[id[1]]),
							JPH::Vec4(targets[id[2]]), JPH::Vec4(targets[id[3]])).Transposed();
				};
				auto cross = [](const JPH::Mat44 &a, const JPH::Mat44 &b, JPH::Vec4 *row) {
					row[0] = a.GetColumn4(1) * b.GetColumn4(2) - a.GetColumn4(2) * b.GetColumn4(1);
					row[1] = a.GetColumn4(2) * b.GetColumn4(0) - a.GetColumn4(0) * b.GetColumn4(2);
					row[2] = a.GetColumn4(0) * b.GetColumn4(1) - a.GetColumn4(1) * b.GetColumn4(0);
				};
				for (auto &packet : player.batches) {
					const auto x = corners(packet.id[0]);
					const auto a = corners(packet.id[1]) - x;
					const auto b = corners(packet.id[2]) - x;
					const auto c = corners(packet.id[3]) - x;
					auto &rows = packet.grad;
					cross(b, c, rows[0]);
					cross(c, a, rows[1]);
					cross(a, b, rows[2]);
					const auto det = a.GetColumn4(0) * rows[0][0] + a.GetColumn4(1) * rows[0][1] + a.GetColumn4(2) * rows[0][2];
					const auto inv_det = JPH::Vec4::sReplicate(1.0f) / det;
					for (auto &row : rows)
						for (auto &value : row)
							value *= inv_det;
					// Dm_active = A Dm. Apply A^-1 to each rest gradient.
					// The two transverse stretches keep det(A) = 1.
					if (drive.chamber && (drive.shortening > 0 || player.paddles)) {
						for (int lane = 0; lane < 4; ++lane) {
							auto centroid = JPH::Vec3::sZero();
							for (auto &ids : packet.id)
								centroid += JPH::Vec3(rest->mVertices[ids[lane]].mPosition) * 0.25f;
							auto axis = to_jolt(drive.fiber);
							float shortening = drive.shortening;
							if (player.paddles) {
								if (centroid.LengthSq() <= 1.0f)
									continue;
								const int k = centroid.GetX() > 0 ? 1 : 0;
								axis = player.paddle_axis[k];
								const auto signal = player.contraction[k];
								const auto radial = centroid - axis * centroid.Dot(axis);
								if (radial.Dot(signal) <= 0.012f * signal.Length())
									continue;
								shortening = signal.Length();
							} else if (centroid.GetY() <= 1 || centroid.GetX() * side.GetX() < drive.cut) {
								continue;
							}
							const float along = 1.0f / (1.0f - shortening);
							const float across = Math::sqrt(1.0f - shortening);
							for (auto &row : rows) {
								JPH::Vec3 g(row[0][lane], row[1][lane], row[2][lane]);
								g = g * across + axis * ((along - across) * g.Dot(axis));
								for (int j = 0; j < 3; ++j)
									row[j][lane] = g[j];
							}
						}
					}
				}
			}
			const uint64_t edge_start = SlimeTiming::now();
			timing.gradients = edge_start - mark;
			// For FEM these lengths are actuator diagnostics and broad-phase hints only.
			if (state.edges.empty())
				state.edges = rest->mEdgeConstraints;
			for (auto &edge : state.edges)
				edge.mRestLength = (targets[edge.mVertex[0]] - targets[edge.mVertex[1]]).Length();
			const uint64_t end = SlimeTiming::now();
			timing.edges = end - edge_start;
			timing.targets = end - start;
		}
	} else if (state.height != height || state.softness != softness) {
		const uint64_t start = SlimeTiming::now();
		// Keep the requested strain within a single step of what the cage
		// actually achieved. A blocked actuator cannot wind up indefinitely.
		unsigned top = 0, bottom = 0;
		for (unsigned i = 1; i < rest->mSlimeSurfaceCount; ++i) {
			float y = rest->mVertices[i].mPosition.y;
			if (y > rest->mVertices[top].mPosition.y) top = i;
			if (y < rest->mVertices[bottom].mPosition.y) bottom = i;
		}
		float span = rest->mVertices[top].mPosition.y - rest->mVertices[bottom].mPosition.y;
		// Use the same strain rate in both directions. A faster contraction
		// produces a cumulative rotation on repeated free-space cycles.
		float target = Math::move_toward(state.height, height, 0.85f * p_step);
		if (span > 1e-6f && height > state.height) {
			const auto axis = motion.GetVertex(top).mPosition - motion.GetVertex(bottom).mPosition;
			float achieved = axis.Length() / span;
			// An elastic load at a hard stop should not continue to turn the
			// cage. Back off to the achieved length until clearance returns.
			target = MIN(target, MAX(0.5f, achieved + 0.9f * p_step));
			if (motion.mSlimeClearance < FLT_MAX) {
				// Stop adding work at a fixed gap. The contact pass releases
				// the limit as soon as either plane is no longer present.
				target = MIN(target, MAX(0.5f, motion.mSlimeClearance / span));
			}
		}
		state.height = target;
		state.softness = softness;
		if (state.height == 1.0f && softness == 1.0f) {
			// Return to Jolt's exact optimized edges and stop expanding the
			// broad-phase query for an actuator that is no longer running.
			state.edges.clear();
		} else {
			if (state.edges.empty()) {
				state.edges = rest->mEdgeConstraints;
			}
			float horizontal = 1.0f / Math::sqrt(state.height);
			JPH::Vec3 stretch(horizontal, state.height, horizontal);
			for (size_t i = 0; i < state.edges.size(); ++i) {
				auto &edge = state.edges[i];
				const auto &original = rest->mEdgeConstraints[i];
				JPH::Vec3 axis_a(rest->mVertices[edge.mVertex[0]].mPosition);
				JPH::Vec3 axis_b(rest->mVertices[edge.mVertex[1]].mPosition);
				const auto delta = axis_a - axis_b;
				// Preserve the adapter's original shrink factor. Always derive
				// from rest, never from the previous target.
				edge.mRestLength = original.mRestLength * ((delta * stretch).Length() / delta.Length());
				edge.mCompliance = softness * original.mCompliance;
			}
		}
		motion.mSlimeTiming.targets = SlimeTiming::now() - start;
	}
}
