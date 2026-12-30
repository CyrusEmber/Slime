#include "chunk_filter.h"

#include "core/object/class_db.h"
#include "core/os/os.h"
#include "core/templates/hash_set.h"
#include "scene/3d/camera_3d.h"
#include "scene/3d/node_3d.h"
#include "scene/3d/visible_on_screen_notifier_3d.h"
#include "scene/resources/curve.h"
#include <atomic>
#include <climits>
#include <cmath>
#include <limits>

namespace {
// Positive, globally unique generation. IDs are never recycled on overflow.
std::atomic<uint64_t> next_generation{ 1 };
std::atomic<int64_t> next_query{ 1 };

bool valid_default(const Variant &value) {
	switch (value.get_type()) {
		case Variant::INT: return true;
		case Variant::FLOAT: return Math::is_finite(double(value));
		case Variant::VECTOR3: return Vector3(value).is_finite();
		default: return false;
	}
}
}

SlimeECS::SlimeECS() {
	// Read diagnostic switches once per world, never during a callback.
	OS *os = OS::get_singleton();
	resolve_on_step = os->get_environment("SLIME_ECS_LAKE_RESOLVE") == "runtime";
	if (os->get_environment("SLIME_ECS_LAKE_LOOKUPS") == "1") {
		lake_lookups = 0;
	}
}

void SlimeECS::Column::allocate(Variant::Type type, int capacity) {
	switch (type) {
		case Variant::INT: ints.resize(capacity); break;
		case Variant::FLOAT: reals.resize(capacity); break;
		case Variant::VECTOR3: vectors.resize(capacity); break;
		default: break; // Tags have no payload.
	}
}

void SlimeECS::Column::set_vector(int row, const Vector3 &value) {
	invalidate_schedule();
	vectors.set(row, value);
	const Vector3 extent = value.abs();
	magnitude = MAX(magnitude, MAX(extent.x, MAX(extent.y, extent.z)));
}

void SlimeECS::Column::set(int row, const Variant &v) {
	if (!ints.is_empty()) {
		invalidate_schedule();
		ints.set(row, int64_t(v));
	} else if (!reals.is_empty()) {
		invalidate_schedule();
		reals.set(row, double(v));
	} else if (!vectors.is_empty()) {
		set_vector(row, Vector3(v));
	}
}

Variant SlimeECS::Column::get(int row) const {
	if (!ints.is_empty()) {
		return ints[row];
	}
	if (!reals.is_empty()) {
		return reals[row];
	}
	if (!vectors.is_empty()) {
		return vectors[row];
	}
	return Variant();
}

SlimeECS::ComponentID SlimeECS::component(const Variant &name) const {
	if (name.get_type() != Variant::STRING && name.get_type() != Variant::STRING_NAME) {
		return -1;
	}
	const ComponentID *id = component_ids.getptr(StringName(name));
	return id ? *id : -1;
}

SlimeECS::FieldID SlimeECS::field(const Variant &name) const {
	if (name.get_type() != Variant::STRING && name.get_type() != Variant::STRING_NAME) {
		return -1;
	}
	const FieldID *id = fields.getptr(StringName(name));
	return id ? *id : -1;
}

SlimeECS::Mask SlimeECS::signature(const Array &names) const {
	Mask mask = 0;
	for (const Variant &name : names) {
		const ComponentID id = component(name);
		if (id < 0) {
			return INVALID;
		}
		mask |= bit(id);
	}
	return mask;
}

bool SlimeECS::valid_mask(Mask mask) const {
	if (mask & INVALID) {
		return false;
	}
	for (ComponentID i = 0; i < int(definitions.size()); ++i) {
		if ((mask & bit(i)) && (definitions[i].dependencies & ~mask)) {
			return false;
		}
	}
	return true;
}

bool SlimeECS::configure(int capacity) {
	if (!layouts.empty() || capacity < 1 || capacity > 4096) {
		return false;
	}
	block_size = capacity;
	return true;
}

bool SlimeECS::has_component(int64_t id, const StringName &name) const {
	const ComponentID type = component(name);
	return type >= 0 && alive(id) && (layouts[slots[uint32_t(id)].group].mask & bit(type));
}

bool SlimeECS::publish(const StringName &name, int version, Mask needs, bool grouped, const std::vector<Field> &payload) {
	if (name == StringName() || component_ids.has(name) || fields.has(name) || definitions.size() >= LIMIT ||
			needs == INVALID || version < 0 || payload.size() > size_t(INT_MAX) - schema.size()) {
		return false;
	}
	const ComponentID id = int(definitions.size());
	component_ids.insert(name, id);
	definitions.push_back({ name, needs, version, int(schema.size()), int(payload.size()), grouped });
	for (const Field &f : payload) {
		fields.insert(f.name, int(schema.size()));
		schema.push_back(f);
	}
	// A broad swan writer compiled before the school types existed must
	// still reject a fish attached to either newly declared component.
	if (!resolve_on_step && (name == SNAME("KoiSchoolMember") || name == SNAME("KoiBehavior"))) {
		for (KeyValue<int64_t, Query> &entry : queries) {
			entry.value.lake.exclude |= bit(id);
		}
	}
	// Registration is legal after spawning. Old layouts keep their column
	// indices and report absence for every newly registered field.
	for (Archetype &a : layouts) {
		a.index.resize(schema.size(), -1);
	}
	return true;
}

bool SlimeECS::define(const StringName &name, const Variant &initial, int version, const Array &dependencies, bool reference) {
	if (reference && (initial.get_type() != Variant::INT || int64_t(initial) != 0)) {
		return false;
	}
	if (initial.get_type() == Variant::NIL) {
		return publish(name, version, signature(dependencies), false, {});
	}
	return valid_default(initial) && publish(name, version, signature(dependencies), false,
			{ { name, initial, int(definitions.size()), reference } });
}

