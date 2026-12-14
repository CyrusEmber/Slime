#[compute]
#version 450
layout(local_size_x=32) in;
layout(set=0,binding=0) uniform sampler2DArray field;
layout(set=0,binding=1) uniform sampler2D impacts;
layout(set=0,binding=2) uniform sampler2D flow;
layout(set=0,binding=3) uniform sampler2D bed;
layout(set=0,binding=4,std430) buffer Requests { vec4 data[]; };
layout(push_constant,std430) uniform Settings {
	vec4 rect;
	vec4 state; // level, extent, active depth, active flow
	vec4 tiles;
	vec4 drift; // current XZ, request count, local activity
} p;

float level_at(vec2 pos) {
	float d = p.state.x - textureLod(bed,pos/p.state.y+0.5,0.0).r;
	vec2 uv = (pos-p.rect.xy)/p.rect.zw;
	vec3 shift = vec3(0);
	vec2 xz = pos;
	for (int n=0; n<2; n++) {
		shift = vec3(0);
		for (int j=0; j<2; j++)
			shift += textureLod(field,vec3(fract(xz/p.tiles[j]),float(j)),0.0).xyz;
		shift *= smoothstep(0.05,0.45,d);
		xz = pos-shift.xz;
	}
	if (p.drift.w>0.0 && all(greaterThanEqual(uv,vec2(0))) && all(lessThan(uv,vec2(1)))) {
		shift.y += (textureLod(impacts,uv,0.0).g-0.5)*0.256*smoothstep(0.045,0.25,d);
		if (p.tiles.z>0.0) {
			vec2 edge=min(uv,1.0-uv);
			float blend=smoothstep(0.0,0.08,min(edge.x,edge.y))*(1.0-smoothstep(0.17,0.38,d));
			float column=textureLod(flow,uv,0.0).x;
			shift.y=mix(shift.y,column+max(0.0,-d)*smoothstep(0.0,0.001,column),blend);
		}
	}
	return shift.y;
}

void main() {
	int i=int(gl_GlobalInvocationID.x);
	if (i>=int(p.drift.z)) return;
	vec4 query=data[i*2];
	vec2 at=query.xy;
	float r=query.z;
	float left=level_at(at-vec2(r,0)), right=level_at(at+vec2(r,0));
	float back=level_at(at-vec2(0,r)), front=level_at(at+vec2(0,r));
	float y=(left+right+front+back+2.0*level_at(at))/6.0;
	vec2 grad=vec2(right-left,front-back)/(2.0*r);
	vec2 uv=(at-p.rect.xy)/p.rect.zw;
	float d=p.state.x-textureLod(bed,at/p.state.y+0.5,0.0).r;
	vec2 velocity=p.drift.xy;
	if (p.state.w>0.0 && all(greaterThanEqual(uv,vec2(0))) && all(lessThan(uv,vec2(1)))) {
		vec3 q=textureLod(flow,uv,0).xyz;
		vec2 edge=min(uv,1.0-uv);
		float weight=smoothstep(0.0,0.08,min(edge.x,edge.y));
		velocity=mix(velocity,q.yz/max(0.025,min(d,p.state.z)+q.x),weight);
	}
	data[i*2]=vec4(y,grad,d);
	data[i*2+1]=vec4(velocity,0,0);
}
