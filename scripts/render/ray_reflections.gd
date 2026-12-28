extends CompositorEffect

## One hardware bounce from the live depth/normal prepass. Called only on the
## gameplay camera, after MSAA resolve. Keep the sky and baked response on a miss.
const HEADER := """#version 460
#extension GL_EXT_ray_tracing : require
layout(set=0,binding=0) uniform accelerationStructureEXT scene;
layout(set=0,binding=1,std430) readonly buffer Palette { vec4 tints[]; };
layout(set=0,binding=2,std430) readonly buffer Frame {
	mat4 inverse_projection;
	mat4 camera;
	vec4 city;
	vec4 knight;
	vec4 sun;
	vec4 key;
	vec4 ambient;
} frame;
layout(set=0,binding=3) uniform sampler2D depth_img;
layout(set=0,binding=4) uniform sampler2D normal_img;
layout(set=0,binding=5,std430) writeonly buffer Reflection { vec4 samples[]; };
"""
const RAY := """
layout(location=0) rayPayloadEXT vec4 hit;
void main() {
	ivec2 pixel = ivec2(gl_LaunchIDEXT.xy);
	uint id = gl_LaunchIDEXT.y*gl_LaunchSizeEXT.x+gl_LaunchIDEXT.x;
	samples[id] = vec4(0);
	float depth = texelFetch(depth_img,pixel,0).r;
	if (depth <= 0.0) return;
	vec4 packed_surface = texelFetch(normal_img,pixel,0);
	float roughness = min(packed_surface.a,1.0-packed_surface.a)*(255.0/127.0);
	if (roughness >= 0.58) return;
	vec2 uv = (vec2(pixel)+0.5)/vec2(gl_LaunchSizeEXT.xy);
	vec4 view = frame.inverse_projection * vec4(uv*2.0-1.0,depth,1.0);
	vec3 pos = (frame.camera * vec4(view.xyz/view.w,1.0)).xyz;
	vec3 town = pos-frame.city.xyz;
	vec3 local = pos-frame.knight.xyz;
	bool plate = frame.knight.w > 0.0 && dot(local,local)<1.6;
	bool road = abs(town.x)<24.0 && abs(town.z)<22.0 && town.y>-0.3 && town.y<4.0;
	if (!plate && !road) return;
	vec3 n = normalize(mat3(frame.camera)*(packed_surface.rgb*2.0-1.0));
	if (!plate && n.y<0.62) return;
	vec3 incident = normalize(pos-frame.camera[3].xyz);
	float nv = clamp(dot(-incident,n),0.0,1.0);
	if (nv <= 0.02) return;
	vec3 r = reflect(incident,n);
	vec3 up = abs(r.y)<0.98 ? vec3(0,1,0) : vec3(0,0,1);
	vec3 x = normalize(cross(r,up));
	vec3 y = cross(r,x);
	float cone = roughness*roughness*(plate ? 0.16 : 0.095);
	vec3 radiance = vec3(0);
	float coverage = 0.0;
	for (int i=0;i<5;i++) {
		// Deterministic disk pattern avoids frame-to-frame noise during camera motion.
		vec2 q = vec2(cos(float(i)*2.4),sin(float(i)*2.4))*sqrt(float(i)*0.25);
		vec3 dir = normalize(r+cone*(x*q.x+y*q.y));
		hit = vec4(0);
		traceRayEXT(scene,gl_RayFlagsOpaqueEXT,255,0,0,0,pos+n*0.018,0.025,dir,48.0,0);
		if (hit.a>0.0) {
			float w = (1.0-smoothstep(30.0,48.0,hit.a))*0.2;
			uint index = uint(hit.x);
			if (index >= tints.length()) continue;
			vec4 tint = tints[index];
			float facing = max(0.0,dot(-dir,frame.sun.xyz));
			vec3 light = frame.ambient.rgb + frame.key.rgb*(0.20+0.48*facing);
			radiance += tint.rgb*(light+tint.a)*w;
			coverage += w;
		}
	}
	if (coverage<=0.0) return;
	float grazing = pow(1.0-nv,5.0);
	float strength = (1.0-smoothstep(0.29,0.58,roughness))
			* (plate ? 0.085 : mix(0.07,0.37,grazing));
	samples[id] = vec4(radiance*strength, coverage*strength);
}
"""
const HIT := """
layout(location=0) rayPayloadInEXT vec4 hit;
void main() {
	hit = vec4(float(gl_InstanceCustomIndexEXT + gl_PrimitiveID),0,0,gl_HitTEXT);
}
"""
const MISS := """
layout(location=0) rayPayloadInEXT vec4 hit;
void main() { hit=vec4(0); }
"""
const RESOLVE := """#version 450
layout(local_size_x=8,local_size_y=8) in;
layout(set=0,binding=0,std430) readonly buffer Reflection { vec4 samples[]; };
layout(set=0,binding=1,rgba16f) uniform image2D color_img;
layout(set=0,binding=2) uniform sampler2D depth_img;
layout(set=0,binding=3) uniform sampler2D normal_img;
void main() {
	ivec2 pixel = ivec2(gl_GlobalInvocationID.xy);
	ivec2 size = imageSize(color_img);
	if (any(greaterThanEqual(pixel,size))) return;
	int id = pixel.y*size.x+pixel.x;
	vec4 reflection = samples[id];
	if (reflection.a<=0.0) return;
	vec3 n = texelFetch(normal_img,pixel,0).xyz*2.0-1.0;
	float z = texelFetch(depth_img,pixel,0).r;
	float total = 1.0;
	for (int y=-1;y<=1;y++) {
		for (int x=-1;x<=1;x++) {
			if (x==0 && y==0) continue;
			ivec2 p = clamp(pixel+ivec2(x,y),ivec2(0),size-1);
			vec3 normal = texelFetch(normal_img,p,0).xyz*2.0-1.0;
			if (dot(n,normal)<0.95 || abs(z-texelFetch(depth_img,p,0).r)>0.04*z) continue;
			float weight = (x==0 || y==0) ? 0.55 : 0.30;
			reflection += samples[p.y*size.x+p.x]*weight;
			total += weight;
		}
	}
	reflection /= total;
	if (any(isnan(reflection)) || any(isinf(reflection))) return;
	vec4 base = imageLoad(color_img,pixel);
	vec3 rgb = base.rgb*(1.0-clamp(reflection.a,0.0,0.4)) + clamp(reflection.rgb,0.0,1.6);
	imageStore(color_img,pixel,vec4(rgb,base.a));
}
"""

