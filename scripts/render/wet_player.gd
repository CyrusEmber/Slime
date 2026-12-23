extends CompositorEffect

## Wet paving composite. Reuse Forward+ SSR and supply the screen-reading gel separately.
const MASK := preload("res://assets/shaders/render/wet_player_mask.gdshader")
const HISTORY := [&"even", &"odd"]
const COMPUTE := """#version 450
layout(local_size_x=8, local_size_y=8) in;
layout(set=0,binding=0,rgba16f) uniform image2D scene;
layout(set=0,binding=1) uniform sampler2D depth_image;
layout(set=0,binding=2) uniform sampler2D normals;
layout(set=0,binding=3) uniform sampler2D layer;
layout(set=0,binding=4) uniform sampler2D ssr;
layout(set=0,binding=5) uniform sampler2D levels;
layout(set=0,binding=6) uniform sampler2D previous;
layout(set=0,binding=7,rgba16f) writeonly uniform image2D history;
layout(push_constant,std430) uniform View {
	mat4 reprojection;
	vec4 lens;
	vec4 offset_flags;
	vec4 up_wet;
	vec4 center_radius;
} view;

float linear_z(float z) {
	return view.lens.w / (z + view.lens.z);
}
vec4 project_point(vec3 p) {
	return vec4(p.xy*view.lens.xy + p.z*view.offset_flags.xy, p.z*view.lens.z+view.lens.w, -p.z);
}
vec3 tag_at(ivec2 pixel, ivec2 size) {
	// Internal resolution may differ by one pixel at fractional render scales.
	vec2 uv = (vec2(pixel)+0.5)/vec2(size);
	return texelFetch(layer,ivec2(uv*vec2(textureSize(layer,0))),0).rgb;
}
// Godot stores luminance-compressed, premultiplied hits. Select a narrower
// lobe on smooth wet stone and retain the confidence of the native trace.
vec3 paving(vec2 uv, vec3 p, float rough, float facing, vec3 base, bool writer) {
	if (view.offset_flags.z <= 0.0) return base;
	float level = textureLod(levels,uv,0.0).r*14.0;
	float glossy = 1.0-smoothstep(0.30,0.62,rough);
	vec4 hit = textureLod(ssr,uv,max(0.0,level-2.25*glossy));
	if (hit.a <= 0.035 || glossy <= 0.0) return base;
	vec3 radiance = hit.rgb/max(0.04,1.0-dot(hit.rgb,vec3(0.2126,0.7152,0.0722)));
	radiance /= hit.a;
	vec4 old = view.reprojection*vec4(p,1.0);
	if (view.offset_flags.w > 0.0 && old.w > 0.0) {
		vec2 at = old.xy/old.w*0.5+0.5;
		float motion = length(at-uv);
		if (motion<0.035 && all(greaterThan(at,vec2(0))) && all(lessThan(at,vec2(1)))) {
			vec4 prior = textureLod(previous,at,0.0);
			if (abs(prior.a-old.w) < 0.012+0.009*old.w) {
				vec3 limit = 0.02+0.22*radiance;
				vec3 delta = clamp(prior.rgb-radiance,-limit,limit);
				radiance += delta*0.6*(1.0-smoothstep(0.001,0.035,motion));
			}
		}
	}
	if (writer) imageStore(history,ivec2(gl_GlobalInvocationID.xy)/2,vec4(radiance,-p.z));
	float fresnel = pow(1.0-facing,3.0);
	float strength = smoothstep(0.30,0.95,view.up_wet.w)*glossy*mix(0.10,0.58,fresnel);
	return mix(base,radiance,strength*smoothstep(0.035,0.56,hit.a));
}
void main() {
	ivec2 pixel = ivec2(gl_GlobalInvocationID.xy);
	ivec2 size = imageSize(scene);
	if (any(greaterThanEqual(pixel,size))) return;
	bool writer = ((pixel.x | pixel.y) & 1) == 0;
	if (writer) imageStore(history,pixel/2,vec4(0));
	vec2 uv = (vec2(pixel)+0.5)/vec2(size);
	vec3 tag = tag_at(pixel,size);
	if (tag.g < 0.1 || tag.r > 0.0) return;
	float z = linear_z(texelFetch(depth_image,pixel,0).r);
	if (abs(z - tag.b*32.0/tag.g) > 0.006 + z*0.001) return;
	vec4 nr = texelFetch(normals,pixel,0);
	float rough = min(nr.w,1.0-nr.w)*(255.0/127.0);
	vec3 normal = normalize(nr.xyz*2.0-1.0);
	if (rough > 0.70 || dot(normal,view.up_wet.xyz)<0.86) return;
	vec2 xy = (uv*2.0-1.0 + view.offset_flags.xy) / view.lens.xy;
	vec3 p = vec3(xy,-1.0)*z;
	vec3 eye = normalize(-p);
	vec4 base = imageLoad(scene,pixel);
	base.rgb = paving(uv,p,rough,clamp(dot(normal,eye),0.0,1.0),base.rgb,writer);
	imageStore(scene,pixel,base);
	if (view.center_radius.w <= 0.0) return;
	vec3 ray = reflect(-eye,normal);
	vec3 to_gel = view.center_radius.xyz-p;
	float along = dot(ray,to_gel);
	float radius = view.center_radius.w;
	float lateral = length(to_gel-along*ray);
	if (along <= 0.0 || along > 4.0 || lateral >= radius) return;

	// Rotate the reflected view of the gel into the main camera's view.
	// The virtual eye is the camera mirrored through this paving sample.
	// Preserve the ray's distance to the centre, so a whole strip of rays
	// cannot collapse onto the same visible bottom rim at grazing angles.
	vec3 center = view.center_radius.xyz;
	vec3 virtual_eye = 2.0 * dot(p,normal) * normal;
	vec3 axis = center - virtual_eye;
	float distance_v = length(axis);
	float distance_c = length(center);
	if (distance_v < 0.001 || distance_c <= lateral) return;
	axis /= distance_v;
	vec3 front = center / distance_c;
	float alignment = dot(axis,front);
	if (alignment < -0.99 || dot(ray,axis) <= 0.0) return;
	vec3 impact = distance_v * (ray - axis*dot(ray,axis));
	vec3 turn = cross(axis,front);
	vec3 rotated = impact + cross(turn,impact) + cross(turn,cross(turn,impact)) / (1.0+alignment);
	vec3 source_ray = front * sqrt(max(0.0,dot(center,center)-dot(rotated,rotated))) + rotated;
	vec4 clip = project_point(source_ray);
	if (clip.w <= 0.0) return;
	vec2 hit = clip.xy / clip.w * 0.5 + 0.5;
	vec2 edge = min(hit,1.0-hit);
	float confidence = smoothstep(0.0,0.04,min(edge.x,edge.y));
	if (confidence <= 0.0) return;

	// A water film loses contrast and spreads highlights with distance.
	// Filter coverage together with colour, including misses at the silhouette.
	float film = smoothstep(0.14,0.33,rough);
	float fresnel = pow(1.0-clamp(dot(normal,eye),0.0,1.0),3.0);
	float fade = smoothstep(0.3,0.95,view.up_wet.w)*(1.0-smoothstep(0.30,0.70,rough));
	fade *= exp(-along*mix(0.34,0.77,film))*(1.0-smoothstep(2.4,4.0,along));
	float scale = 0.5*float(size.y)*abs(view.lens.y)/distance_c;
	float width = scale * (0.006 + (0.012+0.45*rough*rough)*along);
	vec2 blur = vec2(0.8,1.3)*max(1.0,width);
	vec3 reflected = vec3(0);
	float taps = 0.0;
	float total = 0.0;
	// A fixed spiral avoids rows of repeated highlights. Compress HDR peaks
	// before filtering so one bright texel cannot dominate a rough reflection.
	const vec3 luma = vec3(0.2126,0.7152,0.0722);
	vec2 direction = vec2(1,0);
	for (int j=0;j<32;j++) {
		float r2 = float(j)*(5.0/32.0);
		vec2 offset = direction*sqrt(r2);
		direction = mat2(-0.737369,0.675490,-0.675490,-0.737369)*direction;
		float weight = exp(-0.42*r2);
		total += weight;
		ivec2 src = ivec2(floor(hit*vec2(size)+blur*offset));
		if (any(lessThan(src,ivec2(0))) || any(greaterThanEqual(src,size))) continue;
		vec3 mark = tag_at(src,size);
		// Only red pixels are safe sources for this in-place composite.
		if (mark.r < 0.1 || linear_z(texelFetch(depth_image,src,0).r) < 32.0*mark.b/mark.r-0.018) continue;
		vec3 sample_color = imageLoad(scene,src).rgb;
		reflected += weight*sample_color/(1.0+dot(sample_color,luma));
		taps += weight;
	}
	if (taps <= 0.0) return;
	reflected /= taps;
	reflected /= max(0.04,1.0-dot(reflected,luma));
	float blend = confidence*fade*mix(0.30,0.62,fresnel)*taps/total;
	imageStore(scene,pixel,vec4(mix(base.rgb,reflected,blend),base.a));
}
"""

