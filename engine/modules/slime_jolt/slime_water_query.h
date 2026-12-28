#pragma once

#include "core/object/ref_counted.h"

// Each call works on data owned by the calling phase. Only decode runs on
// the render thread, with a private snapshot of the submitted requests.
class SlimeWaterQuery : public RefCounted {
	GDCLASS(SlimeWaterQuery, RefCounted);

protected:
	static void _bind_methods();

public:
	Array assemble(const Dictionary &requests, const Dictionary &locals, const Dictionary &samples, const Dictionary &due, const Dictionary &sounds, bool sound_due, double now, int capacity) const;
	PackedVector4Array pack(const Dictionary &batch, double now, double texel, int max_slice) const;
	Dictionary decode(const PackedByteArray &bytes, const Dictionary &batch, int64_t tick, const Array &layers, int wave_layer) const;
	int accept(const Dictionary &fields, const Dictionary &probes, Dictionary samples, double now) const;
};
