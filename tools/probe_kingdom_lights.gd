extends SceneTree
## Standalone static visibility benchmark. No dependency from either game entry.
const Surface := preload("res://scripts/gen/kingdom_surface.gd")
const SIZE := Vector2i(1280, 720)
const EYE := Vector3(0.45, 1.7, 15.4)
const AIM := Vector3(0, 1.9, 8.6)
const HEADER := """#version 460
#extension GL_EXT_ray_tracing : require
layout(set=0,binding=0) uniform accelerationStructureEXT scene;
layout(set=0,binding=1,std430) readonly buffer Vertices { float v[]; };
layout(set=0,binding=2,std430) readonly buffer Lights { vec4 lights[]; };
layout(set=0,binding=3,std430) buffer Image { vec4 pixels[]; };
layout(set=0,binding=4,std430) readonly buffer Settings {
	vec4 eye, forward;
	uvec4 mode;
} params;
"""
const RAY := """
layout(location=0) rayPayloadEXT vec2 hit;
vec3 vertex(uint i) { return vec3(v[i],v[i+1],v[i+2]); }
float random(inout uint state) {
	state ^= state << 13; state ^= state >> 17; state ^= state << 5;
	return float(state >> 8) / 16777216.0;
}
bool visible(vec3 p, vec3 d) {
	hit = vec2(-1);
	traceRayEXT(scene, gl_RayFlagsTerminateOnFirstHitEXT, 255, 0,0,0, p,0.003,normalize(d),length(d)-0.025,0);
	return hit.x < 0.0;
}
void main() {
	uint id = gl_LaunchIDEXT.y * gl_LaunchSizeEXT.x + gl_LaunchIDEXT.x;
	vec2 uv = (2.0 * (vec2(gl_LaunchIDEXT.xy)+0.5) - vec2(gl_LaunchSizeEXT.xy)) / float(gl_LaunchSizeEXT.y);
	vec3 f = params.forward.xyz, r = normalize(cross(f,vec3(0,1,0)));
	vec3 ray = normalize(f + params.eye.w * (r*uv.x - cross(r,f)*uv.y));
	hit = vec2(-1);
	traceRayEXT(scene, 0, 255, 0,0,0, params.eye.xyz,0.3,ray,100.0,0);
	if (hit.x < 0.0) { pixels[id] = vec4(0,0,0,-1); return; }
	vec3 p = params.eye.xyz + hit.x * ray;
	uint a = uint(hit.y) * 9;
	vec3 n = normalize(cross(vertex(a+3)-vertex(a),vertex(a+6)-vertex(a)));
	if (dot(n,ray)>0.0) n = -n;
	p += 0.002 * n;
	uint seed = (id+1u)*747796405u ^ (params.mode.z+1u)*2891336453u;
	float sum = 0.0, exact = 0.0;
	vec3 chosen = vec3(0);
	for (uint j=0; j<params.mode.x; j++) {
		vec3 d = lights[j].xyz-p;
		float d2 = dot(d,d);
		if (d2 >= 36.0 || d2 < 0.001) continue;
		float cosine = dot(n,d)*inversesqrt(d2);
		if (cosine <= 0.0) continue;
		float falloff = 1.0 - d2*d2/1296.0;
		float w = cosine * falloff * falloff * lights[j].w / max(0.16,d2);
		sum += w;
		if (params.mode.y == 0u) {
			if (visible(p,d)) exact += w;
		} else if (random(seed)*sum < w) {
			chosen = d;
		}
	}
	// Weighted reservoir over all candidates. Visibility is evaluated only for
	// the selected light. A static camera permits direct frame accumulation.
	float sample_value = exact;
	if (params.mode.y != 0u && sum > 0.0 && visible(p,chosen)) sample_value = sum;
	float mean = sample_value;
	if (params.mode.z > 0u) mean = mix(pixels[id].x, sample_value, 1.0 / float(params.mode.z+1u));
	pixels[id] = vec4(mean, sum, sample_value, 1);
}
"""
var rd: RenderingDevice
var resources: Array[RID] = []
var pipeline: RID
var sbt: RID
var bindings: RID
var output: RID
var settings: RID
var directory: String


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].is_valid_filename() or args[0] in [".",".."]:
		quit(1)
		return
	directory = "res://screenshots/islet/" + args[0]
	if DirAccess.dir_exists_absolute(directory) or DirAccess.make_dir_recursive_absolute(directory) != OK:
		quit(1)
		return
	var kit := Surface.new()
	var seed_value := 3346989536
	for option in args:
		if option.begins_with("--seed="):
			seed_value = int(option.trim_prefix("--seed="))
	kit.build(seed_value, true)
	var faces := PackedVector3Array()
	var sources := PackedVector3Array()
	for group: Dictionary in kit._groups.values():
		var mesh: PackedVector3Array = group.mesh.get_faces()
		for pose: Transform3D in group.poses:
			if group.family == Surface.LAMP:
				sources.append(pose.origin)
			else:
				faces.append_array(pose * mesh)
	# Nearest fragments first so the smallest test still illuminates the gate.
	var points := Array(sources)
	points.sort_custom(func(a, b): return EYE.distance_squared_to(a) < EYE.distance_squared_to(b))
	print("CITY triangles=", faces.size() / 3, " emitters=", points.size(), " lanterns=", kit.lanterns.size(), " fires=", kit.hearths.size())
	if points.size() < 256:
		quit(1)
		return
	if "--native" in args:
		quit(int(not await _native(points, seed_value)))
		return
	rd = RenderingServer.create_local_rendering_device()
	if not rd or not rd.has_feature(RenderingDevice.SUPPORTS_RAYTRACING_PIPELINE):
		push_error("No hardware RT pipeline. Try Vulkan or --native.")
		if rd:
			rd.free()
		quit(2)
		return
	print("DEVICE ", rd.get_device_name(), " query=", rd.has_feature(RenderingDevice.SUPPORTS_RAY_QUERY))
	var ok := _prepare(faces, points) and _trace()
	resources.reverse()
	for rid in resources:
		if rid.is_valid():
			rd.free_rid(rid)
	rd.free()
	quit(int(not ok))


