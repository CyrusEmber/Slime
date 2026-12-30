#include "chunk_filter.h"

#include <algorithm>

// A quiet block still owes poses. Only reject them when the closest point
// of the complete block's bounds is strictly beyond the inclusive radius.
bool SlimeECS::Column::outside(int occupied, const Vector3 &center, double far_sq) {
	if (!schedule) {
		schedule = std::make_unique<ChunkFragment>();
	}
	if (schedule->kind != ChunkFragment::TREE_BOUNDS) {
		const Vector3 *points = vectors.ptr();
		Vector3 low = points[0], high = points[0];
		for (int i = 1; i < occupied; ++i) {
			low = low.min(points[i]);
			high = high.max(points[i]);
		}
		schedule->low = low;
		schedule->high = high;
		schedule->kind = ChunkFragment::TREE_BOUNDS;
	}
	return center.distance_squared_to(center.clamp(schedule->low, schedule->high)) > far_sq;
}

// A region consumes these indices before any view or structural change.
// Only the two timers are writable. No object lookup or callbacks inside a chunk.
Array SlimeECS::step_meadow(int64_t query, int64_t region, double dt, const Vector3 &center, double far_sq) {
	const Query *q = begin_filter(query);
	if (!q || !center.is_finite() || !Math::is_finite(dt) || dt <= 0 || !Math::is_finite(far_sq) || far_sq < 0) {
		return Array();
	}
	const int owner = q->region, position = q->tree_position, order = q->tree_order;
	const int regrow = q->regrow, shake = q->tree_shake;
	if (owner < 0 || position < 0 || order < 0 || regrow < 0 || shake < 0) {
		return Array();
	}

	struct Pose {
		int64_t index;
		double remaining;
		bool operator<(const Pose &other) const { return index < other.index; }
	};
	PackedInt64Array due;
	std::vector<Pose> poses;
	bool has_shake = false;
	for (int group : q->groups) {
		Archetype &a = layouts[group];
		int left = a.count;
		for (Chunk &chunk : a.blocks) {
			const int64_t *owners = chunk.columns[a.index[owner]].ints.ptr();
			const Vector3 *positions = chunk.columns[a.index[position]].vectors.ptr();
			const int64_t *indices = chunk.columns[a.index[order]].ints.ptr();
			Column &growth_col = chunk.columns[a.index[regrow]];
			Column &motion_col = chunk.columns[a.index[shake]];
			const int n = MIN(left, block_size);
			double *growth = growth_col.reals.ptrw();
			double *motion = motion_col.reals.ptrw();
			auto present = [&](int j) {
				if (positions[j].distance_squared_to(center) <= far_sq) {
					if (poses.empty()) {
						poses.reserve(MIN(64, a.count));
					}
					has_shake |= motion[j] > 0;
					poses.push_back({ indices[j], motion[j] });
				}
			};
			auto quiet = [](const Column &col) {
				return col.schedule && col.schedule->kind == ChunkFragment::POSITIVE_TIMER && col.schedule->earliest > 0;
			};
			const bool skip = filter_stats.mode == FRAGMENT && quiet(growth_col) && quiet(motion_col);
			if (skip || (filter_stats.mode & ROW_MASK)) {
				if (skip) {
					filter_stats.blocks += 2;
					filter_stats.skipped += 2;
				} else {
					advance_timer(growth_col, n, dt, owners, region, [&](int j) { due.push_back(indices[j]); });
					advance_timer(motion_col, n, dt, owners, region, [](int) {});
				}
				if ((filter_stats.mode & FRAGMENT) && chunk.columns[a.index[position]].outside(n, center, far_sq)) {
					left -= n;
					continue;
				}
				for (int j = 0; j < n; ++j) {
					if (owners[j] == region) {
						present(j);
					}
				}
			} else {
				// Keep the original fused loop on active chunks. An entry
				// belonging to another region cannot certify a quiet block.
				bool idle = true;
				for (int j = 0; j < n; ++j) {
					if (owners[j] != region) {
						idle = false;
						continue;
					}
					if (growth[j] > 0) {
						growth[j] = MAX(0.0, growth[j] - dt);
						if (growth[j] == 0) {
							due.push_back(indices[j]);
						}
						idle = false;
					}
					if (motion[j] > 0) {
						motion[j] = MAX(0.0, motion[j] - dt);
						idle = false;
					}
					if (positions[j].distance_squared_to(center) <= far_sq) {
						if (poses.empty()) {
							poses.reserve(MIN(64, a.count));
						}
						has_shake |= motion[j] > 0;
						poses.push_back({ indices[j], motion[j] });
					}
				}
				filter_stats.blocks += 2;
				filter_stats.examined += n * 2;
				for (Column *col : { &growth_col, &motion_col }) {
					col->invalidate_schedule();
					if (idle && filter_stats.mode == FRAGMENT) {
						if (!col->schedule) {
							col->schedule = std::make_unique<ChunkFragment>();
						}
						col->schedule->kind = ChunkFragment::POSITIVE_TIMER;
						col->schedule->earliest = INT64_MAX;
						col->schedule->from = 0;
						col->schedule->through = -1;
						filter_stats.rebuilt++;
					}
				}
			}
			left -= n;
		}
	}
	// Swap erase can change row order. Preserve the script's gust event order.
	if (!std::is_sorted(poses.begin(), poses.end())) {
		std::sort(poses.begin(), poses.end());
	}
	PackedInt64Array visible;
	PackedFloat64Array remaining;
	visible.resize(poses.size());
	int64_t *ids = visible.ptrw();
	for (size_t i = 0; i < poses.size(); ++i) {
		ids[i] = poses[i].index;
	}
	// A quiet region needs no per-pose shake payload.
	if (has_shake) {
		remaining.resize(poses.size());
		double *times = remaining.ptrw();
		for (size_t i = 0; i < poses.size(); ++i) {
			times[i] = poses[i].remaining;
		}
	}
	Array result;
	result.resize(3);
	result[0] = due;
	result[1] = visible;
	result[2] = remaining;
	return result;
}
