#[compute]
#version 450
// Copy composed fields into GPU textures shared with the island surface.
layout(local_size_x=8,local_size_y=8) in;
layout(set=0,binding=0,std430) readonly buffer Params { vec4 cfg[]; };
layout(set=0,binding=1,std430) readonly buffer Fields { vec4 field[]; };
layout(set=0,binding=2,rgba16f) uniform writeonly image2DArray shape;
layout(set=0,binding=3,rgba16f) uniform writeonly image2DArray absorption;
layout(set=0,binding=4,rgba16f) uniform writeonly image2DArray scattering;
layout(set=0,binding=5,rgba16f) uniform writeonly image2DArray albedo;
layout(set=0,binding=6,rg16f) uniform writeonly image2DArray flow_map;
layout(set=0,binding=7,r16f) uniform writeonly image2DArray foam_map;

vec4 read_field(int layer,ivec3 p) {
	int n=int(cfg[layer].x);
	ivec2 cell=clamp(p.xy,ivec2(0),ivec2(n-1));
	return field[int(cfg[layer].y)+(p.z*n+cell.y)*n+cell.x];
}

vec4 at_world(int layer,vec2 at,int slice){
	if(cfg[layer].w==0.0) return layer==6 || layer==7 ? cfg[363+layer] : vec4(0);
	vec4 g=cfg[11+layer*15+slice];
	return read_field(layer,ivec3(ivec2((at-g.xy+0.5*g.w)/g.z),slice));
}

vec4 surface_offset(ivec3 p){
	vec4 offset=read_field(4,p);
	offset.y+=offset.w;
	return offset;
}
void main(){
	ivec3 p=ivec3(gl_GlobalInvocationID);
	// Keep native cascade grids. Nearest replication onto the wave grid
	// creates plateaus and steep jumps before the surface's linear lookup.
	if(all(lessThan(p,imageSize(flow_map)))){
		imageStore(flow_map,p,cfg[2].w>0.0?read_field(2,p):vec4(0));
	}
	if(all(lessThan(p,imageSize(foam_map)))){
		imageStore(foam_map,p,cfg[5].w>0.0?read_field(5,p):vec4(0));
	}
	if(any(greaterThanEqual(p,imageSize(shape)))) return;
	imageStore(shape,p,surface_offset(p));
	// Constant fields use a single texel per slice. Only its owning lane
	// writes it, preserving the same half-float conversion and filtering.
	bool write_a=all(lessThan(p,imageSize(absorption)));
	bool write_s=all(lessThan(p,imageSize(scattering)));
	bool write_paint=all(lessThan(p,imageSize(albedo)));
	if(!write_a && !write_s && !write_paint) return;
	vec4 grid=cfg[11+4*15+p.z];
	vec2 at=grid.xy+(vec2(p.xy)+0.5)*grid.z-0.5*grid.w;
	vec2 shadow=at_world(10,at,p.z).xy;
	if(write_a) imageStore(absorption,p,vec4(at_world(6,at,p.z).rgb,shadow.x));
	if(write_s) imageStore(scattering,p,vec4(at_world(7,at,p.z).rgb,shadow.y));
	if(!write_paint) return;
	vec4 paint=at_world(9,at,p.z);
	if(at_world(8,at,p.z).x>=0.5) paint.a=-1.0;
	imageStore(albedo,p,paint);
}
