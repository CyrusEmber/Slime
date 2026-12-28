// SLIME_LOCAL_BEGIN
	struct RoomDepth {
		RID light;
		RID texture;
		int size = 0;
		uint64_t frame = 0;
		uint32_t reused = 0;
		uint32_t live_faces = 0;
		struct Face {
			Transform3D transform;
			Projection projection;
			uint64_t version = 0;
			float threshold = 0;
			float lod = 0;
			bool valid = false;
			Vector<Pair<uint64_t, uint64_t>> casters;
		} faces[6];
	};
	RoomDepth room_depth[4];
	PagedArrayPool<RenderGeometryInstance *> room_pool{ 128 };
	// SLIME_LOCAL_END