bool SlimeECS::define_group(const StringName &name, const Dictionary &defaults, int version, const Array &dependencies) {
	// Grouped data is transient. Persistent multi-field versions need their
	// own migration contract before any such declaration can be published.
	if (version != 0 || defaults.is_empty() || !String(name).is_valid_identifier()) {
		return false;
	}
	const Mask needs = signature(dependencies);
	if (needs == INVALID || definitions.size() >= LIMIT) {
		return false;
	}
	std::vector<Field> payload;
	payload.reserve(defaults.size());
	HashSet<StringName> seen;
	for (const KeyValue<Variant, Variant> &entry : defaults) {
		if ((entry.key.get_type() != Variant::STRING && entry.key.get_type() != Variant::STRING_NAME) ||
				!valid_default(entry.value) || !String(entry.key).is_valid_identifier()) {
			return false;
		}
		const StringName qualified(String(name) + "." + String(entry.key));
		if (fields.has(qualified) || component_ids.has(qualified) || seen.has(qualified)) {
			return false;
		}
		seen.insert(qualified);
		payload.push_back({ qualified, entry.value, int(definitions.size()), false });
	}
	return publish(name, version, needs, true, payload);
}

bool SlimeECS::accepts(int col, const Variant &v) const {
	if (col < 0 || schema[col].initial.get_type() != v.get_type()) {
		return false;
	}
	if (schema[col].reference) {
		return int64_t(v) == 0 || alive(int64_t(v));
	}
	return (v.get_type() != Variant::FLOAT || Math::is_finite(double(v))) &&
			(v.get_type() != Variant::VECTOR3 || Vector3(v).is_finite());
}

SlimeECS::Mask SlimeECS::validate(const Dictionary &values) const {
	Mask mask = 0;
	for (const KeyValue<Variant, Variant> &entry : values) {
		const FieldID col = field(entry.key);
		if (col >= 0) {
			if (!accepts(col, entry.value)) {
				return INVALID;
			}
			mask |= owner_bit(col);
		} else {
			// A tag or an explicit request for every default in a group.
			const ComponentID type = component(entry.key);
			if (type < 0 || entry.value.get_type() != Variant::NIL ||
					(definitions[type].count && !definitions[type].grouped)) {
				return INVALID;
			}
			mask |= bit(type);
		}
	}
	return mask;
}

bool SlimeECS::Query::matches(Mask mask) const {
	return (mask & all) == all && (!any || (mask & any)) && !(mask & none);
}

int SlimeECS::layout(Mask mask) {
	const int *found = groups.getptr(mask);
	if (found) {
		return *found;
	}
	int index = int(layouts.size());
	groups.insert(mask, index);
	layouts.emplace_back();
	Archetype &group = layouts.back();
	group.mask = mask;
	group.index.resize(schema.size(), -1);
	for (FieldID i = 0; i < int(schema.size()); ++i) {
		if (mask & owner_bit(i)) {
			group.index[i] = int(group.fields.size());
			group.fields.push_back(i);
		}
	}
	for (KeyValue<int64_t, Query> &pair : queries) {
		if (pair.value.matches(mask)) {
			pair.value.groups.push_back(index);
		}
	}
	return index;
}

int SlimeECS::append(int group, int64_t id) {
	Archetype &a = layouts[group];
	int row = a.count++;
	if (row % block_size == 0) {
		a.blocks.emplace_back();
		Chunk &chunk = a.blocks.back();
		chunk.ids.resize(block_size);
		chunk.columns.resize(a.fields.size());
		for (int col : a.fields) {
			chunk.columns[a.index[col]].allocate(schema[col].initial.get_type(), block_size);
		}
	}
	a.blocks.back().ids.set(row % block_size, id);
	return row;
}

void SlimeECS::erase_row(int group, int row) {
	Archetype &a = layouts[group];
	int last = --a.count;
	if (last != row) {
		Chunk &dst = a.blocks[row / block_size];
		const Chunk &src = a.blocks.back();
		int64_t moved = src.ids[last % block_size];
		dst.ids.set(row % block_size, moved);
		slots[uint32_t(moved)].row = row;
		for (size_t i = 0; i < src.columns.size(); i++) {
			dst.columns[i].set(row % block_size, src.columns[i].get(last % block_size));
		}
	}
	if (last % block_size == 0) {
		a.blocks.pop_back();
	} else {
		for (Column &col : a.blocks.back().columns) {
			col.invalidate_schedule();
		}
	}
}

Variant SlimeECS::value(const Slot &s, int col) const {
	const Archetype &a = layouts[s.group];
	return a.blocks[s.row / block_size].columns[a.index[col]].get(s.row % block_size);
}

void SlimeECS::assign(const Slot &s, int col, const Variant &v) {
	Archetype &a = layouts[s.group];
	a.blocks[s.row / block_size].columns[a.index[col]].set(s.row % block_size, v);
}

int64_t SlimeECS::allocate_slot(int group, const String &key) {
	uint64_t generation = next_generation.fetch_add(1, std::memory_order_relaxed);
	if (generation > INT32_MAX || (unused.empty() && slots.size() >= INT32_MAX)) {
		return 0;
	}
	uint32_t index;
	if (unused.empty()) {
		index = uint32_t(slots.size());
		slots.emplace_back();
	} else {
		index = unused.back();
		unused.pop_back();
	}
	Slot &s = slots[index];
	s.id = int64_t((generation << 32) | index);
	s.group = group;
	s.row = append(group, s.id);
	s.key = key;
	if (!key.is_empty()) {
		keys.insert(key, s.id);
	}
	return s.id;
}

int64_t SlimeECS::create(int group, const Dictionary &values, const String &key) {
	const int64_t id = allocate_slot(group, key);
	if (!id) {
		return 0;
	}
	Slot &s = slots[uint32_t(id)];
	for (int col : layouts[group].fields) {
		const Variant *input = values.getptr(schema[col].name);
		assign(s, col, input ? *input : schema[col].initial);
	}
	return s.id;
}

