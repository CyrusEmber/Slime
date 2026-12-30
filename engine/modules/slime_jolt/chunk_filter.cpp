#include "chunk_filter.h"

bool SlimeECS::set_chunk_filter(int mode) {
	if (mode < 0 || (mode & ~(FRAGMENT | ROW_MASK))) {
		return false;
	}
	default_filter_mode = mode;
	filter_stats = {};
	filter_stats.mode = mode;
	return true;
}

const SlimeECS::Query *SlimeECS::begin_filter(int64_t query) {
	const Query *q = queries.getptr(query);
	filter_stats = {};
	filter_stats.mode = q && q->filter >= 0 ? q->filter : default_filter_mode;
	return q;
}

Dictionary SlimeECS::chunk_filter_stats() const {
	Dictionary stats;
	stats["mode"] = filter_stats.mode;
	stats["ranges"] = filter_stats.blocks;
	stats["skipped"] = filter_stats.skipped;
	stats["examined"] = filter_stats.examined;
	stats["selected"] = filter_stats.selected;
	stats["words"] = filter_stats.words;
	stats["rebuilt"] = filter_stats.rebuilt;
	stats["reused"] = filter_stats.reused;
	stats["validated"] = filter_stats.validated;
	return stats;
}

// Read-only selection of absolute due ticks. The existing owner supplies
// deadlines and immediate wakes. Selecting twice never advances a clock.
PackedInt64Array SlimeECS::select_due(int64_t query, const StringName &work, int64_t tick, const StringName &filter, int64_t match) {
	PackedInt64Array result;
	const Query *q = begin_filter(query);
	if (!q) {
		return result;
	}
	const int col = query_field(*q, work, Variant::INT);
	const int by = filter == StringName() ? -1 : query_field(*q, filter, Variant::INT);
	if (col < 0 || (filter != StringName() && by < 0)) {
		return result;
	}
	for (int group : q->groups) {
		Archetype &a = layouts[group];
		int left = a.count;
		for (Chunk &chunk : a.blocks) {
			const int n = MIN(left, block_size);
			const int64_t *owners = by < 0 ? nullptr : chunk.columns[a.index[by]].ints.ptr();
			Column &work_column = chunk.columns[a.index[col]];
			const int64_t *values = work_column.ints.ptr();
			visit_due(work_column, ChunkFragment::DEADLINE, 0, n, n, tick, owners, match,
					[&](int j) { return values[j]; },
					[&](int j) { result.push_back(chunk.ids[j]); });
			left -= n;
		}
	}
	return result;
}
