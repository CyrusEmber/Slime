extends RefCounted

## One local Vulkan dispatch per static city. The worker holds no scene nodes.
const SIDE := 256
const HEADER := """#version 460
#extension GL_EXT_ray_tracing : require
layout(set=0,binding=0) uniform accelerationStructureEXT scene;
layout(set=0,binding=1,std430) readonly buffer Fixtures { vec4 lamps[]; };
layout(set=0,binding=2,std430) writeonly buffer Depth { float distances[]; };
"""
const RAY := """
layout(location=0) rayPayloadEXT vec2 hit;
void main() {
	uvec3 cell = gl_LaunchIDEXT;
	vec2 oct = (vec2(cell.xy)+0.5) * (2.0/vec2(gl_LaunchSizeEXT.xy)) - 1.0;
	vec3 ray = vec3(oct,1.0-abs(oct.x)-abs(oct.y));
	if (ray.z < 0.0) ray.xy = (1.0-abs(ray.yx))*sign(ray.xy);
	vec4 lamp = lamps[cell.z];
	hit = vec2(-1.0);
	// Start outside the fixture's own metal cage.
	traceRayEXT(scene,gl_RayFlagsOpaqueEXT,255,0,0,0,lamp.xyz,0.145,normalize(ray),lamp.w,0);
	uint i = cell.x + gl_LaunchSizeEXT.x * (cell.y + gl_LaunchSizeEXT.y*cell.z);
	distances[i] = hit.x < 0.0 ? lamp.w : hit.x;
}
"""

var rd: RenderingDevice
var resources: Array[RID] = []
var pipeline: RID
var sbt: RID
var layers: Array[Image] = []
var elapsed_ms := 0


static func supported() -> bool:
	var device := RenderingServer.get_rendering_device()
	return device != null and device.has_feature(RenderingDevice.SUPPORTS_RAYTRACING_PIPELINE)


func _keep(rid: RID) -> RID:
	resources.append(rid)
	return rid


func build(batches: Array, fixtures: PackedVector4Array) -> void:
	var start := Time.get_ticks_msec()
	var faces := PackedVector3Array()
	for batch: Dictionary in batches:
		for pose: Transform3D in batch.poses:
			faces.append_array(pose * batch.faces)
	if faces.is_empty() or fixtures.is_empty():
		return
	rd = RenderingServer.create_local_rendering_device()
	if not rd:
		return
	var depths := PackedByteArray()
	if rd.has_feature(RenderingDevice.SUPPORTS_RAYTRACING_PIPELINE):
		depths = _trace(faces, fixtures)
	resources.reverse()
	for rid in resources:
		if rid.is_valid():
			rd.free_rid(rid)
	rd.free()
	var stride := SIDE * SIDE * 4
	if depths.size() != stride * fixtures.size():
		return
	var samples := depths.to_float32_array()
	var blocked := 0
	for i in fixtures.size():
		var reach := fixtures[i].w
		for texel in range(i * SIDE * SIDE, (i + 1) * SIDE * SIDE):
			var d := samples[texel]
			if not is_finite(d) or d <= 0.0 or d > reach:
				return
			if d < reach:
				blocked += 1
	if blocked == 0:
		return
	for i in fixtures.size():
		layers.append(Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RF,
				depths.slice(i * stride, (i + 1) * stride)))
	elapsed_ms = Time.get_ticks_msec() - start


