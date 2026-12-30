#pragma once

#include "core/object/ref_counted.h"
#include "core/templates/hash_map.h"
#include <array>
#include <memory>
#include <vector>

class Node3D;
class Camera3D;
class Curve3D;

// One main-thread storage domain. No Node pointers or borrowed Variant views.
class SlimeECS : public RefCounted {
	GDCLASS(SlimeECS, RefCounted);

	using ComponentID = int;
	using FieldID = int;
	using ColumnIndex = int;
	using Mask = uint64_t;
	static constexpr int LIMIT = 63;
	int block_size = 256;
	static constexpr Mask INVALID = Mask(1) << LIMIT;
	// Only components consume signature bits. Fields are store-wide. Columns
	// are dense only inside their own layout. A tag has no fields or columns.
	static constexpr Mask bit(ComponentID id) { return Mask(1) << id; }
	struct Component {
		StringName name;
		Mask dependencies;
		int version;
		FieldID first;
		int count;
		bool grouped;
	};
	struct Field {
		StringName name;
		Variant initial;
		ComponentID owner;
		bool reference;
	};
	// Per chunk, per work column. Derived data only, never serialized.
	struct ChunkFragment {
		enum Kind { UNKNOWN, DEADLINE, KOI_ACTIVE, POSITIVE_TIMER, TREE_BOUNDS };
		Kind kind = UNKNOWN;
		int64_t earliest = 0;
		std::vector<uint64_t> words;
		int64_t from = 0;
		int64_t through = -1, excluded = 0;
		Vector3 low, high;
	};
	struct FilterStats {
		int mode = 0;
		int blocks = 0;
		int skipped = 0;
		int examined = 0;
		int selected = 0;
		int words = 0;
		int rebuilt = 0;
		int reused = 0;
		int validated = 0;
	};
	FilterStats filter_stats;
	static constexpr int FRAGMENT = 1;
	static constexpr int ROW_MASK = 2;
	int default_filter_mode = 0;
	struct Column {
		std::unique_ptr<ChunkFragment> schedule;
		void invalidate_schedule() {
			if (schedule) {
				schedule->kind = ChunkFragment::UNKNOWN;
			}
		}
		PackedInt64Array ints;
		PackedFloat64Array reals;
		PackedVector3Array vectors;
		// Conservative maximum absolute component. Can overestimate after swap-removal.
		real_t magnitude = 0;
		void set_vector(int row, const Vector3 &value);
		bool outside(int occupied, const Vector3 &center, double far_sq);
		void allocate(Variant::Type type, int capacity);
		void set(int row, const Variant &value);
		Variant get(int row) const;
	};
	struct Chunk {
		// Growing the block list moves the columns and their private caches.
		Chunk() = default;
		Chunk(Chunk &&) noexcept = default;
		Chunk &operator=(Chunk &&) noexcept = default;
		PackedInt64Array ids;
		std::vector<Column> columns;
	};
	template <typename Deadline, typename Visit>
	void visit_due(Column &work, ChunkFragment::Kind kind, int first, int end, int occupied,
			int64_t tick, const int64_t *owners, int64_t owner, Deadline deadline, Visit visit);
	struct Archetype {
		Mask mask = 0;
		int count = 0;
		std::vector<ColumnIndex> index;
		std::vector<FieldID> fields;
		std::vector<Chunk> blocks;
	};
	struct Slot {
		int64_t id = 0;
		int group = -1;
		int row = -1;
		String key;
	};
	// Schema IDs only. A relocation can change every column offset.
	struct LakePlan {
		FieldID range = -1;
		Mask exclude = 0;
		FieldID position = -1, speed = -1, yaw = -1, phase = -1;
		FieldID order = -1, home = -1, level = -1, member = -1;
		FieldID escape = -1, clock = -1, elapsed = -1, cooldown = -1, fed = -1, action = -1;
		bool swan = false, koi = false;
	};
	struct Query {
		LakePlan lake;
		FieldID tree_position = -1, tree_order = -1, regrow = -1, tree_shake = -1;
		enum Access : uint8_t { READ = 1, REQUIRED = 2, WRITE = 4 };
		Mask all, any, none, optional;
		int filter;
		std::vector<uint8_t> access;
		bool allows(FieldID id, Access permission) const {
			return id >= 0 && size_t(id) < access.size() && (access[id] & permission);
		}
		std::vector<int> groups;
		// Resolve each checked field to a current column at the point of use.
		ComponentID agent = -1;
		FieldID view = -1, region = -1, probe = -1;
		FieldID decision = -1, delivered = -1, elapsed = -1, order_left = -1, order_elapsed = -1, flight = -1;
		bool matches(Mask mask) const;
	};
	enum class LakeUse { ALL, RANGE, SWAN, KOI };
	LakePlan resolve_lake(const Query &query, LakeUse use) const;
	bool resolve_on_step = false;
	mutable int64_t lake_lookups = -1;
	const Query *begin_filter(int64_t query);
	const Slot *actor_slot(const Query *query, int64_t id, Node3D *actor) const;
	template <typename Expire>
	void advance_timer(Column &column, int n, double dt, const int64_t *owners, int64_t owner, Expire expire);
	struct Command {
		int64_t id;
		bool destroy;
		Dictionary add;
		Array remove;
	};
	std::vector<Component> definitions;
	HashMap<StringName, ComponentID> component_ids;
	std::vector<Field> schema;
	HashMap<StringName, FieldID> fields;
	std::vector<Slot> slots;
	std::vector<uint32_t> unused;
	HashMap<String, int64_t> keys;
	HashMap<Mask, int> groups;
	std::vector<Archetype> layouts;
	HashMap<int64_t, Query> queries;
	// Schema indices survive row movement and restore. No row or column pointers.
	struct ActorSchedule {
		int64_t query = 0;
		Mask mask = 0;
		ComponentID agent = -1;
		FieldID host = -1, notifier = -1, phase = -1;
		double near_sq = 0, far_sq = 0;
		std::array<int, 5> routine{}, pose{};
	} actors;
	std::vector<Command> commands;

