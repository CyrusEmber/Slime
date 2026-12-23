extends CompositorEffect
## Sparse opaque depth observations for scheduling water presentation only.
## A missing sample or a changed camera always selects the full path.
const SOURCE := """#version 450
layout(local_size_x=8, local_size_y=8) in;
layout(set=0,binding=0) uniform sampler2D depth;
layout(set=0,binding=1,std430) buffer Result { uint nearest; };
layout(push_constant,std430) uniform View { mat4 inverse_projection; vec4 up; } p;
void main(){
	vec2 uv=(vec2(gl_GlobalInvocationID.xy)+0.5)/vec2(64,40);
	float z=textureLod(depth,uv,0.0).r;
	vec4 v=p.inverse_projection*vec4(uv*2.0-1.0,z,1.0);
	float drop=-dot(p.up.xyz,v.xyz);
	if(drop>0.0 && drop>=p.up.w*v.w){
		float distance_m=p.up.w*length(v.xyz)/drop;
		atomicMin(nearest,uint(distance_m*100.0));
	}
}
"""
const HIDDEN := 0x7fffffff
const FAR_CM := 8000
const SAMPLE_FRAMES := 6
# Intervals in sixtieths of a second. Keep checking visibility between publications.
const DISTANT_INTERVAL := 2
const HIDDEN_INTERVAL := 60
var _rd: RenderingDevice
var _program := RID()
var _pipeline := RID()
var _sampler := RID()
var _result := RID()
var _last_frame := -100
var _attached: Compositor
var _owns_compositor := false
var _camera: Camera3D
var _generation := 0
var _observations := 0
var _hidden_observations := 0
var _distance := 0
var _received := -100
var _pending := -1
var _upper := 0.0
var _pose := Transform3D.IDENTITY
var _projection := Projection.IDENTITY
var _water_y := 0.0


func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_PRE_TRANSPARENT
	access_resolved_depth = true


func detach() -> void:
	if not _attached:
		return
	# RT temporarily copies the camera's effects. Remove the probe from both
	# the active copy and the original so neither can resurrect a stale probe.
	_remove_from(_attached)
	if is_instance_valid(_camera):
		if _camera.compositor != _attached:
			_remove_from(_camera.compositor)
		elif _owns_compositor and _attached.compositor_effects.is_empty():
			_camera.compositor = null
	_camera = null
	_attached = null
	_owns_compositor = false
	_generation += 1
	_reset_observations()
	_last_frame = -100


func _remove_from(compositor: Compositor) -> void:
	if compositor and compositor.compositor_effects.has(self):
		var effects := compositor.compositor_effects
		effects.erase(self)
		compositor.compositor_effects = effects


func interval(camera: Camera3D, upper_water: float) -> int:
	if _camera != camera or not camera.compositor or not camera.compositor.compositor_effects.has(self):
		detach()
		_camera = camera
		_owns_compositor = camera.compositor == null
		_attached = Compositor.new() if _owns_compositor else camera.compositor
		var effects := _attached.compositor_effects
		effects.append(self)
		_attached.compositor_effects = effects
		if _owns_compositor:
			camera.compositor = _attached
	var pose := camera.get_camera_transform()
	var projection := camera.get_camera_projection()
	if absf(upper_water - _water_y) > 0.05 or _projection != projection \
			or pose.origin.distance_to(_pose.origin) > 0.25 or pose.basis.z.dot(_pose.basis.z) < 0.9998 \
			or pose.basis.y.dot(_pose.basis.y) < 0.9998:
		_pose = pose
		_projection = projection
		_water_y = upper_water
		_generation += 1
		_reset_observations()
	var frame := Engine.get_process_frames()
	if frame - _last_frame >= SAMPLE_FRAMES:
		_last_frame = frame
		RenderingServer.call_on_render_thread(_request.bind(_generation, upper_water))
	return _cadence(frame)


func _reset_observations() -> void:
	_observations = 0
	_hidden_observations = 0


func _cadence(frame: int) -> int:
	if _observations < 2 or frame - _received > 15:
		return 1
	return HIDDEN_INTERVAL if _hidden_observations >= 2 else DISTANT_INTERVAL


func _request(generation: int, upper: float) -> void:
	_pending = generation
	_upper = upper


func _render_callback(_type: int, data: RenderData) -> void:
	if _pending < 0:
		return
	var token := _pending
	_pending = -1
	var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
	if not buffers or buffers.get_view_count() != 1:
		return
	if not _rd:
		_rd = RenderingServer.get_rendering_device()
		var src := RDShaderSource.new()
		src.source_compute = SOURCE
		var code := _rd.shader_compile_spirv_from_source(src)
		if not code.compile_error_compute.is_empty():
			push_error(code.compile_error_compute)
			return
		_program = _rd.shader_create_from_spirv(code)
		_pipeline = _rd.compute_pipeline_create(_program)
		_sampler = _rd.sampler_create(RDSamplerState.new())
		_result = _rd.storage_buffer_create(4)
	if not _pipeline.is_valid() or not _result.is_valid():
		return
	var view := data.get_render_scene_data()
	var pose := view.get_cam_transform()
	var height := pose.origin.y - _upper
	if height <= 0:
		return
	var inv := view.get_cam_projection().inverse()
	var values := PackedVector4Array([inv.x, inv.y, inv.z, inv.w,
			Vector4(pose.basis.x.y, pose.basis.y.y, pose.basis.z.y, height)])
	var depth := RDUniform.new()
	depth.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	depth.add_id(_sampler)
	depth.add_id(buffers.get_depth_layer(0))
	var result := RDUniform.new()
	result.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	result.binding = 1
	result.add_id(_result)
	var bindings := UniformSetCacheRD.get_cache(_program, 0, [depth, result])
	if not bindings.is_valid():
		return
	_rd.buffer_update(_result, 0, 4, PackedInt32Array([HIDDEN]).to_byte_array())
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	_rd.compute_list_bind_uniform_set(list, bindings, 0)
	_rd.compute_list_set_push_constant(list, values.to_byte_array(), 80)
	_rd.compute_list_dispatch(list, 8, 5, 1)
	_rd.compute_list_end()
	_rd.buffer_get_data_async(_result, _receive.bind(token))


func _receive(bytes: PackedByteArray, token: int) -> void:
	if bytes.size() == 4:
		_accept.call_deferred(bytes.decode_s32(0), token)


func _accept(distance_cm: int, token: int) -> void:
	if token != _generation:
		return
	var frame := Engine.get_process_frames()
	# A far sighting can justify 30 Hz but never counts as occlusion.
	# Refresh immediately on the first sighting after a hidden interval.
	if frame - _received > 15 or (_hidden_observations >= 2 and distance_cm != HIDDEN):
		_reset_observations()
	_received = frame
	_hidden_observations = _hidden_observations + 1 if distance_cm == HIDDEN else 0
	_distance = distance_cm
	_observations = _observations + 1 if distance_cm >= FAR_CM else 0


func close() -> void:
	detach()
	RenderingServer.call_on_render_thread(_release)


func _release() -> void:
	for rid in [_pipeline, _program, _sampler, _result]:
		if rid.is_valid():
			_rd.free_rid(rid)