func _keep(rid: RID) -> RID:
	resources.append(rid)
	return rid


func _ray_source() -> String:
	return HEADER + RAY


func _prepare(faces: PackedVector3Array, points: Array) -> bool:
	var source := RDShaderSource.new()
	source.source_raygen = _ray_source()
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
			return false
	var program := RDPipelineShader.new()
	program.shader = _keep(rd.shader_create_from_spirv(spirv))
	if not program.shader.is_valid():
		return false
	var group := RDHitGroup.new()
	group.closest_hit_shader = program
	pipeline = _keep(rd.raytracing_pipeline_create([program], [program], [group], 1))
	if not pipeline.is_valid():
		return false
	sbt = _keep(rd.hit_sbt_create(pipeline, 1))
	var instance := RDAccelerationStructureInstance.new()
	instance.hit_sbt_range = rd.hit_sbt_range_alloc(sbt, 1)
	if rd.hit_sbt_range_update(sbt, instance.hit_sbt_range, 0, PackedInt32Array([0])) != OK:
		return false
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
	if rd.blas_build(instance.blas) != OK or rd.tlas_build(scene, [instance]) != OK:
		return false
	rd.submit()
	rd.sync()
	var emitters := PackedVector4Array()
	for p: Vector3 in points:
		emitters.append(Vector4(p.x, p.y, p.z, 0.35))
	var verts := _keep(rd.storage_buffer_create(data.size(), data))
	var lamps := _keep(rd.storage_buffer_create(emitters.size() * 16, emitters.to_byte_array()))
	output = _keep(rd.storage_buffer_create(SIZE.x * SIZE.y * 16))
	settings = _keep(rd.storage_buffer_create(80))
	return _bind(program.shader, [scene, verts, lamps, output, settings])


func _bind(shader: RID, buffers: Array) -> bool:
	bindings = _uniforms(shader, buffers)
	return bindings.is_valid()


func _uniforms(shader: RID, buffers: Array) -> RID:
	var uniforms: Array[RDUniform] = []
	for resource: RID in buffers:
		var u := RDUniform.new()
		u.binding = uniforms.size()
		u.uniform_type = RenderingDevice.UNIFORM_TYPE_ACCELERATION_STRUCTURE if u.binding == 0 else RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		u.add_id(resource)
		uniforms.append(u)
	return _keep(rd.uniform_set_create(uniforms, shader, 0))


func _dispatch(count: int, sampled: int, frame: int) -> float:
	var look := EYE.direction_to(AIM)
	var params := PackedFloat32Array([EYE.x, EYE.y, EYE.z, tan(deg_to_rad(31.0)),
			look.x, look.y, look.z, 0.0]).to_byte_array()
	params.append_array(PackedInt32Array([count, sampled, frame, 0]).to_byte_array())
	rd.buffer_update(settings, 0, params.size(), params)
	var start := Time.get_ticks_usec()
	var list := rd.raytracing_list_begin()
	rd.raytracing_list_bind_raytracing_pipeline(list, pipeline)
	rd.raytracing_list_bind_uniform_set(list, bindings, 0)
	rd.raytracing_list_trace_rays(list, 0, sbt, SIZE.x, SIZE.y, 1)
	rd.raytracing_list_end()
	rd.submit()
	rd.sync()
	return (Time.get_ticks_usec() - start) / 1000.0


