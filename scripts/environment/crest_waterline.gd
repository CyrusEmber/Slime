extends RefCounted
## SurfaceRenderer.Displaced.cs and Mask.shader, Water Surface Data pass.
## Rasterize the interior patch into a signed R32F target before the scene.

const TEXEL := 0.0125
const GEOMETRY := preload("res://assets/shaders/environment/crest_geometry.gdshaderinc")
const VERTEX_SOURCE := """#version 450
layout(set=0, binding=0) uniform sampler2DArray crest_displacement;
layout(push_constant, std430) uniform Params {
	vec2 crest_center;
	vec2 line_center;
	vec2 eye;
	float crest_base_scale;
	float crest_mesh_alpha;
	float crest_mesh_density;
	float crest_lod_black_point;
	float crest_last_pair;
	float width;
};
const float water_level = 0.0;
layout(location=0) out float height;
%s
void main() {
	int stride = int(crest_mesh_density) * 2 + 1;
	vec2 vertex = vec2(gl_VertexIndex %% stride, gl_VertexIndex / stride) / crest_mesh_density - 1.0;
	vec2 rest;
	vec3 cascade_info, normal;
	vec3 p = displace_vertex(vertex, vec2(0.0), 0.0, eye, rest, cascade_info, normal);
	height = p.y;
	gl_Position = vec4(2.0 * (p.xz - line_center) / width, 0.5, 1.0);
}
"""
const FRAGMENT_SOURCE := """#version 450
layout(location=0) in float height;
layout(location=0) out float value;
void main() { value = height; }
"""

var texture := Texture2DRD.new()
var _rd: RenderingDevice
var _side := 0
var _shader := RID()
var _sampler := RID()
var _uniforms := RID()
var _indices := RID()
var _array := RID()
var _pipeline := RID()
var _buffer := RID()
var _height := RID()


func setup(displacement: RID, density: int) -> bool:
	_rd = RenderingServer.get_rendering_device()
	var source := RDShaderSource.new()
	source.source_vertex = VERTEX_SOURCE % GEOMETRY.code
	source.source_fragment = FRAGMENT_SOURCE
	var spirv := _rd.shader_compile_spirv_from_source(source)
	if not spirv.compile_error_vertex.is_empty() or not spirv.compile_error_fragment.is_empty():
		push_error(spirv.compile_error_vertex + spirv.compile_error_fragment)
		return false
	_shader = _rd.shader_create_from_spirv(spirv)
	var state := RDSamplerState.new()
	state.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	state.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	_sampler = _rd.sampler_create(state)
	var binding := RDUniform.new()
	binding.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	binding.binding = 0
	binding.add_id(_sampler)
	binding.add_id(displacement)
	_uniforms = _rd.uniform_set_create([binding], _shader, 0)
	var mesh := preload("res://scripts/environment/crest_mesh.gd").new()
	var indices := mesh.interior_indices(density)
	_indices = _rd.index_buffer_create(indices.size(), RenderingDevice.INDEX_BUFFER_FORMAT_UINT32, indices.to_byte_array())
	_array = _rd.index_array_create(_indices, 0, indices.size())
	return _uniforms.is_valid() and _array.is_valid()


func _resize(side: int) -> void:
	if _height.is_valid():
		texture.texture_rd_rid = RID()
		_rd.free_rid(_buffer)
		_rd.free_rid(_height)
	var format := RDTextureFormat.new()
	format.width = side
	format.height = side
	format.format = RenderingDevice.DATA_FORMAT_R32_SFLOAT
	format.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_COLOR_ATTACHMENT_BIT \
			| RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	_height = _rd.texture_create(format, RDTextureView.new())
	_buffer = _rd.framebuffer_create([_height])
	if not _pipeline.is_valid():
		var raster := RDPipelineRasterizationState.new()
		raster.cull_mode = RenderingDevice.POLYGON_CULL_BACK
		var blend := RDPipelineColorBlendState.new()
		blend.attachments = [RDPipelineColorBlendStateAttachment.new()]
		_pipeline = _rd.render_pipeline_create(_shader, _rd.framebuffer_get_format(_buffer),
				RenderingDevice.INVALID_ID, RenderingDevice.RENDER_PRIMITIVE_TRIANGLES, raster,
				RDPipelineMultisampleState.new(), RDPipelineDepthStencilState.new(), blend)
	texture.texture_rd_rid = _height
	_side = side


func draw(side: int, parameters: PackedByteArray) -> void:
	if side != _side:
		_resize(side)
	var list := _rd.draw_list_begin(_buffer, RenderingDevice.DRAW_CLEAR_COLOR_0, PackedColorArray([Color.BLACK]))
	_rd.draw_list_bind_render_pipeline(list, _pipeline)
	_rd.draw_list_bind_uniform_set(list, _uniforms, 0)
	_rd.draw_list_bind_index_array(list, _array)
	_rd.draw_list_set_push_constant(list, parameters, parameters.size())
	_rd.draw_list_draw(list, true, 1)
	_rd.draw_list_end()


func close() -> void:
	texture.texture_rd_rid = RID()
	for rid in [_buffer, _height, _pipeline, _array, _indices, _uniforms, _sampler, _shader]:
		if rid.is_valid():
			_rd.free_rid(rid)
