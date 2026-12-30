#include "chunk_filter.h"

#include "core/object/script_instance.h"

namespace {
// The species controller chooses a goal. Distance, heading and gait use the
// same lake frame and units. Only horizontal progress advances the phase.
Vector3 swim(const Vector3 &pos, const Vector3 &goal, double desired, double dt, double phase_rate,
		double &speed, double &heading, double &phase) {
	speed = Math::move_toward(speed, desired, dt * 6.0);
	const Vector3 next = pos.move_toward(goal, dt * speed);
	Vector3 travel = next - pos;
	travel.y = 0;
	if (travel.length_squared() > 0.00000001) {
		heading = Math::rotate_toward(heading, Math::atan2(double(travel.x), double(travel.z)), 6.5 * dt);
		phase = Math::fposmod(phase + travel.length() * phase_rate, Math::TAU);
	}
	return next;
}
}

SlimeECS::LakePlan SlimeECS::resolve_lake(const Query &q, LakeUse use) const {
	LakePlan plan;
	if (q.region < 0) {
		return plan;
	}
	auto lookup = [&](const StringName &name, Variant::Type type, Query::Access permission) -> FieldID {
		if (lake_lookups >= 0) {
			++lake_lookups;
		}
		const FieldID *id = fields.getptr(name);
		if (!id || !q.allows(*id, permission) || schema[*id].reference || schema[*id].initial.get_type() != type) {
			return -1;
		}
		return *id;
	};
	auto type_id = [&](const StringName &name) {
		if (lake_lookups >= 0) {
			++lake_lookups;
		}
		const ComponentID *id = component_ids.getptr(name);
		return id ? *id : -1;
	};
	if (q.agent >= 0 && (use == LakeUse::ALL || use == LakeUse::RANGE)) {
		const FieldID pos = lookup(SNAME("LakeMotion.position"), Variant::VECTOR3, Query::READ);
		if (pos >= 0 && definitions[schema[pos].owner].grouped) {
			plan.range = pos;
		}
	}
	if (use == LakeUse::RANGE) {
		return plan;
	}
	const ComponentID school = type_id(SNAME("KoiSchoolMember"));
	const ComponentID behavior = type_id(SNAME("KoiBehavior"));
	const ComponentID motion = type_id(SNAME("LakeMotion"));
	plan.exclude = (school >= 0 ? bit(school) : 0) | (behavior >= 0 ? bit(behavior) : 0);
	const bool grouped = school >= 0;
	// A swan needs only LakeMotion, even before the first school is declared.
	const bool shared = grouped || use == LakeUse::SWAN || (q.agent >= 0 && motion >= 0 && (q.all & bit(motion)));
	plan.position = lookup(shared ? SNAME("LakeMotion.position") : SNAME("koi_position"), Variant::VECTOR3, Query::WRITE);
	if (plan.position < 0) {
		return plan;
	}
	plan.speed = lookup(shared ? SNAME("LakeMotion.speed") : SNAME("koi_speed"), Variant::FLOAT, Query::WRITE);
	plan.yaw = lookup(shared ? SNAME("LakeMotion.yaw") : SNAME("koi_yaw"), Variant::FLOAT, Query::WRITE);
	plan.phase = lookup(shared ? SNAME("LakeMotion.phase") : SNAME("koi_phase"), Variant::FLOAT, Query::WRITE);
	if (plan.speed < 0 || plan.yaw < 0 || plan.phase < 0) {
		return plan;
	}
	if (shared) {
		if (motion < 0 || !definitions[motion].grouped || schema[plan.position].owner != motion ||
				schema[plan.speed].owner != motion || schema[plan.yaw].owner != motion || schema[plan.phase].owner != motion) {
			return plan;
		}
		plan.swan = q.agent >= 0;
	}
	if (use == LakeUse::SWAN || shared != grouped) {
		return plan;
	}
	plan.order = lookup(grouped ? SNAME("KoiSchoolMember.order") : SNAME("koi_order"), Variant::INT, Query::REQUIRED);
	plan.home = lookup(grouped ? SNAME("KoiSchoolMember.origin") : SNAME("koi_origin"), Variant::VECTOR3, Query::REQUIRED);
	plan.level = lookup(grouped ? SNAME("KoiSchoolMember.surface") : SNAME("koi_surface"), Variant::FLOAT, Query::REQUIRED);
	plan.member = lookup(grouped ? SNAME("KoiSchoolMember.member") : SNAME("koi_member"), Variant::INT, Query::REQUIRED);
	plan.escape = lookup(grouped ? SNAME("KoiBehavior.flee") : SNAME("koi_flee"), Variant::VECTOR3, Query::WRITE);
	plan.clock = lookup(grouped ? SNAME("KoiBehavior.clock") : SNAME("koi_clock"), Variant::FLOAT, Query::WRITE);
	plan.elapsed = lookup(grouped ? SNAME("KoiBehavior.elapsed") : SNAME("koi_elapsed"), Variant::FLOAT, Query::WRITE);
	plan.cooldown = lookup(grouped ? SNAME("KoiBehavior.cooldown") : SNAME("koi_cooldown"), Variant::FLOAT, Query::WRITE);
	plan.fed = lookup(grouped ? SNAME("KoiBehavior.fed") : SNAME("koi_fed"), Variant::INT, Query::WRITE);
	plan.action = lookup(grouped ? SNAME("KoiBehavior.action") : SNAME("koi_action"), Variant::INT, Query::WRITE);
	plan.koi = plan.order >= 0 && plan.home >= 0 && plan.level >= 0 && plan.member >= 0 &&
			plan.escape >= 0 && plan.clock >= 0 && plan.elapsed >= 0 && plan.cooldown >= 0 && plan.fed >= 0 && plan.action >= 0;
	return plan;
}

