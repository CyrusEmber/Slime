#[compute]
#version 450
// Slime only. The beach solution is read-only. History never feeds the solver.
layout(local_size_x=8,local_size_y=8) in;
layout(set=0,binding=0) uniform sampler2D liquid;
layout(set=0,binding=1) uniform sampler2D oceanGround;
layout(set=0,binding=2,rgba32f) uniform image2D shore;
layout(set=0,binding=3) uniform sampler2D streamLiquid;
layout(push_constant,std430) uniform Settings {
	float elapsed;
	float reset;
	float enabled;
	float river;
	vec4 stream;
} p;

void main(){
	ivec2 pixel=ivec2(gl_GlobalInvocationID.xy);
	if(any(greaterThanEqual(pixel,imageSize(shore)))) return;
	if(p.enabled==0.0 || (p.river==0.0 && texelFetch(oceanGround,pixel,0).y==0.0)){
		imageStore(shore,pixel,vec4(0));
		return;
	}
	vec4 q=texelFetch(liquid,pixel,0);
	vec2 coord=(vec2(pixel)+0.5)/vec2(imageSize(shore))-0.5;
	bool stream=false;
	if(p.stream.z>0.0 && texelFetch(oceanGround,pixel,0).x>0.0){
		vec2 local=(coord*p.stream.w-p.stream.xy)/p.stream.z;
		if(all(lessThanEqual(abs(local),vec2(0.5-2.0/p.stream.z)))){
			vec4 run=textureLod(streamLiquid,local+0.5,0.0);
			stream=run.x>=0.001;
			if(stream) q=run;
		}
	}
	float prior=p.reset>0.0?0.0:imageLoad(shore,pixel).z;
	float wet=max(smoothstep(0.001,0.008,q.x),prior*exp(-0.65*p.elapsed));
	vec2 offset=abs((vec2(pixel)+0.5)/vec2(imageSize(shore))-0.5);
	float alpha=(1.0-smoothstep(0.45,0.5,max(offset.x,offset.y)))*q.w;
	imageStore(shore,pixel,vec4(q.x,0.0,wet,(stream || p.river>0.0)?1.0:alpha));
}
