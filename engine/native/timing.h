#pragma once

#include <chrono>
#include <cstdint>
#include <cstdlib>

// Probe-only instrumentation. Durations are nanoseconds. No shared
// accumulators: each collision job owns its context, then the group leader
// owns simulation, then Jolt's single finalize job owns writeback.
struct SlimeTiming {
	uint64_t targets = 0;
	uint64_t pairs = 0;
	uint64_t query = 0;
	uint64_t internal = 0;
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