bool SlimeECS::configure_actors(int64_t query, double near_sq, double far_sq, const Dictionary &profile) {
	const Query *q = queries.getptr(query);
	if (!q || !Math::is_finite(near_sq) || !Math::is_finite(far_sq) || near_sq < 0 || far_sq < near_sq) {
		return false;
	}
	ActorSchedule next;
	next.query = query;
	next.agent = q->agent;
	next.host = query_field(*q, SNAME("view"), Variant::INT);
	next.notifier = query_field(*q, SNAME("scheduled"), Variant::INT);
	next.phase = query_field(*q, SNAME("actor_phase"), Variant::INT);
	if (next.agent < 0 || next.host < 0 || next.notifier < 0 || next.phase < 0) {
		return false;
	}
	const Mask mask = bit(next.agent) | owner_bit(next.host) | owner_bit(next.notifier) | owner_bit(next.phase);
	if (!q->matches(mask) || !valid_mask(mask)) {
		return false;
	}
	next.mask = mask;
	next.near_sq = near_sq;
	next.far_sq = far_sq;
	auto read_rates = [&](const StringName &key, std::array<int, 5> &rates) {
		const Variant *v = profile.getptr(key);
		if (!v || v->get_type() != Variant::ARRAY) {
			return false;
		}
		const Array values = *v;
		if (values.size() != int(rates.size())) {
			return false;
		}
		for (int i = 0; i < values.size(); ++i) {
			if (values[i].get_type() != Variant::INT || int64_t(values[i]) < 0 || int64_t(values[i]) > 60) {
				return false;
			}
			rates[i] = values[i];
		}
		return true;
	};
	if (!read_rates(SNAME("routine"), next.routine) || !read_rates(SNAME("pose"), next.pose)) {
		return false;
	}
	actors = next;
	return true;
}

int64_t SlimeECS::spawn_actor(int64_t query, Node3D *notifier, int phase, int64_t previous) {
	if (!actors.query || !query || !Object::cast_to<VisibleOnScreenNotifier3D>(notifier) ||
			!notifier->is_inside_tree() || !notifier->get_parent() || phase < 0 || phase >= 60) {
		return 0;
	}
	Mask mask = actors.mask;
	const Query *clocks = nullptr;
	if (query != actors.query) {
		clocks = queries.getptr(query);
		if (!clocks || clocks->delivered < 0 || clocks->elapsed < 0 || (clocks->all & mask) != mask) {
			return 0;
		}
		mask |= owner_bit(clocks->delivered) | owner_bit(clocks->elapsed);
		if (!clocks->matches(mask) || !valid_mask(mask)) {
			return 0;
		}
	}
	const int64_t id = allocate_slot(layout(mask), String());
	if (id) {
		const Slot &s = slots[uint32_t(id)];
		assign(s, actors.host, int64_t(notifier->get_parent()->get_instance_id()));
		assign(s, actors.notifier, int64_t(notifier->get_instance_id()));
		assign(s, actors.phase, phase);
		if (clocks) {
			assign(s, clocks->delivered, previous);
			assign(s, clocks->elapsed, 0.0);
		}
	}
	return id;
}

int64_t SlimeECS::spawn(const Dictionary &values, const String &key) {
	Mask mask = validate(values);
	if (!valid_mask(mask) || (!key.is_empty() && keys.has(key))) {
		return 0;
	}
	return create(layout(mask), values, key);
}

PackedInt64Array SlimeECS::spawn_many(int count, const Dictionary &values) {
	PackedInt64Array ids;
	Mask mask = validate(values);
	if (count <= 0 || !valid_mask(mask) || count > INT32_MAX - int(slots.size() - unused.size())) {
		return ids;
	}
	int group = layout(mask);
	ids.resize(count);
	int64_t *out = ids.ptrw();
	for (int i = 0; i < count; i++) {
		out[i] = create(group, values, String());
		if (!out[i]) {
			while (i > 0) {
				destroy(out[--i]);
			}
			return PackedInt64Array();
		}
	}
	return ids;
}

// Never cache a partial answer across an encounter callback.
bool SlimeECS::all_asleep(int64_t query, int64_t region, const PackedInt64Array &members, const Array &owners,
		Vector3 center, double far_sq) const {
	const Query *q = queries.getptr(query);
	if (!q || !region || owners.is_empty() || members.size() != owners.size() || !(far_sq >= 0)) {
		return false;
	}
	const int group = q->region, host = q->view, probe = q->probe;
	if (group < 0 || host < 0 || probe < 0 || q->agent < 0) {
		return false;
	}
	for (int i = 0; i < owners.size(); ++i) {
		const int64_t id = members[i];
		if (!alive(id)) {
			return false;
		}
		const Slot &slot = slots[uint32_t(id)];
		const Archetype &a = layouts[slot.group];
		if (!q->matches(a.mask)) {
			return false;
		}
		const Chunk &chunk = a.blocks[slot.row / block_size];
		const int row = slot.row % block_size;
		Node3D *owner = Object::cast_to<Node3D>(owners[i].get_validated_object());
		if (!owner || owner->is_visible() || owner->is_queued_for_deletion() || !owner->is_inside_tree() ||
				!owner->get_parent() || int64_t(owner->get_parent()->get_instance_id()) != region ||
				chunk.columns[a.index[group]].ints[row] != region ||
				int64_t(owner->get_instance_id()) != chunk.columns[a.index[host]].ints[row]) {
			return false;
		}
		const ObjectID point_id(uint64_t(chunk.columns[a.index[probe]].ints[row]));
		Node3D *point = Object::cast_to<Node3D>(ObjectDB::get_instance(point_id));
		if (!point || point->is_queued_for_deletion() || (point != owner && point->get_parent() != owner)) {
			return false;
		}
		// Match the distance used by each owner on the step that wakes it.
		// Forest senses in world space. Wetland reads the encounter's child position.
		const Vector3 position = point == owner ? point->get_global_position() : point->get_position();
		if (!(position.distance_squared_to(center) > far_sq)) {
			return false;
		}
	}
	return true;
}

bool SlimeECS::alive(int64_t id) const {
	return id > 0 && uint32_t(id) < slots.size() && slots[uint32_t(id)].id == id;
}

bool SlimeECS::destroy(int64_t id) {
	if (!alive(id)) {
		return false;
	}
	Slot &s = slots[uint32_t(id)];
	erase_row(s.group, s.row);
	if (!s.key.is_empty()) {
		keys.erase(s.key);
	}
	s = Slot();
	unused.push_back(uint32_t(id));
	return true;
}

int SlimeECS::destroy_many(const PackedInt64Array &ids) {
	int removed = 0;
	for (int64_t id : ids) {
		removed += destroy(id);
	}
	return removed;
}

int64_t SlimeECS::resolve_key(const String &key) const {
	const int64_t *id = keys.getptr(key);
	return id ? *id : 0;
}