var _rd: RenderingDevice
var _resources: Array[RID] = []
var _program: RID
var _pipeline: RID
var _sbt: RID
var _scene: RID
var _palette: RID
var _settings: RID
var _sampler: RID
var _resolve: RID
var _combine: RID
var _output: RID
var _size := Vector2i.ZERO
var _instances: Array[RDAccelerationStructureInstance] = []
var _hit_range := 0
var _frame_data := PackedByteArray()
var _ready := false
var dispatches := 0
var failed := false


func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	access_resolved_color = true
	access_resolved_depth = true
	needs_normal_roughness = true


func _keep(rid: RID) -> RID:
	_resources.append(rid)
	return rid


func _mesh(faces: PackedVector3Array) -> RID:
	var geometry := RDAccelerationStructureGeometry.new()
	var data := faces.to_byte_array()
	geometry.flags = RenderingDevice.ACCELERATION_STRUCTURE_GEOMETRY_OPAQUE_BIT
	geometry.vertex_buffer = _keep(_rd.vertex_buffer_create(data.size(), data,
			RenderingDevice.BUFFER_CREATION_ACCELERATION_STRUCTURE_BUILD_INPUT_READ_ONLY_BIT))
	geometry.vertex_stride = 12
	geometry.vertex_format = RenderingDevice.DATA_FORMAT_R32G32B32_SFLOAT
	geometry.vertex_count = faces.size()
	var blas := _keep(_rd.blas_create([geometry], 0))
	if not blas.is_valid() or _rd.blas_build(blas) != OK:
		return RID()
	return blas


func _instance(blas: RID, offset: int) -> void:
	var instance := RDAccelerationStructureInstance.new()
	instance.blas = blas
	instance.id = offset
	instance.hit_sbt_range = _hit_range
	_instances.append(instance)


func prepare(static_faces: PackedVector3Array, palette: PackedColorArray, moving: Array,
		pieces: Array) -> void:
	_rd = RenderingServer.get_rendering_device()
	var source := RDShaderSource.new()
	source.source_raygen = HEADER + RAY
	source.source_closest_hit = HEADER + HIT
	source.source_miss = HEADER + MISS
	var spirv := _rd.shader_compile_spirv_from_source(source)
	failed = true
	for stage in [RenderingDevice.SHADER_STAGE_RAYGEN, RenderingDevice.SHADER_STAGE_MISS,
			RenderingDevice.SHADER_STAGE_CLOSEST_HIT]:
		var error := spirv.get_stage_compile_error(stage)
		if not error.is_empty():
			push_error(error)
			return
	var program := RDPipelineShader.new()
	_program = _keep(_rd.shader_create_from_spirv(spirv))
	if not _program.is_valid():
		return
	program.shader = _program
	var group := RDHitGroup.new()
	group.closest_hit_shader = program
	_pipeline = _keep(_rd.raytracing_pipeline_create([program],[program],[group],1))
	if not _pipeline.is_valid():
		return
	_sbt = _keep(_rd.hit_sbt_create(_pipeline,1))
	if not _sbt.is_valid():
		return
	_hit_range = _rd.hit_sbt_range_alloc(_sbt,1)
	if _rd.hit_sbt_range_update(_sbt, _hit_range, 0, PackedInt32Array([0])) != OK:
		return
	var fixed := _mesh(static_faces)
	if not fixed.is_valid():
		return
	_instance(fixed, 0)
	var shapes: Array[RID] = []
	for faces: PackedVector3Array in moving:
		var blas := _mesh(faces)
		if not blas.is_valid():
			return
		shapes.append(blas)
	for piece: Vector2i in pieces:
		_instance(shapes[piece.x], piece.y)
	_scene = _keep(_rd.tlas_create(_instances.size(), 0))
	_palette = _keep(_rd.storage_buffer_create(palette.size()*16, palette.to_byte_array()))
	_settings = _keep(_rd.storage_buffer_create(208))
	_sampler = _keep(_rd.sampler_create(RDSamplerState.new()))
	var compute := RDShaderSource.new()
	compute.source_compute = RESOLVE
	var stage := _rd.shader_compile_spirv_from_source(compute)
	if not stage.compile_error_compute.is_empty():
		push_error(stage.compile_error_compute)
		return
	_resolve = _keep(_rd.shader_create_from_spirv(stage))
	_combine = _keep(_rd.compute_pipeline_create(_resolve))
	if not _combine.is_valid():
		return
	_ready = _scene.is_valid() and _palette.is_valid() and _settings.is_valid() and _sampler.is_valid()
	failed = not _ready