func _trace() -> bool:
	for count in [32, 128, 256]:
		var reference := PackedFloat32Array()
		var first_error := INF
		for sampled in [0, 1]:
			for i in 4:
				_dispatch(count, sampled, 0)
			var times := []
			for frame in 32:
				times.append(_dispatch(count, sampled, frame if sampled else 0))
				if frame == 0 or frame == 31:
					var name := "ref" if sampled == 0 else "ris%d" % (frame + 1)
					if sampled == 0 and frame == 0:
						continue
					var bytes := rd.buffer_get_data(output)
					if bytes.size() != SIZE.x * SIZE.y * 16:
						return false
					var pixels := bytes.to_float32_array()
					if sampled == 0:
						reference = pixels
					var error := _measure(pixels, reference, "%d_%s" % [count, name])
					if not is_finite(error):
						return false
					if sampled and frame == 0:
						first_error = error
					elif sampled and error >= first_error:
						push_error("Static sampling did not converge")
						return false
			times.sort()
			print("TRACE count=", count, " sampled=", sampled, " median=", times[15], " p95=", times[30])
	return true


func _measure(pixels: PackedFloat32Array, reference: PackedFloat32Array, label: String) -> float:
	var energy := 0.0
	var residual := 0.0
	var blocked := 0.0
	var preview := PackedByteArray()
	preview.resize(SIZE.x * SIZE.y)
	for i in preview.size():
		var base := i * 4
		var exact := reference[base]
		var value := pixels[base]
		var potential := pixels[base + 1]
		if not is_finite(value) or not is_finite(potential) or value < 0.0 or value > potential + 0.0001:
			push_error("Invalid radiance or visibility")
			return INF
		energy += exact * exact
		residual += (value - exact) * (value - exact)
		blocked += potential - exact
		# Identical display curve across all direct-light buffers. Compute errors in linear units.
		preview[i] = roundi(255.0 * sqrt(value / (value + 0.15)))
	if energy <= 0.0 or blocked <= 0.0:
		push_error("Expected both visible and occluded lights")
		return INF
	var image := Image.create_from_data(SIZE.x, SIZE.y, false, Image.FORMAT_L8, preview)
	if image.save_png(directory.path_join(label + ".png")) != OK:
		return INF
	var error := sqrt(residual / energy)
	print("LIGHT ", label, " relative_l2=", error, " mean_blocked=", blocked / preview.size())
	return error


func _native(points: Array, seed_value: int) -> bool:
	var vp := SubViewport.new()
	vp.size = SIZE
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var viewport := vp.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	var island := entry.get_node("Islet")
	island.weather_preset = "sunset"
	island.weather_seed_override = 421
	vp.add_child(entry)
	island.weather.set_physics_process(false)
	island.set_weather("sunset")
	island.weather.set_review_hour(0.0)
	var city: Node3D = island.course.colony.kingdom
	print("PLAY seed=", city._seed)
	if city._seed != seed_value:
		push_error("Use --seed=%d to match the live kingdom" % city._seed)
		return false
	for layer in entry.find_children("*", "CanvasLayer", true, false):
		if layer.layer >= 0:
			layer.hide()
	var cam: Camera3D = island.camera
	cam.set_process(false)
	cam.set_physics_process(false)
	cam.fov = 62.0
	cam.look_at_from_position(city.to_global(EYE), city.to_global(AIM))
	city._update_lamps()
	var fixtures := city.get_node("Surface").find_children("*", "OmniLight3D", false, false)
	var probes: Array[OmniLight3D] = []
	for i in 256:
		var lamp := OmniLight3D.new()
		lamp.visible = false
		lamp.position = points[i]
		lamp.light_energy = 0.35
		lamp.light_color = Surface.EMBER
		lamp.omni_range = 6.0
		city.get_node("Surface").add_child(lamp)
		probes.append(lamp)
	# -1 is the generated fixture set. Zero removes only the new surface lights.
	for i in 90:
		await RenderingServer.frame_post_draw
	for count in [0, -1, 32, 128, 256, 256, 128, 32, -1, 0]:
		for fixture in fixtures:
			fixture.visible = count == -1
		for i in probes.size():
			probes[i].visible = i < count
		for i in 20:
			await RenderingServer.frame_post_draw
		var times := []
		var gpu := []
		for i in 60:
			var start := Time.get_ticks_usec()
			await RenderingServer.frame_post_draw
			times.append((Time.get_ticks_usec() - start) / 1000.0)
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
		times.sort()
		gpu.sort()
		print("NATIVE count=", count, " median=", times[29], " p95=", times[56],
				" viewport_gpu=", gpu[29], " gpu_p95=", gpu[56])
		var path := directory.path_join("native_%d.png" % count)
		if not FileAccess.file_exists(path) and vp.get_texture().get_image().save_png(path) != OK:
			return false
	return true