int SlimeECS::retire_animals(int64_t region, const PackedInt64Array &members) {
	const int *owner = fields.getptr(SNAME("region"));
	const ComponentID *agent = component_ids.getptr(SNAME("agent"));
	if (!region || !owner || !agent || schema[*owner].initial.get_type() != Variant::INT ||
			schema[*owner].reference || definitions[*agent].count) {
		return 0;
	}
	int removed = 0;
	for (int64_t id : members) {
		if (!alive(id)) {
			continue;
		}
		// A previous removal can move the next row. A transferred row belongs to its new owner.
		const Slot &slot = slots[uint32_t(id)];
		const Archetype &a = layouts[slot.group];
		if (a.index[*owner] >= 0 && (a.mask & bit(*agent)) &&
				a.blocks[slot.row / block_size].columns[a.index[*owner]].ints[slot.row % block_size] == region) {
			removed += destroy(id);
		}
	}
	return removed;
}

bool SlimeECS::owns_view(int64_t id, int64_t region, Node3D *view, Object *binding) const {
	if (!view || !binding || view->is_queued_for_deletion() || !view->get_parent() ||
			int64_t(view->get_parent()->get_instance_id()) != region || !alive(id) ||
			!view->has_meta(SNAME("_world_object")) || (Object *)view->get_meta(SNAME("_world_object")) != binding) {
		return false;
	}
	const Slot &s = slots[uint32_t(id)];
	const Archetype &a = layouts[s.group];
	const int *owner = fields.getptr(SNAME("region"));
	const int *node = fields.getptr(SNAME("view"));
	if (!owner || !node || a.index[*owner] < 0 || a.index[*node] < 0 ||
			schema[*owner].initial.get_type() != Variant::INT || schema[*node].initial.get_type() != Variant::INT) {
		return false;
	}
	const Chunk &chunk = a.blocks[s.row / block_size];
	const int row = s.row % block_size;
	return chunk.columns[a.index[*owner]].ints[row] == region &&
			chunk.columns[a.index[*node]].ints[row] == int64_t(view->get_instance_id());
}

bool SlimeECS::permitted(const Slot &slot, int64_t query, FieldID id, Query::Access access) const {
	const Archetype &a = layouts[slot.group];
	if (id < 0 || a.index[id] < 0) {
		return false;
	}
	// Legacy direct access belongs to the individual owner. Processors and
	// scoped callers must also match the current layout and the exact field.
	if (query == -1) {
		return true;
	}
	const Query *q = queries.getptr(query);
	return q && q->allows(id, access) && q->matches(a.mask);
}

Variant SlimeECS::read(int64_t id, const StringName &name, int64_t query) const {
	const FieldID col = field(name);
	if (col < 0 || !alive(id)) {
		return Variant();
	}
	const Slot &s = slots[uint32_t(id)];
	return permitted(s, query, col, Query::READ) ? value(s, col) : Variant();
}

bool SlimeECS::write(int64_t id, const StringName &name, const Variant &v, int64_t query) {
	const FieldID col = field(name);
	if (!alive(id)) {
		return false;
	}
	const Slot &s = slots[uint32_t(id)];
	if (col < 0) {
		const ComponentID tag = component(name);
		return query == -1 && tag >= 0 && !definitions[tag].count && v.get_type() == Variant::NIL &&
				(layouts[s.group].mask & bit(tag));
	}
	if (!accepts(col, v) || !permitted(s, query, col, Query::WRITE)) {
		return false;
	}
	assign(s, col, v);
	return true;
}

// The region resolves visibility and ownership immediately before each order.
// An earlier settlement can replace a later order in the same callback.
int SlimeECS::step_order(int64_t query, int64_t region, int64_t id, double delta) {
	const Query *q = queries.getptr(query);
	if (!q || !region || !alive(id) || !Math::is_finite(delta) || delta < 0) {
		return -1;
	}
	const int owner = q->region, left = q->order_left, elapsed = q->order_elapsed;
	const Slot &s = slots[uint32_t(id)];
	Archetype &a = layouts[s.group];
	if (owner < 0 || left < 0 || elapsed < 0 || !q->matches(a.mask)) {
		return -1;
	}
	Chunk &chunk = a.blocks[s.row / block_size];
	const int row = s.row % block_size;
	Column &remaining = chunk.columns[a.index[left]];
	Column &worked = chunk.columns[a.index[elapsed]];
	const double total = worked.reals[row] + delta;
	if (chunk.columns[a.index[owner]].ints[row] != region || remaining.reals[row] <= 0 || !Math::is_finite(total)) {
		return -1;
	}
	const double next = MAX(0.0, remaining.reals[row] - delta);
	remaining.set(row, next);
	worked.set(row, total);
	return next == 0.0 ? 1 : 0;
}

bool SlimeECS::change(int64_t id, const Dictionary &add, const Array &remove) {
	if (!alive(id)) {
		return false;
	}
	Slot &s = slots[uint32_t(id)];
	Mask old = layouts[s.group].mask;
	Mask plus = validate(add);
	Mask minus = signature(remove);
	Mask mask = (old & ~minus) | plus;
	if ((minus & ~old) || (plus & old) || !valid_mask(mask)) {
		return false;
	}
	if (mask == old) {
		return true;
	}
	Slot dest = s;
	dest.group = layout(mask);
	dest.row = append(dest.group, id);
	for (int col : layouts[dest.group].fields) {
		if (old & owner_bit(col)) {
			assign(dest, col, value(s, col));
		} else {
			const Variant *input = add.getptr(schema[col].name);
			assign(dest, col, input ? *input : schema[col].initial);
		}
	}
	erase_row(s.group, s.row);
	s = dest;
	return true;
}

bool SlimeECS::defer_change(int64_t id, const Dictionary &add, const Array &remove) {
	if (!alive(id) || validate(add) == INVALID || signature(remove) == INVALID) {
		return false;
	}
	commands.push_back({ id, false, add.duplicate(), remove.duplicate() });
	return true;
}

bool SlimeECS::defer_destroy(int64_t id) {
	if (!alive(id)) {
		return false;
	}
	commands.push_back({ id, true, Dictionary(), Array() });
	return true;
}

int SlimeECS::flush_changes() {
	int applied = 0;
	for (const Command &c : commands) {
		applied += c.destroy ? destroy(c.id) : change(c.id, c.add, c.remove);
	}
	commands.clear();
	return applied;
}