	ComponentID component(const Variant &name) const;
	FieldID field(const Variant &name) const;
	Mask owner_bit(FieldID id) const { return bit(schema[id].owner); }
	bool publish(const StringName &name, int version, Mask needs, bool grouped, const std::vector<Field> &payload);
	Mask terms(Query &query, const Array &names, uint8_t access) const;
	bool permitted(const Slot &slot, int64_t query, FieldID id, Query::Access access) const;
	FieldID query_field(const Query &query, const StringName &name, Variant::Type type, bool write = false) const;
	Mask signature(const Array &names) const;
	bool valid_mask(Mask mask) const;
	bool accepts(int col, const Variant &v) const;
	Mask validate(const Dictionary &values) const;
	int layout(Mask mask);
	int append(int group, int64_t id);
	void erase_row(int group, int row);
	int64_t allocate_slot(int group, const String &key);
	int64_t create(int group, const Dictionary &values, const String &key);
	Variant value(const Slot &s, int col) const;
	void assign(const Slot &s, int col, const Variant &v);
	bool load_rows(const Dictionary &data);

protected:
	static void _bind_methods();

public:
	SlimeECS();
	bool configure(int capacity);
	bool has_component(int64_t id, const StringName &name) const;
	Array project(int64_t query) const;
	bool write_many(const PackedInt64Array &ids, const StringName &name, const Variant &values, int64_t query = -1);
	bool define_group(const StringName &name, const Dictionary &defaults, int version, const Array &dependencies);
	bool define(const StringName &name, const Variant &initial, int version, const Array &dependencies, bool reference);
	int64_t spawn(const Dictionary &values, const String &key);
	int64_t spawn_actor(int64_t query, Node3D *notifier, int phase, int64_t previous = -1);
	int near_actor(int64_t query, int64_t id, Node3D *actor, int64_t tick, Vector3 player);
	bool configure_actors(int64_t query, double near_sq, double far_sq, const Dictionary &profile);
	PackedInt64Array spawn_many(int count, const Dictionary &values);
	bool alive(int64_t id) const;
	bool destroy(int64_t id);
	int destroy_many(const PackedInt64Array &ids);
	int64_t resolve_key(const String &key) const;
	Variant read(int64_t id, const StringName &name, int64_t query = -1) const;
	bool owns_view(int64_t id, int64_t region, Node3D *view, Object *binding) const;
	int retire_animals(int64_t region, const PackedInt64Array &members);
	bool write(int64_t id, const StringName &name, const Variant &v, int64_t query = -1);
	bool change(int64_t id, const Dictionary &add, const Array &remove);
	bool defer_change(int64_t id, const Dictionary &add, const Array &remove);
	bool defer_destroy(int64_t id);
	int flush_changes();
	int64_t compile_query(const Array &all, const Array &any, const Array &none, const Array &optional, const Array &writes, int filter = -1);
	int count(int64_t query) const;
	PackedInt64Array select(int64_t query) const;
	bool all_asleep(int64_t query, int64_t region, const PackedInt64Array &members, const Array &owners, Vector3 center, double far_sq) const;
	bool set_chunk_filter(int mode);
	Dictionary chunk_filter_stats() const;
	PackedInt64Array select_due(int64_t query, const StringName &work, int64_t tick, const StringName &filter, int64_t match);
	int integrate(int64_t query, const StringName &pos, const StringName &vel, double dt);
	PackedInt64Array countdown(int64_t query, const StringName &timer, double dt, const StringName &filter, int64_t match);
	Array step_meadow(int64_t query, int64_t region, double dt, const Vector3 &center, double far_sq);
	Array school_rows(int64_t query, int64_t region, const PackedInt64Array &members,
			int64_t paused, const Array &updates);
	int lake_in_range(int64_t query, int64_t region, const PackedInt64Array &members,
			const Array &actors_in_order, Vector3 center, double far_sq) const;
	bool step_swan(int64_t query, int64_t region, int64_t id, Vector3 goal, double desired, double dt, Array pose);
	Vector4i step_actor(int64_t query, int64_t id, Node3D *actor, Vector3 eye, int64_t tick, bool visibility_known,
			bool has_camera, Vector3 player, bool urgent, int mode, int64_t last_tick,
			int64_t last_decision, int previous, int previous_visual) const;
	Vector4i step_actor_clocks(int64_t query, int64_t id, Node3D *actor, Vector3 eye, int64_t tick, bool visibility_known,
			bool has_camera, Vector3 player, bool urgent, int mode, int64_t last_tick,
			int previous, int previous_visual, double delta, Array output);
	int64_t begin_actor_decision(int64_t query, int64_t id, Node3D *actor, int64_t tick);
	int step_order(int64_t query, int64_t region, int64_t id, double delta);
	bool step_flight(int64_t query, int64_t id, Node3D *host, const Ref<Curve3D> &route, Camera3D *camera,
			double time, bool seek, double offset, double speed, double landing, double margin, Array output);
	Dictionary stats() const;
	Dictionary snapshot(int64_t query = -1) const;
	bool restore(const Dictionary &data);
};
