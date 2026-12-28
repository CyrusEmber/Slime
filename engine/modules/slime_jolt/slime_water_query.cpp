#include "slime_water_query.h"

#include "core/object/class_db.h"

#include <cstring>

void SlimeWaterQuery::_bind_methods() {
	ClassDB::bind_method(D_METHOD("assemble", "requests", "locals", "samples", "due", "sounds", "sound_due", "now", "capacity"), &SlimeWaterQuery::assemble);
	ClassDB::bind_method(D_METHOD("pack", "batch", "now", "texel", "max_slice"), &SlimeWaterQuery::pack);
	ClassDB::bind_method(D_METHOD("decode", "bytes", "batch", "tick", "layers", "wave_layer"), &SlimeWaterQuery::decode);
	ClassDB::bind_method(D_METHOD("accept", "fields", "probes", "samples", "now"), &SlimeWaterQuery::accept);
}

Array SlimeWaterQuery::assemble(const Dictionary &requests, const Dictionary &locals, const Dictionary &samples, const Dictionary &due, const Dictionary &sounds, bool sound_due, double now, int capacity) const {
	Dictionary batch;
	batch.reserve(requests.size());
	Array expired;
	int local_count = 0;
	for (const auto &entry : requests) {
		const Dictionary request = entry.value;
		const Variant *local = locals.getptr(request[SNAME("body")]);
		if (local) {
			const Dictionary policy = *local;
			if (int(request[SNAME("probe")]) >= 0 || (!bool(due.get(policy[SNAME("period")], false)) && samples.has(entry.key))) {
				continue;
			}
			++local_count;
		}
		Dictionary snapshot = request.duplicate();
		snapshot[SNAME("center_only")] = local != nullptr;
		batch[entry.key] = snapshot;
	}
	if (sound_due) {
		for (const auto &entry : sounds) {
			const Dictionary sound = entry.value;
			if (now > double(sound[SNAME("expires")])) {
				expired.push_back(entry.key);
			} else if (batch.size() < capacity) {
				batch[entry.key] = sound.duplicate();
			}
		}
	}
	Array result;
	result.push_back(batch);
	result.push_back(local_count);
	result.push_back(expired);
	return result;
}

PackedVector4Array SlimeWaterQuery::pack(const Dictionary &batch, double now, double texel, int max_slice) const {
	PackedVector4Array positions;
	ERR_FAIL_COND_V(texel <= 0.0 || max_slice < 0, positions);
	positions.resize(batch.size() * 3);
	Vector4 *out = positions.ptrw();
	int count = 0;
	for (const auto &entry : batch) {
		Dictionary request = entry.value;
		const Vector2 at = request[SNAME("position")];
		const double width = request[SNAME("width")];
		request[SNAME("time")] = now;
		const double slice = Math::floor(Math::log(MAX(1.0, width * 0.5 / texel)) / Math::log(2.0));
		const real_t minimum = CLAMP(slice, 0.0, double(max_slice));
		out[count++] = Vector4(at.x, at.y, minimum, width);
		if (!bool(request[SNAME("center_only")])) {
			out[count++] = Vector4(double(at.x) + 0.1, at.y, minimum, width);
			out[count++] = Vector4(at.x, double(at.y) + 0.1, minimum, width);
		}
	}
	positions.resize(count);
	return positions;
}

namespace {
// One post-interaction vector followed by the provider's ordered float4 layers.
// Copy individual records without assuming byte-buffer alignment.
constexpr int RECORD_BYTES = 192;
constexpr int VEC_BYTES = 4 * sizeof(float);

Vector4 read_layer(const uint8_t *p) {
	float v[4];
	std::memcpy(v, p, sizeof(v));
	return Vector4(v[0], v[1], v[2], v[3]);
}

Vector3 xyz(const Vector4 &v) {
	return Vector3(v.x, v.y, v.z);
}
} // namespace

Dictionary SlimeWaterQuery::decode(const PackedByteArray &bytes, const Dictionary &batch, int64_t tick, const Array &layers, int wave_layer) const {
	Dictionary fields;
	if (layers.size() != RECORD_BYTES / VEC_BYTES - 1 || wave_layer < 0 || wave_layer >= layers.size()) {
		return fields;
	}
	int64_t expected = 0;
	for (const auto &entry : batch) {
		const Dictionary request = entry.value;
		expected += bool(request[SNAME("center_only")]) ? RECORD_BYTES : 3 * RECORD_BYTES;
	}
	if (expected != bytes.size()) {
		return fields;
	}
	const uint8_t *record = bytes.ptr();
	fields.reserve(batch.size());
	for (const auto &entry : batch) {
		Dictionary result = entry.value;
		result[SNAME("tick")] = tick;
		result[SNAME("after_animated")] = read_layer(record);
		for (int i = 0; i < layers.size(); ++i) {
			result[layers[i]] = read_layer(record + (i + 1) * VEC_BYTES);
		}
		Vector3 normal(0, 1, 0);
		Vector2 slope;
		if (bool(result[SNAME("center_only")])) {
			record += RECORD_BYTES;
		} else {
			const uint8_t *wave = record + (wave_layer + 1) * VEC_BYTES;
			const Vector3 p = xyz(read_layer(wave));
			Vector3 px = xyz(read_layer(wave + RECORD_BYTES));
			Vector3 pz = xyz(read_layer(wave + 2 * RECORD_BYTES));
			px.x = double(px.x) - 0.1;
			pz.z = double(pz.z) - 0.1;
			normal = (p - px).cross(p - pz).normalized();
			normal.y *= -1;
			slope = -Vector2(normal.x, normal.z) / real_t(MAX(0.00001, Math::abs(double(normal.y))));
			record += 3 * RECORD_BYTES;
		}
		result[SNAME("normal")] = normal;
		result[SNAME("slope")] = slope;
		fields[entry.key] = result;
	}
	return fields;
}

int SlimeWaterQuery::accept(const Dictionary &fields, const Dictionary &probes, Dictionary samples, double now) const {
	int rejected = 0;
	for (const auto &entry : fields) {
		Dictionary result = entry.value;
		const Variant *probe = probes.getptr(entry.key);
		if (!probe || Dictionary(*probe).get_valid(SNAME("generation")) != result[SNAME("generation")]) {
			++rejected;
			continue;
		}
		const Variant *old = samples.getptr(entry.key);
		const Dictionary previous = old ? Dictionary(*old) : Dictionary();
		const double time = result[SNAME("time")];
		const Variant *previous_time = previous.getptr(SNAME("time"));
		if (time <= (previous_time ? double(*previous_time) : -1.0)) {
			++rejected;
			continue;
		}
		const double dt = previous_time ? time - double(*previous_time) : 0.0;
		Vector3 wave;
		Vector3 incident;
		if (dt >= 0.0001) {
			wave = xyz(Vector4(result[SNAME("AnimatedWavesLod")]) - Vector4(previous[SNAME("AnimatedWavesLod")])) / real_t(dt);
			incident = xyz(Vector4(result[SNAME("after_animated")]) - Vector4(previous[SNAME("after_animated")])) / real_t(dt);
		}
		const Vector4 flow = result[SNAME("FlowLod")];
		const Vector3 current(flow.x, 0, flow.y);
		result[SNAME("received_at")] = now;
		result[SNAME("wave_velocity")] = wave;
		result[SNAME("incident_velocity")] = incident;
		result[SNAME("flow_velocity")] = current;
		result[SNAME("surface_velocity")] = wave + current;
		samples[entry.key] = result;
	}
	return rejected;
}