// A component term selects membership only. A named field also grants
// access to that field, never to its siblings. The shortest permission
// vector is canonical even if more schema is registered after compilation.
SlimeECS::Mask SlimeECS::terms(Query &q, const Array &names, uint8_t access) const {
	Mask mask = 0;
	for (const Variant &name : names) {
		const FieldID col = field(name);
		if (col >= 0) {
			mask |= owner_bit(col);
			if (access) {
				if (size_t(col) >= q.access.size()) {
					q.access.resize(col + 1, 0);
				}
				q.access[col] |= access;
			}
		} else {
			const ComponentID type = component(name);
			if (type < 0) {
				return INVALID;
			}
			mask |= bit(type);
		}
	}
	return mask;
}

int64_t SlimeECS::compile_query(const Array &all, const Array &any, const Array &none, const Array &optional, const Array &writes, int filter) {
	if (filter < -1 || filter > (FRAGMENT | ROW_MASK)) {
		return 0;
	}
	Query q{};
	q.filter = filter;
	q.all = terms(q, all, Query::READ | Query::REQUIRED);
	q.any = terms(q, any, Query::READ);
	q.none = terms(q, none, 0);
	q.optional = terms(q, optional, Query::READ);
	if (((q.all | q.any | q.none | q.optional) & INVALID) ||
			(q.all & q.none) || (q.any && !(q.any & ~q.none))) {
		return 0;
	}
	for (const Variant &name : writes) {
		const FieldID col = field(name);
		if (!q.allows(col, Query::REQUIRED)) {
			return 0;
		}
		q.access[col] |= Query::WRITE;
	}
	for (const KeyValue<int64_t, Query> &pair : queries) {
		const Query &cached = pair.value;
		if (q.filter == cached.filter && q.all == cached.all && q.any == cached.any && q.none == cached.none &&
				q.optional == cached.optional && q.access == cached.access) {
			return pair.key;
		}
	}
	for (int i = 0; i < int(layouts.size()); i++) {
		if (q.matches(layouts[i].mask)) {
			q.groups.push_back(i);
		}
	}
	// Only resolve fixed processor inputs on a cache miss. A write is always a required field.
	const ComponentID agent = component(SNAME("agent"));
	if (agent >= 0 && !definitions[agent].count && (q.all & bit(agent))) {
		q.agent = agent;
	}
	q.view = query_field(q, SNAME("view"), Variant::INT);
	q.region = query_field(q, SNAME("region"), Variant::INT);
	if (q.region >= 0) {
		if (!resolve_on_step) {
			q.lake = resolve_lake(q, LakeUse::ALL);
		}
		q.tree_position = query_field(q, SNAME("tree_position"), Variant::VECTOR3);
		q.tree_order = query_field(q, SNAME("tree_order"), Variant::INT);
		q.regrow = query_field(q, SNAME("regrow"), Variant::FLOAT, true);
		q.tree_shake = query_field(q, SNAME("tree_shake"), Variant::FLOAT, true);
	}
	q.probe = query_field(q, SNAME("probe"), Variant::INT);
	q.decision = query_field(q, SNAME("decision_tick"), Variant::INT);
	q.delivered = query_field(q, SNAME("decision_tick"), Variant::INT, true);
	q.elapsed = query_field(q, SNAME("pose_elapsed"), Variant::FLOAT, true);
	q.order_left = query_field(q, SNAME("order_left"), Variant::FLOAT, true);
	q.order_elapsed = query_field(q, SNAME("order_elapsed"), Variant::FLOAT, true);
	q.flight = query_field(q, SNAME("flight_time"), Variant::FLOAT, true);
	int64_t token = next_query.fetch_add(1, std::memory_order_relaxed);
	queries.insert(token, q);
	return token;
}

SlimeECS::FieldID SlimeECS::query_field(const Query &query, const StringName &name, Variant::Type type, bool write) const {
	const int *col = fields.getptr(name);
	if (!col || schema[*col].initial.get_type() != type || schema[*col].reference ||
			!query.allows(*col, write ? Query::WRITE : Query::REQUIRED)) {
		return -1;
	}
	return *col;
}

int SlimeECS::count(int64_t query) const {
	const Query *q = queries.getptr(query);
	if (!q) {
		return -1;
	}
	int total = 0;
	for (int group : q->groups) {
		total += layouts[group].count;
	}
	return total;
}

PackedInt64Array SlimeECS::select(int64_t query) const {
	PackedInt64Array ids;
	const Query *q = queries.getptr(query);
	if (!q) {
		return ids;
	}
	ids.resize(count(query));
	int64_t *out = ids.ptrw();
	for (int i : q->groups) {
		const Archetype &a = layouts[i];
		int left = a.count;
		for (const Chunk &chunk : a.blocks) {
			int n = MIN(left, block_size);
			memcpy(out, chunk.ids.ptr(), n * sizeof(int64_t));
			out += n;
			left -= n;
		}
	}
	return ids;
}

// A returned block never aliases a writable native view. Missing optional columns
// are absent, tags are present with a nil value. Only live rows leave the store.
Array SlimeECS::project(int64_t query) const {
	Array batches;
	const Query *q = queries.getptr(query);
	if (!q) {
		return batches;
	}
	for (int i : q->groups) {
		const Archetype &a = layouts[i];
		int left = a.count;
		for (const Chunk &chunk : a.blocks) {
			int n = MIN(left, block_size);
			Dictionary batch;
			batch["ids"] = chunk.ids.slice(0, n);
			Dictionary columns;
			const Mask selected = a.mask & (q->all | q->any | q->optional);
			for (ComponentID id = 0; id < int(definitions.size()); ++id) {
				if (!definitions[id].count && (selected & bit(id))) {
					columns[definitions[id].name] = Variant();
				}
			}
			for (FieldID col : a.fields) {
				if (!q->allows(col, Query::READ)) {
					continue;
				}
				const Column &src = chunk.columns[a.index[col]];
				const StringName &name = schema[col].name;
				switch (schema[col].initial.get_type()) {
					case Variant::INT: columns[name] = src.ints.slice(0, n); break;
					case Variant::FLOAT: columns[name] = src.reals.slice(0, n); break;
					case Variant::VECTOR3: columns[name] = src.vectors.slice(0, n); break;
					default: columns[name] = Variant(); break;
				}
			}
			batch["columns"] = columns;
			batches.push_back(batch);
			left -= n;
		}
	}
	return batches;
}