func update_frame(poses: Array[Transform3D], lighting: PackedByteArray) -> void:
	if not _ready or poses.size()+1 != _instances.size():
		return
	for i in poses.size():
		_instances[i+1].transform = poses[i]
	_frame_data = lighting


func _uniform(slot: int, kind: RenderingDevice.UniformType, rid: RID) -> RDUniform:
	var u := RDUniform.new()
	u.binding = slot
	u.uniform_type = kind
	if kind == RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE:
		u.add_id(_sampler)
	u.add_id(rid)
	return u


func _render_callback(_type: int, data: RenderData) -> void:
	if not _ready or _frame_data.is_empty():
		return
	var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
	if not buffers or buffers.get_view_count()!=1 or not buffers.has_texture(&"forward_clustered", &"normal_roughness"):
		return
	var camera := data.get_render_scene_data()
	var values := PackedVector4Array()
	for matrix: Projection in [camera.get_cam_projection().inverse(), Projection(camera.get_cam_transform())]:
		for i in 4:
			values.append(matrix[i])
	var params := values.to_byte_array()
	params.append_array(_frame_data)
	if _rd.buffer_update(_settings,0,params.size(),params) != OK or _rd.tlas_build(_scene,_instances) != OK:
		_ready = false
		failed = true
		return
	var normals := buffers.get_texture_slice(&"forward_clustered",&"normal_roughness",0,0,1,1)
	var size := buffers.get_internal_size()
	if _size != size:
		if _output.is_valid():
			_rd.free_rid(_output)
		_size = size
		_output = _rd.storage_buffer_create(size.x*size.y*16)
	if not _output.is_valid():
		failed = true
		return
	var uniforms: Array[RDUniform] = [
		_uniform(0,RenderingDevice.UNIFORM_TYPE_ACCELERATION_STRUCTURE,_scene),
		_uniform(1,RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER,_palette),
		_uniform(2,RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER,_settings),
		_uniform(3,RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE,buffers.get_depth_layer(0)),
		_uniform(4,RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE,normals),
		_uniform(5,RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER,_output)]
	var bindings := UniformSetCacheRD.get_cache(_program,0,uniforms)
	if not bindings.is_valid():
		_ready = false
		failed = true
		return
	var list := _rd.raytracing_list_begin()
	_rd.raytracing_list_bind_raytracing_pipeline(list,_pipeline)
	_rd.raytracing_list_bind_uniform_set(list,bindings,0)
	_rd.raytracing_list_trace_rays(list,0,_sbt,size.x,size.y,1)
	_rd.raytracing_list_end()
	var inputs: Array[RDUniform] = [
		_uniform(0,RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER,_output),
		_uniform(1,RenderingDevice.UNIFORM_TYPE_IMAGE,buffers.get_color_layer(0)),
		_uniform(2,RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE,buffers.get_depth_layer(0)),
		_uniform(3,RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE,normals)]
	var merge_set := UniformSetCacheRD.get_cache(_resolve,0,inputs)
	if not merge_set.is_valid():
		failed = true
		return
	var merge := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(merge,_combine)
	_rd.compute_list_bind_uniform_set(merge,merge_set,0)
	_rd.compute_list_dispatch(merge,ceili(size.x/8.0),ceili(size.y/8.0),1)
	_rd.compute_list_end()
	dispatches += 1


func release() -> void:
	_ready = false
	if _output.is_valid():
		_rd.free_rid(_output)
		_output = RID()
	_resources.reverse()
	for rid in _resources:
		if rid.is_valid():
			_rd.free_rid(rid)
	_resources.clear()
	_instances.clear()
