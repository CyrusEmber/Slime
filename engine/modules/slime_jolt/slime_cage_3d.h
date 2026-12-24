#pragma once

#include "scene/3d/physics/soft_body_3d.h"

// Reuse Godot's RID ownership, layer filters, transforms and native mesh upload.
class SlimeCage3D : public SoftBody3D {
	GDCLASS(SlimeCage3D, SoftBody3D);

protected:
	static void _bind_methods();

public:
	SlimeCage3D();
	~SlimeCage3D();
	bool set_tetrahedra(const PackedVector3Array &p_points, const PackedInt32Array &p_cells);
	void set_stretch(float p_height, float p_softness);
	void set_drive(Vector3 p_side, float p_width, float p_height, float p_shear = 0, float p_belly = 0,
			float p_rear = 0, float p_belly_start = 0, Vector3 p_ground_normal = Vector3(), Vector3 p_belly_up = Vector3(),
			float p_rest_height = 1);
	Dictionary get_metrics() const;
};