bool SlimeECS::write_many(const PackedInt64Array &ids, const StringName &name, const Variant &values, int64_t query) {
	const FieldID col = field(name);
	const Query *q = query == -1 ? nullptr : queries.getptr(query);
	if (col < 0 || (query != -1 && (!q || !q->allows(col, Query::WRITE)))) {
		return false;
	}
	PackedInt64Array ints;
	PackedFloat64Array reals;
	PackedVector3Array vectors;
	Variant::Type type = schema[col].initial.get_type();
	if (type == Variant::INT && values.get_type() == Variant::PACKED_INT64_ARRAY) {
		ints = values;
	} else if (type == Variant::FLOAT && values.get_type() == Variant::PACKED_FLOAT64_ARRAY) {
		reals = values;
	} else if (type == Variant::VECTOR3 && values.get_type() == Variant::PACKED_VECTOR3_ARRAY) {
		vectors = values;
	} else {
		return false;
	}
	if (ids.size() != ints.size() + reals.size() + vectors.size()) {
		return false;
	}
	for (int i = 0; i < ids.size(); i++) {
		if (!alive(ids[i])) {
			return false;
		}
		const Archetype &a = layouts[slots[uint32_t(ids[i])].group];
		if (a.index[col] < 0 || (q && !q->matches(a.mask)) ||
				(type == Variant::VECTOR3 && !vectors[i].is_finite()) ||
				(type == Variant::FLOAT && !Math::is_finite(reals[i])) ||
				(schema[col].reference && ints[i] && !alive(ints[i]))) {
			return false;
		}
	}
	for (int i = 0; i < ids.size(); i++) {
		const Slot &s = slots[uint32_t(ids[i])];
		Archetype &a = layouts[s.group];
		Column &dst = a.blocks[s.row / block_size].columns[a.index[col]];
		int row = s.row % block_size;
		switch (type) {
			case Variant::INT:
				dst.invalidate_schedule();
				dst.ints.set(row, ints[i]);
				break;
			case Variant::FLOAT:
				dst.invalidate_schedule();
				dst.reals.set(row, reals[i]);
				break;
			case Variant::VECTOR3: dst.set_vector(row, vectors[i]); break;
			default: break;
		}
	}
	return true;
}

int SlimeECS::integrate(int64_t query, const StringName &pos, const StringName &vel, double dt) {
	const Query *q = queries.getptr(query);
	int p = field(pos);
	int v = field(vel);
	if (!q || !Math::is_finite(dt) || dt < 0 || p < 0 || v < 0 || p == v ||
			!q->allows(p, Query::WRITE) || !q->allows(v, Query::REQUIRED) ||
			schema[p].initial.get_type() != Variant::VECTOR3 || schema[v].initial.get_type() != Variant::VECTOR3) {
		return -1;
	}
	// Preflight all chunks. A late overflow must not partially advance the world.
	const real_t step = real_t(dt);
	if (!Math::is_finite(step)) {
		return -1;
	}
	// Round each bound outwards. Widening a bound is safe even if a later
	// chunk fails; no actual positions are committed until all chunks pass.
	constexpr real_t infinity = std::numeric_limits<real_t>::infinity();
	for (int i : q->groups) {
		Archetype &a = layouts[i];
		int left = a.count;
		for (Chunk &chunk : a.blocks) {
			Column &dst = chunk.columns[a.index[p]];
			const Column &src = chunk.columns[a.index[v]];
			real_t travel = std::nextafter(src.magnitude * step, infinity);
			real_t bound = std::nextafter(dst.magnitude + travel, infinity);
			int n = MIN(left, block_size);
			if (Math::is_finite(bound)) {
				dst.magnitude = bound;
			} else {
				// Magnitudes may come from different rows, or opposite signs.
				// Only reject if a real result overflows.
				const Vector3 *positions = dst.vectors.ptr();
				const Vector3 *velocity = src.vectors.ptr();
				Vector3 peak;
				for (int j = 0; j < n; j++) {
					peak = peak.max((positions[j] + velocity[j] * step).abs());
				}
				if (!peak.is_finite()) {
					return -1;
				}
				dst.magnitude = MAX(dst.magnitude, MAX(peak.x, MAX(peak.y, peak.z)));
			}
			left -= n;
		}
	}
	int total = 0;
	for (int i : q->groups) {
		Archetype &a = layouts[i];
		int left = a.count;
		total += left;
		for (Chunk &chunk : a.blocks) {
			chunk.columns[a.index[p]].invalidate_schedule();
			Vector3 *positions = chunk.columns[a.index[p]].vectors.ptrw();
			const Vector3 *velocity = chunk.columns[a.index[v]].vectors.ptr();
			int n = MIN(left, block_size);
			for (int j = 0; j < n; j++) {
				positions[j] += velocity[j] * step;
			}
			left -= n;
		}
	}
	return total;
}

// Only transitions to zero cross the script boundary. A zero clock stays silent.
PackedInt64Array SlimeECS::countdown(int64_t query, const StringName &timer, double dt, const StringName &filter, int64_t match) {
	PackedInt64Array due;
	const Query *q = begin_filter(query);
	int col = field(timer);
	int by = field(filter);
	if (filter != StringName() && (!q || by < 0 || !q->allows(by, Query::REQUIRED) || schema[by].initial.get_type() != Variant::INT)) {
		return due;
	}
	if (!q || col < 0 || !Math::is_finite(dt) || dt <= 0 || !q->allows(col, Query::WRITE) ||
			schema[col].initial.get_type() != Variant::FLOAT) {
		return due;
	}
	for (int i : q->groups) {
		Archetype &a = layouts[i];
		int left = a.count;
		for (Chunk &chunk : a.blocks) {
			const int64_t *owners = by < 0 ? nullptr : chunk.columns[a.index[by]].ints.ptr();
			int n = MIN(left, block_size);
			advance_timer(chunk.columns[a.index[col]], n, dt, owners, match, [&](int j) { due.push_back(chunk.ids[j]); });
			left -= n;
		}
	}
	return due;
}

