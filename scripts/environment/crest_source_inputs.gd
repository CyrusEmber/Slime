extends RefCounted
## Unity input geometry is imported in metres. Reflect Z once at the host boundary.
static func source_vector(v: Dictionary) -> Vector3:
	return Vector3(v.x, v.y, v.z)


static func _pose(node: Dictionary) -> Transform3D:
	var q: Dictionary = node.rotation
	var rotation := Basis(Quaternion(q.x, q.y, q.z, q.w).normalized())
	return Transform3D(rotation * Basis.from_scale(source_vector(node.scale)), source_vector(node.position))


static func world_pose(row: Dictionary) -> Transform3D:
	var pose := _pose(row.transform)
	for parent in row.get("ancestors", []):
		pose = _pose(parent) * pose
	var reflection := Transform3D(Basis.FLIP_Z, Vector3.ZERO)
	return reflection * pose * reflection


static func _footprint(center: Vector3, x: Vector3, z: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3(x.x, 0, x.z), Vector3.UP, Vector3(z.x, 0, z.z)), center)


static func collect(data: RefCounted, source: Dictionary) -> Array:
	var inputs := []
	for row in data.records:
		if not row.enabled or not row.get("active", true) or not row.has("transform"):
			continue
		if row["class"] not in ["LevelLodInput", "FlowLodInput", "FoamLodInput", "DynamicWavesLodInput",
				"ClipLodInput", "AnimatedWavesLodInput", "ShapeGerstner", "ShapeFFT",
				"AbsorptionLodInput", "ScatteringLodInput", "AlbedoLodInput"]:
			continue
		var settings: Dictionary = row.settings
		var layer: String = row["class"].trim_suffix("Input")
		var pose := world_pose(row)
		var input := {"layer": layer, "_Weight": settings._Weight, "_Queue": settings._Queue,
				"_Blend": settings._Blend, "_FeatherWidth": 0.0, "name": row.name}
		var guid: String = row.materials[0].get("guid", "") if not row.get("materials", []).is_empty() else ""
		var shader: String = source.material_shaders.get(guid, "").get_file()
		var material: Dictionary = source.materials.get(guid, {})
		var mesh: String = row.get("mesh", {}).get("fileID", "")
		if layer == "ShapeFFT" and settings._Mode == 6 and data.local_fft:
			# Examples uses a constant opaque texture as the local FFT footprint.
			input.layer = "AnimatedWavesLod"
			input.transform = _footprint(pose.origin, pose.basis.x, pose.basis.z)
			input.value = Vector4(32 * data.fft_size * data.fft_size, data.local_fft.fft_size,
					data.layers[4]._WaveResolutionMultiplier, 7)
			input._FeatherWidth = settings._FeatherWidth
			inputs.append(input)
			continue
		if layer in ["ShapeGerstner", "ShapeFFT"] and settings._Mode != 3:
			continue
		if shader in ["AbsorptionColor.shader", "ScatteringColor.shader", "AlbedoColor.shader"]:
			input.transform = _footprint(pose.origin, pose.basis.x, pose.basis.y)
			var color: Dictionary = material.get("_Crest_Absorption", material.get("_Crest_Scattering", material.get("_Crest_Color")))
			input.value = Vector4(color.r, color.g, color.b, 1.0)
			input._Blend = 4
			input._FeatherWidth = material.get("_Crest_FeatherWidth", 0.0) if material.get("_Crest_Feather", false) else 0.0
			if layer == "AlbedoLod":
				input._Primitive = 10
				input.value.w = material.get("_Crest_Cutoff", 0.5)
		elif layer == "FoamLod" and shader == "Override.shader" and mesh == "10207":
			input.transform = pose
			input._Primitive = 0
			input._Blend = 0
			input.value = Vector4(material._Crest_Value.r, 0, 0, 0)
		elif shader == "Sine Wave.shadergraph" and mesh == "10209":
			input.transform = _footprint(pose.origin, pose.basis.x * 10.0, pose.basis.z * 10.0)
			input.value = Vector4(material._Amplitude, material._Frequency, material._Speed, 6)
		elif shader == "Scale.shader" and mesh == "10210":
			input.transform = _footprint(pose.origin, pose.basis.x, pose.basis.y)
			input.value = Vector4(material._Crest_Scale, 0, 0, 4)
			input._FeatherWidth = material.get("_Crest_FeatherWidth", 0)
		elif layer == "LevelLod" and settings._Data.get("_Geometry", {}).get("fileID") == "10206":
			input.transform = _footprint(pose.origin, pose.basis.x, pose.basis.z)
			input._Primitive = 0
			input.value = Vector4(pose.origin.y + absf(pose.basis.y.y), 0, 0, 0)
		elif layer == "ClipLod" and settings._Mode == 4:
			input.transform = pose
			input._Primitive = settings._Primitive
			input._Inverted = settings._Inverted
		elif layer in ["ShapeGerstner", "ShapeFFT"] and shader == "ShapeWavesFromGeometry.shader" and mesh in ["10209", "10210"]:
			input.layer = "AnimatedWavesLod"
			input.transform = _footprint(pose.origin, pose.basis.x, pose.basis.y)
			if mesh == "10209":
				input.transform = _footprint(pose.origin, pose.basis.x * 10, pose.basis.z * 10)
			input.value = Vector4(0, 0, 0, 3 if layer == "ShapeGerstner" else 5)
			input._FeatherWidth = material.get("_Crest_FeatherWidth", 0) if material.get("_Crest_Feather", false) else 0
		elif shader == "AnimatedWavesWaveParticle.shader":
			input.transform = Transform3D(Basis.from_scale(Vector3.ONE * 2.0 * material._Crest_Radius), pose.origin)
			input.value = Vector4(material._Crest_Amplitude, 0, 0, 1)
		elif shader == "AnimatedWavesRemoveGeometry.shader" and mesh == "10207":
			var size := pose.basis.get_scale().abs()
			input.transform = Transform3D(Basis.from_scale(size), pose.origin)
			input.value = Vector4(pose.origin.y, size.y * 0.5, 0, 2)
		elif layer == "LevelLod" and settings._Data.get("_Geometry", {}).get("fileID") == "10210":
			input.transform = _footprint(pose.origin, pose.basis.x, pose.basis.y)
			input.value = Vector4(pose.origin.y, pose.basis.x.y, pose.basis.y.y, 0)
		elif layer == "DynamicWavesLod" and shader == "DynamicWavesAddBump.shader":
			var radius := float(material.get("_Crest_Radius", 3))
			input.transform = Transform3D(Basis.from_scale(Vector3.ONE * radius * 2.0), pose.origin)
			input.value = Vector4(material.get("_Crest_Amplitude", 0), 0, 0, 0)
			for control in source.get("objects", {}).get(source.paths.find_key(data.source_path), []):
				if control["class"] == "RippleGenerator" and control.enabled and control.game_object == row.game_object:
					var timer: Dictionary = control.settings
					input.value = Vector4(input.value.x, timer._StartTime, timer._Period, timer._Length)
		elif layer == "LevelLod" and settings._Data.get("_Geometry", {}).get("fileID") == "10209":
			# Unity Plane spans ten units. Store the two slopes in local coordinates.
			var x := pose.basis.x * 10.0
			var z := pose.basis.z * 10.0
			input.transform = _footprint(pose.origin, x, z)
			input.value = Vector4(pose.origin.y, x.y, z.y, 0)
		elif shader == "WaterLevelFromGeometry.shader" and mesh == "10206" and absf(pose.basis.y.y) < 0.001:
			# Horizontal cylinder, top surface of the circular cross-section.
			input.transform = _footprint(pose.origin, pose.basis.y * 2.0, pose.basis.z)
			input.value = Vector4(pose.origin.y, 0, 0, 0.5 * pose.basis.x.length())
			input._Blend = 3
		elif mesh == "10210" and shader == "FlowFixedDirection.shader":
			input.transform = _footprint(pose.origin, pose.basis.x, pose.basis.y)
			var direction := Vector2.from_angle(-TAU * material.get("_Crest_Direction", 0.0))
			if material.get("_Crest_ApplyRotation", false):
				direction = direction.rotated(Vector2(pose.basis.x.x, pose.basis.x.z).angle())
			direction *= float(material.get("_Crest_Speed", 1.0))
			input.value = Vector4(direction.x, direction.y, 0, 0)
			if material.get("_Crest_Feather", false):
				input._FeatherWidth = material.get("_Crest_FeatherWidth", 0.1)
		elif mesh == "10210" and shader == "FoamAddFromTexture.shader":
			input.transform = _footprint(pose.origin, pose.basis.x, pose.basis.y)
			input.value = Vector4(material.get("_Crest_Strength", 1.0), 0, 0, 0)
		else:
			continue
		if not is_zero_approx(input.transform.basis.determinant()):
			input.transform_id = row.transform.id
			inputs.append(input)
	return inputs