func _trace(faces: PackedVector3Array, fixtures: PackedVector4Array) -> PackedByteArray:
	var source := RDShaderSource.new()
	source.source_raygen = HEADER + RAY
	source.source_miss = HEADER + """
layout(location=0) rayPayloadInEXT vec2 hit;
void main() { hit=vec2(-1); }
"""
	source.source_closest_hit = HEADER + """
layout(location=0) rayPayloadInEXT vec2 hit;
void main() { hit=vec2(gl_HitTEXT,float(gl_PrimitiveID)); }
"""
	var spirv := rd.shader_compile_spirv_from_source(source)
	for stage in [RenderingDevice.SHADER_STAGE_RAYGEN, RenderingDevice.SHADER_STAGE_MISS, RenderingDevice.SHADER_STAGE_CLOSEST_HIT]:
		var error := spirv.get_stage_compile_error(stage)
		if not error.is_empty():
			push_error(error)
			return PackedByteArray()
	var program := RDPipelineShader.new()
	program.shader = _keep(rd.shader_create_from_spirv(spirv))
	if not program.shader.is_valid():
		return PackedByteArray()
	var group := RDHitGroup.new()
	group.closest_hit_shader = program
	pipeline = _keep(rd.raytracing_pipeline_create([program], [program], [group], 1))
	if not pipeline.is_valid():
		return PackedByteArray()
	sbt = _keep(rd.hit_sbt_create(pipeline, 1))
	if not sbt.is_valid():
		return PackedByteArray()
	var instance := RDAccelerationStructureInstance.new()
	instance.hit_sbt_range = rd.hit_sbt_range_alloc(sbt, 1)
	if rd.hit_sbt_range_update(sbt, instance.hit_sbt_range, 0, PackedInt32Array([0])) != OK:
		return PackedByteArray()
	var geometry := RDAccelerationStructureGeometry.new()
	var data := faces.to_byte_array()
	geometry.flags = RenderingDevice.ACCELERATION_STRUCTURE_GEOMETRY_OPAQUE_BIT
	geometry.vertex_buffer = _keep(rd.vertex_buffer_create(data.size(), data,
			RenderingDevice.BUFFER_CREATION_ACCELERATION_STRUCTURE_BUILD_INPUT_READ_ONLY_BIT))
	geometry.vertex_stride = 12
	geometry.vertex_format = RenderingDevice.DATA_FORMAT_R32G32B32_SFLOAT
	geometry.vertex_count = faces.size()
	var indices := PackedInt32Array()
	indices.resize(faces.size())
	for index in faces.size():
		indices[index] = index
	geometry.index_count = indices.size()
	geometry.index_buffer = _keep(rd.index_buffer_create(indices.size(),
			RenderingDevice.INDEX_BUFFER_FORMAT_UINT32, indices.to_byte_array(), false,
			RenderingDevice.BUFFER_CREATION_ACCELERATION_STRUCTURE_BUILD_INPUT_READ_ONLY_BIT))
	instance.blas = _keep(rd.blas_create([geometry], 0))
	var scene := _keep(rd.tlas_create(1, 0))
	if not instance.blas.is_valid() or not scene.is_valid():
		return PackedByteArray()
	if rd.blas_build(instance.blas) != OK or rd.tlas_build(scene, [instance]) != OK:
		return PackedByteArray()
	rd.submit()
	rd.sync()
	var lamps := _keep(rd.storage_buffer_create(fixtures.size() * 16, fixtures.to_byte_array()))
	var output := _keep(rd.storage_buffer_create(SIDE * SIDE * fixtures.size() * 4))
	var uniforms: Array[RDUniform] = []
	for resource: RID in [scene, lamps, output]:
		var uniform := RDUniform.new()
		uniform.binding = uniforms.size()
		uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_ACCELERATION_STRUCTURE if uniform.binding == 0 \
				else RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		uniform.add_id(resource)
		uniforms.append(uniform)
	var bindings := _keep(rd.uniform_set_create(uniforms, program.shader, 0))
	if not bindings.is_valid():
		return PackedByteArray()
	var list := rd.raytracing_list_begin()
	rd.raytracing_list_bind_raytracing_pipeline(list, pipeline)
	rd.raytracing_list_bind_uniform_set(list, bindings, 0)
	rd.raytracing_list_trace_rays(list, 0, sbt, SIDE, SIDE, fixtures.size())
	rd.raytracing_list_end()
	rd.submit()
	rd.sync()
	return rd.buffer_get_data(output)