// Keep the original actor order, inclusive radius and immediate first hit.
// Unbound species still supply their own simulation position. -1 rejects a
// stale roster and asks the region to use its existing ordered observation.
int SlimeECS::lake_in_range(int64_t query, int64_t region, const PackedInt64Array &members,
		const Array &actors_in_order, Vector3 center, double far_sq) const {
	const Query *q = queries.getptr(query);
	if (!q || q->agent < 0 || q->region < 0 || !region || !center.is_finite() ||
			!(far_sq >= 0) || actors_in_order.size() != members.size()) {
		return -1;
	}
	const FieldID position = resolve_on_step ? resolve_lake(*q, LakeUse::RANGE).range : q->lake.range;
	if (position < 0) {
		return -1;
	}
	for (int i = 0; i < members.size(); ++i) {
		if (!alive(members[i])) {
			return -1;
		}
		const Slot &s = slots[uint32_t(members[i])];
		const Archetype &a = layouts[s.group];
		if (!q->matches(a.mask)) {
			return -1;
		}
		const Chunk &chunk = a.blocks[s.row / block_size];
		const int row = s.row % block_size;
		if (chunk.columns[a.index[q->region]].ints[row] != region) {
			return -1;
		}
		const ColumnIndex col = a.index[position];
		Vector3 point;
		if (col >= 0) {
			point = chunk.columns[col].vectors[row];
		} else {
			Object *owner = actors_in_order[i].get_validated_object();
			Variant fallback;
			if (!owner || !owner->get_script_instance() || !owner->get_script_instance()->get(SNAME("pos"), fallback) ||
					fallback.get_type() != Variant::VECTOR3) {
				return -1;
			}
			point = fallback;
		}
		if (point.distance_squared_to(center) <= far_sq) {
			return 1;
		}
	}
	return 0;
}

bool SlimeECS::step_swan(int64_t query, int64_t region, int64_t id, Vector3 goal, double desired, double dt, Array pose) {
	const Query *q = queries.getptr(query);
	if (!q || q->agent < 0 || q->region < 0 || !region || !alive(id) || !goal.is_finite() ||
			!Math::is_finite(desired) || desired < 0 || !Math::is_finite(dt) || dt < 0 ||
			pose.size() != 3 || pose.is_read_only() || pose.is_typed()) {
		return false;
	}
	const Slot &s = slots[uint32_t(id)];
	Archetype &a = layouts[s.group];
	const LakePlan &plan = resolve_on_step ? resolve_lake(*q, LakeUse::SWAN) : q->lake;
	if (!plan.swan || !q->matches(a.mask) || (a.mask & plan.exclude)) {
		return false;
	}
	const FieldID position = plan.position, speed = plan.speed, yaw = plan.yaw, phase = plan.phase;
	Chunk &chunk = a.blocks[s.row / block_size];
	const int row = s.row % block_size;
	if (chunk.columns[a.index[q->region]].ints[row] != region) {
		return false;
	}
	Column &positions = chunk.columns[a.index[position]];
	Column &speeds = chunk.columns[a.index[speed]];
	Column &headings = chunk.columns[a.index[yaw]];
	Column &cycles = chunk.columns[a.index[phase]];
	double v = speeds.reals[row], angle = headings.reals[row], cycle = cycles.reals[row];
	const Vector3 next = swim(positions.vectors[row], goal, desired, dt, 6.0, v, angle, cycle);
	if (!next.is_finite() || !Math::is_finite(v) || !Math::is_finite(angle) || !Math::is_finite(cycle)) {
		return false;
	}
	positions.set_vector(row, next);
	speeds.set(row, v);
	headings.set(row, angle);
	cycles.set(row, cycle);
	pose[0] = next;
	pose[1] = angle;
	pose[2] = cycle;
	return true;
}