Dictionary SlimeECS::stats() const {
	int64_t blocks = 0;
	int64_t bytes = 0;
	for (const Archetype &a : layouts) {
		blocks += a.blocks.size();
		int64_t stride = sizeof(int64_t);
		for (int col : a.fields) {
			switch (schema[col].initial.get_type()) {
				case Variant::VECTOR3: stride += sizeof(Vector3); break;
				case Variant::FLOAT: stride += sizeof(double); break;
				case Variant::INT: stride += sizeof(int64_t); break;
				default: break;
			}
		}
		bytes += int64_t(a.blocks.size()) * block_size * stride;
	}
	Dictionary result;
	result["components"] = int(definitions.size());
	result["fields"] = int(schema.size());
	result["entities"] = int64_t(slots.size() - unused.size());
	result["archetypes"] = int(layouts.size());
	result["queries"] = queries.size();
	result["lake_plan_bytes"] = int64_t(queries.size() * sizeof(LakePlan));
	if (lake_lookups >= 0) {
		result["lake_lookups"] = lake_lookups;
	}
	result["chunks"] = blocks;
	result["capacity"] = block_size;
	result["column_bytes"] = bytes;
	result["slot_bytes"] = int64_t(slots.capacity() * sizeof(Slot) + unused.capacity() * sizeof(uint32_t));
	return result;
}

// Variant snapshots retain typed vectors and 64-bit integers. No object deserialization.
Dictionary SlimeECS::snapshot(int64_t query) const {
	const Query *filter = query == -1 ? nullptr : queries.getptr(query);
	if (query != -1 && !filter) {
		return Dictionary();
	}
	Dictionary versions;
	Array rows;
	for (const Slot &s : slots) {
		if (s.key.is_empty() || (filter && !filter->matches(layouts[s.group].mask))) {
			continue;
		}
		Array types;
		Dictionary values;
		const Mask mask = layouts[s.group].mask;
		for (ComponentID id = 0; id < int(definitions.size()); ++id) {
			if (!(mask & bit(id))) {
				continue;
			}
			const Component &type = definitions[id];
			String name = type.name;
			types.push_back(name);
			versions[name] = type.version;
			if (!type.version) {
				continue;
			}
			// The version-1 wire format contains only legacy scalar values
			// and nil tags. A transient group records membership once.
			Variant v = type.count ? value(s, type.first) : Variant();
			if (type.count && schema[type.first].reference) {
				int64_t target = v;
				if (target && (!alive(target) || slots[uint32_t(target)].key.is_empty() ||
						(filter && !filter->matches(layouts[slots[uint32_t(target)].group].mask)))) {
					return Dictionary();
				}
				v = target ? slots[uint32_t(target)].key : String();
			}
			values[name] = v;
		}
		Dictionary row;
		row["key"] = s.key;
		row["types"] = types;
		row["values"] = values;
		rows.push_back(row);
	}
	Dictionary data;
	data["format"] = 1;
	data["versions"] = versions;
	data["rows"] = rows;
	return data;
}

bool SlimeECS::load_rows(const Dictionary &data) {
	if (data.get("format", Variant()).get_type() != Variant::INT || int64_t(data.get("format", 0)) != 1 ||
			data.get("versions", Variant()).get_type() != Variant::DICTIONARY || data.get("rows", Variant()).get_type() != Variant::ARRAY) {
		return false;
	}
	const Dictionary versions = data["versions"];
	const Array rows = data["rows"];
	for (const Variant &name : versions.keys()) {
		const ComponentID id = component(name);
		if (id < 0 || versions[name].get_type() != Variant::INT || int64_t(versions[name]) != definitions[id].version) {
			return false;
		}
	}
	for (int i = 0; i < rows.size(); i++) {
		if (rows[i].get_type() != Variant::DICTIONARY) {
			return false;
		}
		const Dictionary row = rows[i];
		if (row.get("key", Variant()).get_type() != Variant::STRING || String(row["key"]).is_empty() ||
				row.get("types", Variant()).get_type() != Variant::ARRAY || row.get("values", Variant()).get_type() != Variant::DICTIONARY) {
			return false;
		}
		const Array types = row["types"];
		const Dictionary values = row["values"];
		Dictionary initial;
		int expected = 0;
		for (int j = 0; j < types.size(); j++) {
			const Variant name = types[j];
			const ComponentID id = component(name);
			if (id < 0 || !versions.has(name) || initial.has(name)) {
				return false;
			}
			const Component &type = definitions[id];
			const Field *scalar = type.count && !type.grouped ? &schema[type.first] : nullptr;
			initial[name] = scalar ? scalar->initial : Variant();
			if (type.version) {
				expected++;
				if (!values.has(name)) {
					return false;
				}
				if (scalar && scalar->reference) {
					if (values[name].get_type() != Variant::STRING) {
						return false;
					}
				} else {
					initial[name] = values[name];
				}
			}
		}
		if (expected != values.size() || !spawn(initial, row["key"])) {
			return false;
		}
	}
	for (int i = 0; i < rows.size(); i++) {
		const Dictionary row = rows[i];
		const Dictionary values = row["values"];
		for (int col : layouts[slots[i].group].fields) {
			const Field &type = schema[col];
			if (type.reference && definitions[type.owner].version) {
				String target = values[type.name];
				int64_t id = resolve_key(target);
				if (!target.is_empty() && !id) {
					return false;
				}
				assign(slots[i], col, id);
			}
		}
	}
	return true;
}

bool SlimeECS::restore(const Dictionary &data) {
	if (!commands.empty()) {
		return false;
	}
	Ref<SlimeECS> staging;
	staging.instantiate();
	staging->block_size = block_size;
	staging->definitions = definitions;
	staging->component_ids = component_ids;
	staging->schema = schema;
	staging->fields = fields;
	if (!staging->load_rows(data)) {
		return false;
	}
	layouts.swap(staging->layouts);
	filter_stats = {};
	slots.swap(staging->slots);
	unused.clear();
	groups = staging->groups;
	keys = staging->keys;
	for (KeyValue<int64_t, Query> &pair : queries) {
		Query &q = pair.value;
		q.groups.clear();
		for (int i = 0; i < int(layouts.size()); i++) {
			if (q.matches(layouts[i].mask)) {
				q.groups.push_back(i);
			}
		}
	}
	return true;
}

