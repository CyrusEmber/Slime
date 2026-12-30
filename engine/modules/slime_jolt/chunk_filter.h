#pragma once

#include "slime_ecs.h"

#ifdef _MSC_VER
#include <intrin.h>
#endif

// Stream the mask one word at a time, even for a 4096-row chunk. Its bits
// refer to physical row offsets, never to fields in an archetype signature.
struct SlimeRowMask {
	uint64_t bits = 0;

	int pop_first() {
#ifdef _MSC_VER
		unsigned long index;
		_BitScanForward64(&index, bits);
#else
		const int index = __builtin_ctzll(bits);
#endif
		bits &= bits - 1;
		return int(index);
	}
};

// The caller validates the query and scope before visiting. No callbacks into
// script or structural mutations are allowed until this range is consumed.
template <typename Deadline, typename Visit>
void SlimeECS::visit_due(Column &work, ChunkFragment::Kind kind, int first, int end, int occupied,
		int64_t tick, const int64_t *owners, int64_t owner, Deadline deadline, Visit visit) {
	const int filter_mode = filter_stats.mode;
	const bool whole = first == 0 && end == occupied;
	const bool use_mask = filter_mode & ROW_MASK;
	// Only complete, unfiltered masks can be reused across requests. On a
	// partial range a bit is valid for this invocation alone.
	const bool cache_mask = use_mask && whole && !owners;
	if (!work.schedule && whole && (cache_mask || (filter_mode & FRAGMENT))) {
		work.schedule = std::make_unique<ChunkFragment>();
	}
	ChunkFragment *summary = work.schedule.get();
	const bool valid = summary && summary->kind == kind;
	filter_stats.blocks++;
	if ((filter_mode & FRAGMENT) && valid && summary->earliest > tick) {
		filter_stats.skipped++;
		return;
	}
	const bool reuse = cache_mask && valid && summary->from <= tick && tick <= summary->through;
	const bool rebuild = !valid && whole && summary && (filter_mode & FRAGMENT || cache_mask);
	int64_t earliest = INT64_MAX;
	int64_t through = INT64_MAX;
	if (reuse) {
		filter_stats.reused++;
	} else {
		filter_stats.examined += end - first;
		if (cache_mask) {
			summary->words.resize((end + 63) / 64);
		}
	}
	auto eligible = [&](int j) {
		const int64_t due = deadline(j);
		// The lower bound covers all owners, even on a filtered call.
		if (rebuild && due < earliest) {
			earliest = due;
		}
		if (cache_mask && due > tick) {
			through = MIN(through, due - 1);
		}
		return due <= tick && (!owners || owners[j] == owner);
	};
	int selected = 0;
	if (use_mask) {
		for (int base = first & ~63; base < end; base += 64) {
			const int lo = MAX(first, base);
			const int hi = MIN(end, base + 64);
			SlimeRowMask mask;
			if (reuse) {
				mask.bits = summary->words[base / 64];
			} else {
				for (int j = lo; j < hi; ++j) {
					mask.bits |= uint64_t(eligible(j)) << (j - base);
				}
				if (cache_mask) {
					summary->words[base / 64] = mask.bits;
				}
			}
			filter_stats.words++;
			const uint64_t range = (UINT64_MAX << (lo - base)) & (UINT64_MAX >> (base + 64 - hi));
			if (mask.bits == range) {
				for (int j = lo; j < hi; ++j) {
					visit(j);
				}
				selected += hi - lo;
			} else {
				while (mask.bits) {
					visit(base + mask.pop_first());
					selected++;
				}
			}
		}
	} else {
		for (int j = first; j < end; ++j) {
			if (eligible(j)) {
				visit(j);
				selected++;
			}
		}
	}
	filter_stats.selected += selected;
	if (rebuild) {
		summary->kind = kind;
		summary->earliest = earliest;
		summary->from = 0;
		summary->through = -1;
		filter_stats.rebuilt++;
	}
	if (cache_mask && !reuse) {
		summary->from = tick;
		summary->through = through;
	}
}

// Cache positive rows across countdowns. A transition to zero changes the
// predicate, so invalidate after visiting (including the mask build step).
template <typename Expire>
void SlimeECS::advance_timer(Column &column, int n, double dt, const int64_t *owners, int64_t owner, Expire expire) {
	double *remaining = column.reals.ptrw();
	bool expired = false;
	visit_due(column, ChunkFragment::POSITIVE_TIMER, 0, n, n, 0, nullptr, 0,
			[&](int j) { return remaining[j] > 0 ? int64_t(0) : INT64_MAX; },
			[&](int j) {
				// The cached predicate is owner independent, the write isn't.
				if (owners && owners[j] != owner) {
					return;
				}
				remaining[j] = MAX(0.0, remaining[j] - dt);
				if (remaining[j] == 0) {
					expired = true;
					expire(j);
				}
			});
	if (expired) {
		column.invalidate_schedule();
	}
}