var target: SubViewport
var _camera: Camera3D
var _source: MeshInstance3D
var _skin: MeshInstance3D
var _city: Node3D
var _player: Node
var _material: ShaderMaterial
var _mask_camera: Camera3D
var _shader: RID
var _pipeline: RID
var _sampler: RID
var _linear: RID
var _prior_projection := Projection.IDENTITY
var _prior_camera := Transform3D.IDENTITY
var _prior_texture: RID
var _frame := 0
var player_active := false
var scene_dispatches := 0
var history_frames := 0
var _mask: RID
var _center := Vector3.ZERO
var _radius := 0.0
var _wet := 0.0
var dispatches := 0


func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	access_resolved_depth = true
	access_resolved_color = true
	needs_normal_roughness = true
	enabled = false


func setup(island: Node, camera: Camera3D) -> void:
	_camera = camera
	_player = island.course.player_state
	_city = island.course.colony.kingdom
	_material = island._material_library.get_material("outpost_masonry")
	var compositor := camera.compositor
	if not compositor:
		compositor = Compositor.new()
	var effects := compositor.compositor_effects
	effects.append(self)
	compositor.compositor_effects = effects
	camera.compositor = compositor


func _create_target() -> void:
	target = SubViewport.new()
	target.name = "WetPlayerDepth"
	target.own_world_3d = true
	target.use_hdr_2d = true
	target.canvas_cull_mask = 0
	target.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_camera.add_child(target)
	_mask_camera = Camera3D.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	_mask_camera.environment = env
	target.add_child(_mask_camera)
	_source = MeshInstance3D.new()
	_source.material_override = ShaderMaterial.new()
	_source.material_override.shader = MASK
	_source.material_override.set_shader_parameter("gel", true)
	target.add_child(_source)
	var pavement := MultiMeshInstance3D.new()
	var blocks := MultiMesh.new()
	blocks.transform_format = MultiMesh.TRANSFORM_3D
	blocks.mesh = _city.paving_batch.multimesh.mesh
	blocks.instance_count = _city.paving.size()
	for i in blocks.instance_count:
		blocks.set_instance_transform(i, _city.paving[i])
	pavement.multimesh = blocks
	pavement.transform = _city.global_transform
	pavement.material_override = ShaderMaterial.new()
	pavement.material_override.shader = MASK
	target.add_child(pavement)