// Script chooses actions and goals. Read and commit use the same compiled
// layout. Neither call retains row pointers across the script boundary.
Array SlimeECS::school_rows(int64_t query, int64_t region, const PackedInt64Array &members,
		int64_t paused, const Array &updates) {
	const bool commit = !updates.is_empty();
	const Query *q = commit ? queries.getptr(query) : begin_filter(query);
	if (!q || !region || members.is_empty()) {
		return {};
	}
	const LakePlan &plan = resolve_on_step ? resolve_lake(*q, LakeUse::KOI) : q->lake;
	if (!plan.koi) {
		return {};
	}
	const FieldID columns_by_field[] = { plan.position, plan.yaw, plan.phase, plan.clock, plan.elapsed,
		plan.action, plan.speed, plan.escape, plan.cooldown, plan.fed, plan.home, plan.level, plan.member };
	constexpr int writable = 10;
	constexpr int stride = 1 + sizeof(columns_by_field) / sizeof(columns_by_field[0]);
	if (members.size() > INT_MAX / stride || (commit && updates.size() != members.size() * stride)) {
		return {};
	}
	const int owner = q->region, order = plan.order;

	// Resolve the region's handles before writing anything. Consecutive rows
	// share a range. A swap can split a school without changing event order.
	struct Run {
		Chunk *chunk;
		Archetype *layout;
		int first, end, occupied, offset;
		Column &col(FieldID field) const { return chunk->columns[layout->index[field]]; }
	};
	// Most schools occupy one span. Only allocate scratch space after a split.
	Run first{};
	Run *last = nullptr;
	std::vector<Run> extra;
	for (int i = 0; i < members.size(); ++i) {
		// Include both the initial read and the commit preflight.
		filter_stats.validated++;
		const int64_t id = members[i];
		if (!alive(id)) {
			return {};
		}
		const Slot &slot = slots[uint32_t(id)];
		Archetype &a = layouts[slot.group];
		if (!q->matches(a.mask)) {
			return {};
		}
		Chunk &chunk = a.blocks[slot.row / block_size];
		const int j = slot.row % block_size;
		if (chunk.columns[a.index[owner]].ints[j] != region || chunk.columns[a.index[order]].ints[j] != i) {
			return {};
		}
		if (commit) {
			const int base = i * stride;
			const bool inactive = chunk.columns[a.index[plan.action]].ints[j] == paused;
			if (inactive) {
				if (updates[base].get_type() != Variant::NIL) {
					return {};
				}
			} else {
				if (updates[base].get_type() != Variant::INT || int64_t(updates[base]) != id) {
					return {};
				}
				for (int k = 0; k < writable; ++k) {
					const Variant &v = updates[base + 1 + k];
					if (v.get_type() != schema[columns_by_field[k]].initial.get_type() ||
							(v.get_type() == Variant::FLOAT && !Math::is_finite(double(v))) ||
							(v.get_type() == Variant::VECTOR3 && !Vector3(v).is_finite())) {
						return {};
					}
				}
			}
		}
		if (last && last->chunk == &chunk && last->end == j) {
			last->end++;
		} else {
			Run span{ &chunk, &a, j, j + 1, MIN(block_size, a.count - slot.row + j), i };
			if (!last) {
				first = span;
				last = &first;
			} else {
				extra.push_back(span);
				last = &extra.back();
			}
		}
	}

	Array out;
	if (!commit) {
		out.resize(members.size() * stride);
	}
	for (size_t span = 0; span <= extra.size(); ++span) {
		const Run &row = span ? extra[span - 1] : first;
		if (commit) {
			for (int j = row.first; j < row.end; ++j) {
				const int base = (row.offset + j - row.first) * stride;
				if (updates[base].get_type() == Variant::NIL) {
					continue;
				}
				for (int k = 0; k < writable; ++k) {
					row.col(columns_by_field[k]).set(j, updates[base + 1 + k]);
				}
			}
			continue;
		}
		Column &actions = row.col(plan.action);
		if (actions.schedule && actions.schedule->kind == ChunkFragment::KOI_ACTIVE && actions.schedule->excluded != paused) {
			actions.invalidate_schedule();
		}
		visit_due(actions, ChunkFragment::KOI_ACTIVE, row.first, row.end, row.occupied, 0, nullptr, 0,
				[&](int j) { return actions.ints[j] == paused ? INT64_MAX : int64_t(0); },
				[&](int j) {
					const int base = (row.offset + j - row.first) * stride;
					out[base] = row.chunk->ids[j];
					for (int k = 0; k < stride - 1; ++k) {
						out[base + 1 + k] = row.col(columns_by_field[k]).get(j);
					}
				});
		if (actions.schedule) {
			actions.schedule->excluded = paused;
		}
	}
	return commit ? updates : out;
}