void SlimeECS::_bind_methods() {
	ClassDB::bind_method(D_METHOD("configure", "capacity"), &SlimeECS::configure);
	ClassDB::bind_method(D_METHOD("has_component", "id", "name"), &SlimeECS::has_component);
	ClassDB::bind_method(D_METHOD("project", "query"), &SlimeECS::project);
	ClassDB::bind_method(D_METHOD("write_many", "ids", "name", "values", "query"), &SlimeECS::write_many, DEFVAL(int64_t(-1)));
	ClassDB::bind_method(D_METHOD("define_group", "name", "defaults", "version", "dependencies"), &SlimeECS::define_group, DEFVAL(0), DEFVAL(Array()));
	ClassDB::bind_method(D_METHOD("define", "name", "initial", "version", "dependencies", "reference"), &SlimeECS::define, DEFVAL(Array()), DEFVAL(false));
	ClassDB::bind_method(D_METHOD("spawn", "values", "key"), &SlimeECS::spawn, DEFVAL(String()));
	ClassDB::bind_method(D_METHOD("spawn_actor", "query", "notifier", "phase", "previous"), &SlimeECS::spawn_actor, DEFVAL(-1));
	ClassDB::bind_method(D_METHOD("near_actor", "query", "id", "actor", "tick", "player"), &SlimeECS::near_actor);
	ClassDB::bind_method(D_METHOD("configure_actors", "query", "near_sq", "far_sq", "profile"), &SlimeECS::configure_actors);
	ClassDB::bind_method(D_METHOD("spawn_many", "count", "values"), &SlimeECS::spawn_many);
	ClassDB::bind_method(D_METHOD("alive", "id"), &SlimeECS::alive);
	ClassDB::bind_method(D_METHOD("destroy", "id"), &SlimeECS::destroy);
	ClassDB::bind_method(D_METHOD("destroy_many", "ids"), &SlimeECS::destroy_many);
	ClassDB::bind_method(D_METHOD("resolve_key", "key"), &SlimeECS::resolve_key);
	ClassDB::bind_method(D_METHOD("read", "id", "name", "query"), &SlimeECS::read, DEFVAL(int64_t(-1)));
	ClassDB::bind_method(D_METHOD("owns_view", "id", "region", "view", "binding"), &SlimeECS::owns_view);
	ClassDB::bind_method(D_METHOD("retire_animals", "region", "members"), &SlimeECS::retire_animals);
	ClassDB::bind_method(D_METHOD("write", "id", "name", "value", "query"), &SlimeECS::write, DEFVAL(int64_t(-1)));
	ClassDB::bind_method(D_METHOD("change", "id", "add", "remove"), &SlimeECS::change);
	ClassDB::bind_method(D_METHOD("defer_change", "id", "add", "remove"), &SlimeECS::defer_change);
	ClassDB::bind_method(D_METHOD("defer_destroy", "id"), &SlimeECS::defer_destroy);
	ClassDB::bind_method(D_METHOD("flush_changes"), &SlimeECS::flush_changes);
	ClassDB::bind_method(D_METHOD("compile_query", "all", "any", "none", "optional", "writes", "filter_mode"), &SlimeECS::compile_query, DEFVAL(Array()), DEFVAL(Array()), DEFVAL(Array()), DEFVAL(Array()), DEFVAL(-1));
	ClassDB::bind_method(D_METHOD("count", "query"), &SlimeECS::count);
	ClassDB::bind_method(D_METHOD("select", "query"), &SlimeECS::select);
	ClassDB::bind_method(D_METHOD("all_asleep", "query", "region", "members", "owners", "center", "far_sq"), &SlimeECS::all_asleep);
	ClassDB::bind_integer_constant(get_class_static(), "", "FILTER_FRAGMENT", FRAGMENT);
	ClassDB::bind_integer_constant(get_class_static(), "", "FILTER_ROW_MASK", ROW_MASK);
	ClassDB::bind_method(D_METHOD("set_chunk_filter", "mode"), &SlimeECS::set_chunk_filter);
	ClassDB::bind_method(D_METHOD("chunk_filter_stats"), &SlimeECS::chunk_filter_stats);
	ClassDB::bind_method(D_METHOD("select_due", "query", "work", "tick", "filter", "match"), &SlimeECS::select_due, DEFVAL(StringName()), DEFVAL(int64_t(0)));
	ClassDB::bind_method(D_METHOD("integrate", "query", "position", "velocity", "dt"), &SlimeECS::integrate);
	ClassDB::bind_method(D_METHOD("countdown", "query", "timer", "dt", "filter", "match"), &SlimeECS::countdown, DEFVAL(StringName()), DEFVAL(int64_t(0)));
	ClassDB::bind_method(D_METHOD("step_meadow", "query", "region", "dt", "center", "far_sq"), &SlimeECS::step_meadow);
	ClassDB::bind_method(D_METHOD("school_rows", "query", "region", "members", "paused", "updates"),
			&SlimeECS::school_rows, DEFVAL(Array()));
	ClassDB::bind_method(D_METHOD("lake_in_range", "query", "region", "members", "actors", "center", "far_sq"), &SlimeECS::lake_in_range);
	ClassDB::bind_method(D_METHOD("step_swan", "query", "region", "id", "goal", "speed", "dt", "pose"), &SlimeECS::step_swan);
	ClassDB::bind_method(D_METHOD("step_actor", "query", "id", "actor", "eye", "tick", "visibility_known",
			"has_camera", "player", "urgent", "mode", "last_tick", "last_decision", "previous", "previous_visual"),
			&SlimeECS::step_actor);
	ClassDB::bind_method(D_METHOD("step_actor_clocks", "query", "id", "actor", "eye", "tick", "visibility_known",
			"has_camera", "player", "urgent", "mode", "last_tick", "previous", "previous_visual", "delta", "output"),
			&SlimeECS::step_actor_clocks);
	ClassDB::bind_method(D_METHOD("begin_actor_decision", "query", "id", "actor", "tick"), &SlimeECS::begin_actor_decision);
	ClassDB::bind_method(D_METHOD("step_order", "query", "region", "id", "delta"), &SlimeECS::step_order);
	ClassDB::bind_method(D_METHOD("step_flight", "query", "id", "host", "route", "camera", "time", "seek",
			"offset", "speed", "landing", "margin", "output"), &SlimeECS::step_flight);
	ClassDB::bind_method(D_METHOD("stats"), &SlimeECS::stats);
	ClassDB::bind_method(D_METHOD("snapshot", "query"), &SlimeECS::snapshot, DEFVAL(int64_t(-1)));
	ClassDB::bind_method(D_METHOD("restore", "data"), &SlimeECS::restore);
}