func advance(scene_enabled: bool, include_player: bool) -> void:
	if scene_enabled and _can_draw():
		if not target:
			_create_target()
		var body := _visible_skin()
		player_active = include_player and body != null
		# Mask the visible skin even in scene-only mode to avoid tinting the character.
		_source.visible = body != null
		if _skin != body:
			_skin = body
			_source.mesh = body.mesh if body else null
			var material := body.material_override as ShaderMaterial if body else null
			_source.material_override.set_shader_parameter("cage_positions",
					material.get_shader_parameter("cage_positions") if material else null)
		if body:
			_source.custom_aabb = body.custom_aabb
		var view := _camera.get_viewport()
		target.size = Vector2i((view.get_visible_rect().size * view.scaling_3d_scale).round())
		_mask_camera.transform = _camera.get_camera_transform()
		_mask_camera.near = _camera.near
		_mask_camera.far = _camera.far
		_mask_camera.fov = _camera.fov
		_mask_camera.keep_aspect = _camera.keep_aspect
		target.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var bounds := body.custom_aabb if player_active else AABB()
		var wetness: Vector3 = _material.get_shader_parameter("weather_history")
		RenderingServer.call_on_render_thread(_publish.bind(target.get_texture().get_rid(),
				bounds.get_center(), bounds.size.length() * 0.5, wetness.x))
		enabled = true
	elif enabled:
		enabled = false
		player_active = false
		RenderingServer.call_on_render_thread(_reset_history)
		target.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_skin = null
		_source.mesh = null
		_source.material_override.set_shader_parameter("cage_positions", null)


