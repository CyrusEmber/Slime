#pragma once

#include <chrono>
#include <cstdint>
#include <cstdlib>

// Probe-only instrumentation. Durations are nanoseconds. No shared
// accumulators: broad phase hands off to the first vertex batch, the last
// batch closes the query interval, then the single group solver and Jolt's
// serial finalize job own their respective phases.
struct SlimeTiming {
	uint64_t targets = 0;
	// Non-overlapping parts of player targets, measured before Jolt's update.
	uint64_t shape = 0;
	uint64_t batching = 0;
	uint64_t gradients = 0;
	uint64_t edges = 0;
	// Counts per body, excluding padding lanes.
	uint64_t fem_visits = 0;
	uint64_t fem_collapsed = 0;
	uint64_t pairs = 0;
	uint64_t query = 0;
	uint64_t internal = 0;
	// Subsets of internal, accumulated on the group leader.
	uint64_t iteration = 0;
	uint64_t fem = 0;
	uint64_t fem_forward = 0;
	uint64_t drive = 0;
	uint64_t process_group = 0;
	uint64_t balance = 0;
	uint64_t contact = 0;
	uint64_t response = 0;
	uint64_t writeback = 0;
	uint64_t wait = 0;
	uint64_t update = 0;
	uint64_t stamp = 0;

	static bool requested() {
#ifdef _MSC_VER
		size_t size = 0;
		char value[2];
		return getenv_s(&size, value, sizeof(value), "SLIME_PROBE_TIMING") == 0 && size == 2 && value[0] == '1';
#else
		const char *value = std::getenv("SLIME_PROBE_TIMING");
		return value && value[0] == '1' && value[1] == '\0';
#endif
	}

	static bool enabled() {
		static const bool active = requested();
		return active;
	}

	static uint64_t now() {
		if (!enabled())
			return 0;
		using namespace std::chrono;
		return uint64_t(duration_cast<nanoseconds>(steady_clock::now().time_since_epoch()).count());
	}
};