func _can_draw() -> bool:
	if not is_instance_valid(_city) or _city.paving.is_empty():
		return false
	if not _city.paving_batch.is_visible_in_tree():
		return false
	if not _camera.current or _camera.projection != Camera3D.PROJECTION_PERSPECTIVE:
		return false
	var weather = _material.get_shader_parameter("weather_history")
	if not weather is Vector3 or weather.x <= 0.30:
		return false
	var eye := _city.to_local(_camera.global_position)
	return absf(eye.x) < 36.0 and absf(eye.y) < 18.0 and eye.z > -19.0 and eye.z < 28.0


func _visible_skin() -> MeshInstance3D:
	if not is_instance_valid(_player.body):
		return null
	var skin := _player.body.get_node_or_null("GelSkin") as MeshInstance3D
	if not skin or not skin.is_visible_in_tree() or not skin.mesh or not (_camera.cull_mask & skin.layers):
		return null
	var center := skin.custom_aabb.get_center()
	var town := _city.to_local(center)
	if absf(town.x) >= 24.0 or town.z <= -5.0 or town.z >= 14.0 or absf(town.y) >= 5.0:
		return null
	var radius := skin.custom_aabb.size.length() * 0.5
	for plane in _camera.get_frustum():
		if plane.distance_to(center) > radius:
			return null
	return skin


func _reset_history() -> void:
	_prior_texture = RID()


func _publish(texture: RID, center: Vector3, radius: float, wetness: float) -> void:
	_mask = texture
	_center = center
	_radius = radius
	_wet = wetness


func _init_gpu(rd: RenderingDevice) -> void:
	var source := RDShaderSource.new()
	source.source_compute = COMPUTE
	var code := rd.shader_compile_spirv_from_source(source)
	if not code.compile_error_compute.is_empty():
		push_error(code.compile_error_compute)
		return
	_shader = rd.shader_create_from_spirv(code)
	_pipeline = rd.compute_pipeline_create(_shader)
	_sampler = rd.sampler_create(RDSamplerState.new())
	var linear := RDSamplerState.new()
	linear.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	linear.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	linear.mip_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	_linear = rd.sampler_create(linear)


func _uniform(index: int, texture: RID) -> RDUniform:
	var u := RDUniform.new()
	u.binding = index
	if index == 0 or index == 7:
		u.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	else:
		u.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
		u.add_id(_linear if index == 4 else _sampler)
	u.add_id(texture)
	return u


func _render_callback(_type: int, data: RenderData) -> void:
	var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
	if not buffers or not _mask.is_valid() or buffers.get_view_count() != 1:
		return
	var rd := RenderingServer.get_rendering_device()
	if not _pipeline.is_valid():
		_init_gpu(rd)
	if not _pipeline.is_valid() or not buffers.has_texture(&"forward_clustered", &"normal_roughness"):
		return
	var mask := RenderingServer.texture_get_rd_texture(_mask)
	if not mask.is_valid():
		return
	var size := buffers.get_internal_size()
	var normals := buffers.get_texture_slice(&"forward_clustered", &"normal_roughness", 0, 0, 1, 1)
	# Forward+ exposes the same compressed hit chain at both SSR resolutions.
	var has_ssr := buffers.has_texture(&"rb_ssr", &"ssr") and buffers.has_texture(&"rb_ssr", &"mip_level")
	var hits := normals
	var levels := normals
	if has_ssr:
		var mips := buffers.get_texture_format(&"rb_ssr", &"ssr").mipmaps
		hits = buffers.get_texture_slice(&"rb_ssr", &"ssr", 0, 0, 1, mips)
		levels = buffers.get_texture_slice(&"rb_ssr", &"mip_level", 0, 0, 1, 1)
	var usage := RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
	for key in HISTORY:
		if not buffers.has_texture(&"wet_street", key):
			buffers.create_texture(&"wet_street", key, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT,
					usage, RenderingDevice.TEXTURE_SAMPLES_1, (size + Vector2i.ONE) / 2, 1, 1, false, false)
	var prior := buffers.get_texture_slice(&"wet_street", HISTORY[1 - _frame], 0, 0, 1, 1)
	var output := buffers.get_texture_slice(&"wet_street", HISTORY[_frame], 0, 0, 1, 1)
	var uniforms: Array[RDUniform] = [_uniform(0, buffers.get_color_layer(0)), _uniform(1, buffers.get_depth_layer(0)),
			_uniform(2, normals), _uniform(3, mask), _uniform(4, hits), _uniform(5, levels),
			_uniform(6, prior), _uniform(7, output)]
	var set_rid := UniformSetCacheRD.get_cache(_shader, 0, uniforms)
	if not set_rid.is_valid():
		return
	var camera := data.get_render_scene_data()
	var transform := camera.get_cam_transform().affine_inverse()
	var center := transform * _center
	var up := transform.basis.y
	var proj := camera.get_cam_projection()
	var pose := camera.get_cam_transform()
	var reuse := prior == _prior_texture and _prior_camera.origin.distance_to(pose.origin) < 0.6 \
			and _prior_camera.basis.z.dot(pose.basis.z) > 0.98 and proj == _prior_projection
	var prev := _prior_projection * Projection(_prior_camera.affine_inverse() * pose)
	var params := PackedVector4Array([prev.x, prev.y, prev.z, prev.w,
			Vector4(proj.x.x, proj.y.y, proj.z.z, proj.w.z),
			Vector4(proj.z.x, proj.z.y, float(has_ssr), float(reuse)),
			Vector4(up.x, up.y, up.z, _wet), Vector4(center.x, center.y, center.z, _radius)])
	var list := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(list, _pipeline)
	rd.compute_list_bind_uniform_set(list, set_rid, 0)
	rd.compute_list_set_push_constant(list, params.to_byte_array(), 128)
	rd.compute_list_dispatch(list, ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
	rd.compute_list_end()
	_prior_projection = proj
	_prior_camera = pose
	_prior_texture = output if has_ssr else RID()
	_frame = 1 - _frame
	if has_ssr:
		scene_dispatches += 1
		if reuse:
			history_frames += 1
	if _radius > 0.0:
		dispatches += 1


func release() -> void:
	if _sampler.is_valid():
		var rd := RenderingServer.get_rendering_device()
		rd.free_rid(_sampler)
		rd.free_rid(_linear)
		rd.free_rid(_pipeline)
		rd.free_rid(_shader)
