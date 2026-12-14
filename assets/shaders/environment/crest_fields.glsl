#[compute]
#version 450
// One dispatch per layer. Persistent layers publish before the next step.
// The reference provider uses float4 buffers so fields can be inspected directly.
layout(local_size_x=8,local_size_y=8) in;
layout(set=0,binding=0,std430) readonly buffer Parameters { vec4 cfg[]; };
layout(set=0,binding=1,std430) buffer Fields { vec4 field[]; };
layout(set=0,binding=2,std430) buffer History { vec4 history[]; };
layout(set=0,binding=3,std430) readonly buffer Spectrum { vec4 fft[]; };
layout(set=0,binding=4,std430) buffer Requests { vec4 query[]; };
layout(set=0,binding=5,std430) buffer Inputs { vec4 maps[]; };
layout(set=0,binding=6,std430) buffer Scratch { vec4 blur[]; };
layout(set=0,binding=7) uniform sampler2D light_visibility;
layout(set=0,binding=8,rgba32f) uniform writeonly image2DArray incoming;
layout(set=0,binding=9) uniform sampler2D beach;
layout(set=0,binding=10) uniform sampler2D shore;
layout(set=0,binding=11) uniform sampler2D liquid;
layout(set=0,binding=12) uniform sampler2D previousFlow;
layout(set=0,binding=13) uniform sampler2D streamLiquid;
layout(set=0,binding=14) uniform sampler2D streamHeight;
layout(set=0,binding=15) uniform sampler2D streamFlow;
layout(push_constant,std430) uniform Pass {
	ivec4 pass; // layer, slice (-1 for all), mode, first step
	ivec4 sizes; // slices, FFT resolution, sphere count, query count
	vec4 clock; // dt, time, gravity, water level
	vec4 view; // center XZ, scale, scale blend
	vec4 state; // source LOD shift, prewarm, foam filter, wave attenuation depth
	vec4 substep; // seconds from this input sample to the end of the frame
	ivec4 overlap; // inclusive foam history bounds in the last slice
	vec4 viewpoint; // previous XZ, contact view index (zero for rendering), local stream parameter index
} p;
const float TAU=6.28318530718;
const int DEPTH=0, LEVEL=1, FLOW=2, DYNAMIC=3, WAVES=4, FOAM=5, ABSORB=6, SCATTER=7, CLIP=8, ALBEDO=9, SHADOW=10;
bool inStream(vec2 at);
bool separateDynamic(){return cfg[363+DYNAMIC].w>0.0;}
float sat(float x){return clamp(x,0.0,1.0);}
int sizeOf(int layer){return int(cfg[layer].x);}
bool enabled(int layer){return cfg[layer].w>0.0;}
vec4 grid(int layer,int slice,bool old){
	bool previous=old && p.pass.w!=0;
	if(p.viewpoint.z>0.0){
		vec2 center=previous?p.viewpoint.xy:p.view.xy;
		float width=4.0*p.view.z*float(1<<slice);
		float dx=width/float(sizeOf(layer));
		return vec4(floor(center/dx)*dx,dx,width);
	}
	return cfg[11+15*layer+slice+(previous?165:0)];
}
int address(int layer,int slice,ivec2 cell,bool old){
	int n=sizeOf(layer);
	return int(old?cfg[layer].z:cfg[layer].y)+(slice*n+cell.y)*n+cell.x;
}
vec4 readAt(int layer,int slice,ivec2 cell,bool old){
	cell=clamp(cell,ivec2(0),ivec2(sizeOf(layer)-1));
	int i=address(layer,slice,cell,old);
	if(layer==WAVES && p.pass.z==-3) return blur[i-int(cfg[WAVES].y)];
	return old?history[i]:field[i];
}
vec4 sampleGrid(int layer,int slice,vec2 at,bool old){
	if (!enabled(layer)) return layer==DEPTH?vec4(-65504.0,65504.0,0,0):vec4(0);
	vec4 g=grid(layer,slice,old);
	vec2 uv=(at-g.xy)/g.w+0.5;
	if (old && any(greaterThan(abs(uv-0.5),vec2(0.5)))) {
		// Cascade.hlsl SampleOverflow only tries the adjacent coarser slice.
		if((layer==FOAM || layer==SHADOW) && slice+1<p.sizes.x){
			slice++;
			g=grid(layer,slice,true);
			uv=(at-g.xy)/g.w+0.5;
		}
		if(any(greaterThan(abs(uv-0.5),vec2(0.5)))) return vec4(0);
	}
	vec2 pos=uv*float(sizeOf(layer))-0.5;
	ivec2 c=ivec2(floor(pos));
	vec2 f=fract(pos);
	return mix(mix(readAt(layer,slice,c,old),readAt(layer,slice,c+ivec2(1,0),old),f.x),
		mix(readAt(layer,slice,c+ivec2(0,1),old),readAt(layer,slice,c+1,old),f.x),f.y);
}
vec4 getField(int layer,int s,vec2 at){return sampleGrid(layer,s,at,false);}
float depthAt(int s,vec2 at){
	return p.clock.w-getField(DEPTH,s,at).x+getField(LEVEL,s,at).x;
}
// Optional per-layer world-space input maps supplied by the host.
vec4 inputAt(int layer,vec2 at){
	if(layer==SHADOW && p.substep.y>0.0){
		vec2 coords=(at-p.view.xy)/p.substep.y+0.5;
		if(any(greaterThan(abs(coords-0.5),vec2(0.5)))) return vec4(1,1,0,0);
		float sun=textureLod(light_visibility,coords,0.0).r;
		return vec4(sun,sun,0,1);
	}
	vec4 map=cfg[378+layer];
	vec2 uv=(at-map.xy)/max(1e-6,map.z)+0.5;
	int n=int(map.w);
	if (n==0 || any(greaterThan(abs(uv-0.5),vec2(0.5)))) return cfg[363+layer];
	ivec2 pixel=clamp(ivec2(uv*n),ivec2(0),ivec2(n-1));
	return maps[int(cfg[389+layer].x)+pixel.y*n+pixel.x];
}
// Only the island supplies a topology raster. Never interpolate categorical IDs.
bool islandBed(){return cfg[363].w<0.0;}
bool hasOwners(){return cfg[363].w< -1.5;}
float ownerAt(vec2 at){return hasOwners()?inputAt(DEPTH,at).z:1.0;}
vec4 forcingAt(vec2 at){
	vec4 f=inputAt(FLOW,at);
	if(f.z<0.0) return ownerAt(at)==1.0?vec4(cfg[365].xy,1,1):vec4(0,0,0,1);
	return f;
}
float profile(float x){
	float t=x*x;
	return x/(1.0+t*t*t);
}
float acceleration(int s,vec2 at,float wl,float owner){
	float a=0.0;
	for (int j=0;j<p.sizes.z;j++){
		vec4 body=cfg[400+4*j], motion=cfg[401+4*j], params=cfg[402+4*j], travel=cfg[403+4*j];
		if(travel.z*body.z<grid(DYNAMIC,s,false).z || motion.w<=0.0) continue;
		if(hasOwners() && owner!=travel.w) continue;
		vec2 offset=at-body.xy+travel.xy*(p.substep.x-params.x);
		if(length(offset)>4.0*body.z) continue;
		vec2 relative=motion.xz-getField(FLOW,s,body.xy).xy;
		float r=length(offset), d=r-body.z;
		vec2 normal=r>0.0001?offset/r:vec2(1,0);
		float force=-motion.y*params.y*profile(1.67*d/wl);
		if (d>0.0 || d< -params.z*body.z)
			force+=dot(normal,relative)*profile(1.43*d/wl)*(d<0.0?params.w:1.0);
		a+=0.2*body.w*motion.w*force/wl;
	}
	return a;
}
vec4 advanceWave(int s,int prev,vec2 at,vec2 flow,float dt){
	vec4 target=grid(DYNAMIC,s,false);
	float dx=target.z;
	// SphereWaterInteraction runs on the destination cascade after propagation.
	vec2 edgeNow=0.5-abs(at-target.xy)/target.w;
	float inputWeight=sat(min(edgeNow.x,edgeNow.y)*10.0);
	float owner=ownerAt(at);
	float impulse=dt*inputWeight*acceleration(s,at,2.0*dx,owner);
	int sourceSlice=s+int(p.state.x);
	float depth=depthAt(s,at);
	if(hasOwners()){
		// Coarse cells must not bridge an unresolved strip of land.
		if(owner==0.0 || abs(inputAt(DEPTH,at).y)<dx || ownerAt(at-flow*dt)!=owner) return vec4(0);
	}
	if (depth<=0.0 || sourceSlice<0 || sourceSlice>=p.sizes.x) return vec4(0,impulse,0,0);
	vec4 source=grid(DYNAMIC,prev,true);
	vec2 pos=at-flow*dt;
	vec2 edge=0.5-abs(pos-source.xy)/source.w;
	float feather=sat(min(edge.x,edge.y)*10.0);
	vec2 q=sampleGrid(DYNAMIC,prev,pos,true).xy;
	vec2 h=vec2(source.z,0.0);
	float lap=sampleGrid(DYNAMIC,prev,pos-h,true).x+sampleGrid(DYNAMIC,prev,pos+h,true).x
		+sampleGrid(DYNAMIC,prev,pos-h.yx,true).x+sampleGrid(DYNAMIC,prev,pos+h.yx,true).x-4.0*q.x;
	vec4 settings=cfg[358];
	float c=min(sqrt(2.0*dx*p.clock.z*settings.z/TAU),settings.y*dx/max(dt,1e-8));
	float fade=mix(0.95,1.0,feather);
	q.y=(q.y+dt*c*c*lap/(dx*dx))*(1.0-sat(settings.x*dt))*fade;
	q.x=(q.x+q.y*dt)*fade*(1.0-settings.w*(1.0-sat(depth/dx))*2.0*dt);
	q.y+=impulse;
	if (any(isnan(q)) || any(isinf(q))) q=vec2(0);
	return vec4(q,0,0);
}
vec3 sampleFFT(int slice,vec2 pos,int n,int offset){
	vec2 uv=fract(pos)*float(n)-0.5;
	ivec2 a=(ivec2(floor(uv))+n)%n, b=(a+1)%n;
	vec2 f=fract(uv);
	int row=offset+slice*n*n;
	return mix(mix(fft[row+a.y*n+a.x],fft[row+a.y*n+b.x],f.x),
		mix(fft[row+b.y*n+a.x],fft[row+b.y*n+b.x],f.x),f.y).xyz;
}
// Gerstner.compute. Evaluate the snapped modes at the composition point.
vec3 swell(int base, int k, vec2 at, float fade){
	vec4 span=cfg[base+k];
	vec3 result=vec3(0);
	for(int i=int(span.x);i<int(span.y);i+=2){
		vec4 wave=cfg[base+i],amp=cfg[base+i+1];
		vec2 phase=dot(wave.xy,at)+amp.zw+vec2(-1,1)*wave.z*p.clock.y;
		result.xz+=normalize(wave.xy)*wave.w*dot(amp.xy,sin(phase));
		result.y+=dot(amp.xy,cos(phase));
	}
	return result*span.z*mix(1.0,fade,span.w*cfg[343].z);
}
vec3 ambient(int s,vec2 at,float dx){
	if (p.sizes.y==0) return vec3(0);
	vec3 sum=vec3(0);
	float depth=depthAt(s,at);
	float transition=2.0*grid(WAVES,p.sizes.x-1,false).z;
	for(int k=0;k<16;k++){
		float width=0.5*float(1<<k);
		float wl=width/(8.0*cfg[343].w);
		if(wl<2.0*dx) continue;
		float weight=cfg[343].x;
		if(wl>=transition){
			if(s<p.sizes.x-2) continue;
			weight*=s==p.sizes.x-1?p.view.w:1.0-p.view.w;
		} else if(wl>=4.0*dx) continue;
		float fade=sat(2.0*depth/(wl*1.5*cfg[343].w));
		if(p.state.w<1000.0) fade=mix(fade,1.0,sat(depth/max(p.state.w,0.0001)));
		float attenuation=cfg[343].y*cfg[343].z*cfg[344+min(13,k)].w;
		sum+=weight*mix(1.0,fade,attenuation)*sampleFFT(k,at/width,p.sizes.y,0);
		int base=int(cfg[363+WAVES].w);
		if(base>0 && k<14 && p.substep.w==0.0){
			float contribution=wl<transition?1.0:(s==p.sizes.x-1?p.view.w:1.0-p.view.w);
			sum+=contribution*swell(base,k,at,fade);
		}
	}
	return sum;
}
// Cascade.hlsl SampleDynamicWavesDisplacement
vec3 dynamicDisplacement(int s,vec2 at){
	vec3 result=vec3(0);
	vec2 h=vec2(grid(DYNAMIC,s,false).z,0);
	vec2 grad=vec2(getField(DYNAMIC,s,at+h).x-getField(DYNAMIC,s,at-h).x,
		getField(DYNAMIC,s,at+h.yx).x-getField(DYNAMIC,s,at-h.yx).x);
	float limit=h.x*cfg[359].y;
	result.xz+=clamp(grad*cfg[359].x*1.5/TAU,-limit,limit);
	result.y+=getField(DYNAMIC,s,at).x;
	return result;
}
vec4 combine(int s,vec2 at,vec2 flow){
	float dx=grid(WAVES,s,false).z;
	float period=max(1.0,3.0*dx);
	float a=mod(p.clock.y,period), b=mod(p.clock.y+period*0.5,period);
	float weight=1.0-abs(2.0*a/period-1.0);
	vec3 result=enabled(FLOW) && any(notEqual(flow,vec2(0)))?mix(ambient(s,at-b*flow,dx),ambient(s,at-a*flow,dx),weight):ambient(s,at,dx);
	float gain=inStream(at)?0.0:(hasOwners()?forcingAt(at).z:1.0);
	result*=gain;
	if(s+1<p.sizes.x){
		// A coarse sample spans both banks near a divide. Do not import it into still water.
		if(gain>0.0 && (!hasOwners() || ownerAt(at)==1.0))
			result+=getField(WAVES,s+1,at).xyz;
	}
	if(enabled(DYNAMIC) && !separateDynamic()) result+=dynamicDisplacement(s,at);
	return vec4(result,getField(LEVEL,s,at+result.xz).x);
}
vec4 foam(int s,int prev,vec2 at,vec2 flow,float dt){
	vec4 spec=cfg[360],shore=cfg[361];
	if(hasOwners() && (ownerAt(at)==0.0 || ownerAt(at-flow*dt)!=ownerAt(at))) return vec4(0);
	float value=sampleGrid(FOAM,prev,at-flow*dt,true).x*max(0.0,1.0-spec.x*dt);
	int w=p.view.z<=8.0?max(s,int(p.state.z)):s;
	vec2 d=vec2(grid(WAVES,w,false).z,0);
	vec4 wave=getField(WAVES,w,at);
	vec2 x=(getField(WAVES,w,at+d).xz-wave.xz)/d.x;
	vec2 z=(getField(WAVES,w,at+d.yx).xz-wave.xz)/d.x;
	float jac=(1.0+x.x)*(1.0+z.y)-x.y*z.x;
	bool prewarm=p.state.y==2.0;
	if(p.state.y==1.0){
		float scale=exp2(float(p.sizes.x-1-s));
		vec2 cell=vec2(gl_GlobalInvocationID.xy);
		ivec2 outer=ivec2(cell/scale+0.5*float(sizeOf(FOAM))*(1.0-1.0/scale));
		prewarm=any(lessThan(outer,p.overlap.xy)) || any(greaterThan(outer,p.overlap.zw));
	}
	vec4 area=grid(WAVES,w,false);
	if(any(greaterThan(abs(at-area.xy),vec2(area.w*0.5-3.0*area.z)))) jac=1.0;
	float decay=max(spec.x,1e-6);
	float stepTime=prewarm?max(dt,min(1.0,spec.y-1.0)/decay):dt;
	value+=5.0*stepTime*spec.y*sat(spec.z-jac);
	if(shore.w>0.0){
		float depth=p.clock.w-getField(DEPTH,s,at+wave.xz).x+wave.y+wave.w;
		float t=prewarm?max(dt,1.0/decay):dt;
		value+=shore.y*t*sat(1.0-depth/max(shore.x,0.00001));
		if(depth<=-shore.z) value+=t;
	}
	vec2 emissionInput=inputAt(FOAM,at).xy;
	return vec4(emissionInput.y>0.0?emissionInput.y:min(spec.w,value+dt*emissionInput.x),0,0,0);
}
vec4 filtered(int layer,vec2 at,float minimum){
	vec2 dist=abs(at-p.view.xy);
	float lod=min(float(p.sizes.x-2),max(minimum,log2(max(1.0,max(dist.x,dist.y)/p.view.z))));
	int s=int(floor(lod));
	float alpha=sat((fract(lod)-0.15)/0.7+(s==0?p.view.w:0.0));
	return mix(getField(layer,s,at),getField(layer,s+1,at),alpha);
}
// ShallowWaterSimulation.compute 881-1069, Beach Waves preset.
bool river(){return cfg[375].w==2.0;}
float computeAlpha(vec2 uv,float mask){
	// ComputeAlphaFromMargin: River_Scene uses two metres of padding.
	if(river()){
		vec2 position=abs(uv-0.5)*cfg[378].z;
		return max(position.x,position.y)>0.5*cfg[378].z-2.0?0.0:1.0;
	}
	vec2 offset=abs(uv-0.5);
	return (1.0-smoothstep(0.45,0.5,max(offset.x,offset.y)))*mask;
}
float waterHeight(sampler2D liquidState,sampler2D shape,vec2 uv,float fallback){
	float h=textureLod(liquidState,uv,0.0).x;
	return h<0.001?fallback:h+textureLod(shape,uv,0.0).y;
}
float injectFoam(sampler2D liquidState,sampler2D shape,vec2 uv,float width,float dt,bool localStream){
	vec4 q=textureLod(liquidState,uv,0.0);
	float alpha=localStream?1.0:computeAlpha(uv,q.w);
	float h=waterHeight(liquidState,shape,uv,0.0);
	if(alpha<=0.0 || h<=0.0) return 0.0;
	vec2 dx=vec2(1.0/float(textureSize(liquidState,0).x),0.0);
	float x=waterHeight(liquidState,shape,uv+dx,h)+waterHeight(liquidState,shape,uv-dx,h)-2.0*h;
	float z=waterHeight(liquidState,shape,uv+dx.yx,h)+waterHeight(liquidState,shape,uv-dx.yx,h)-2.0*h;
	float curvature=max(abs(x),abs(z))/(2.0*dx.x*width);
	return 10.0*curvature*length(q.yz)*alpha*dt*((localStream || river())?0.3:0.5);
}
vec2 injectFlow(sampler2D velocities,vec2 target,vec2 uv,float spacing,bool localStream){
	float alpha=localStream?1.0:computeAlpha(uv,textureLod(velocities,uv,0.0).w);
	if(alpha<=0.0) return target;
	// UVToWorld(uv + 8 / resolution) - position, on both cascade axes.
	float mip=log2(8.0*spacing);
	vec2 velocity=textureLod(velocities,uv,mip).yz;
	vec2 result=target*(1.0-alpha)+velocity*alpha;
	return target+result;
}

// Slime adapter. Keep PCG ownership and sand history outside the Beach solver.
vec4 streamRect(){return cfg[int(p.viewpoint.w)];}
vec2 streamUV(vec2 at){return (at-streamRect().xy)/streamRect().z+0.5;}
bool inStream(vec2 at){
	if(p.viewpoint.w==0.0) return false;
	vec4 rect=streamRect();
	if(any(greaterThan(abs(at-rect.xy),vec2(0.5*rect.z-2.0)))) return false;
	vec4 ground=inputAt(DEPTH,at);
	if(ground.z!=0.0 || ground.x<=p.clock.w+cfg[364].x) return false;
	return textureLod(streamLiquid,streamUV(at),0.0).x>=0.001;
}
vec2 beachUV(vec2 at){return (at-cfg[378].xy)/cfg[378].z+0.5;}
bool onBeach(vec2 at){
	return cfg[375].w>0.0 && all(lessThan(abs(beachUV(at)-0.5),vec2(0.5))) && (river() || ownerAt(at)<2.0);
}
bool covered(vec2 at){
	vec4 bed=inputAt(DEPTH,at);
	if(!onBeach(at)) return bed.z>0.0;
	vec4 local=texelFetch(shore,ivec2(beachUV(at)*textureSize(shore,0)),0);
	return local.w>0.0?local.x>=0.001:bed.z>0.0;
}
// Slime transport sample. Reconstruct the staggered velocities at the
// requested point using the same half-cell offsets as SampleVx0 / SampleVy0.
// This is instantaneous specific discharge, not an integrated face budget.
vec4 transportAt(sampler2D source,vec2 uv,bool localStream){
	vec2 halfCell=vec2(0.5/float(textureSize(source,0).x),0);
	vec2 velocity=vec2(textureLod(source,uv-halfCell,0.0).y,
		textureLod(source,uv-halfCell.yx,0.0).z);
	vec4 raw=textureLod(source,uv,0.0);
	if(raw.x<0.001) return vec4(0);
	float alpha=localStream?1.0:computeAlpha(uv,raw.w);
	return vec4(raw.x*velocity,raw.x,alpha*alpha);
}
vec4 shallowTransport(vec2 at){
	if(!onBeach(at)) return vec4(0);
	vec2 uv=beachUV(at);
	vec4 cell=texelFetch(shore,ivec2(uv*textureSize(shore,0)),0);
	if(cell.x<0.001 || cell.w<=0.0) return vec4(0);
	if(inStream(at)) return transportAt(streamLiquid,streamUV(at),true);
	return transportAt(liquid,uv,false);
}
void readQuery(int id){
	// The camera writes visual channels first. Each additional viewpoint
	// evaluates only its own collision probes, with its own persistent history.
	int route=int(query[id*12+SHADOW+1].w);
	bool physics=p.viewpoint.z>0.0;
	bool visualOnly=!physics && route!=0;
	if((physics && route!=int(p.viewpoint.z)) || (visualOnly && p.pass.z==-2)) return;
	vec4 request=query[id*12];
	// The camera owns the fixed terrain solution, including routed probes.
	if(!physics && p.pass.z==2 && cfg[375].w>0.0)
		query[12*p.sizes.w+id]=shallowTransport(request.xy);
	vec2 pos=request.xy;
	for (int step=0;step<4;step++) pos=request.xy-filtered(WAVES,pos,request.z).xz;
	bool incident=p.pass.z==-2;
	// Save the incident result in the WAVES output until the request is consumed.
	if(!incident && !visualOnly && separateDynamic()) query[id*12]=query[id*12+WAVES+1];
	for(int layer=incident?WAVES:(visualOnly?FOAM:0);layer<((incident || physics)?WAVES+1:11);layer++){
		vec4 v=filtered(layer,layer==WAVES?pos:request.xy,request.z);
		// Terrain ownership and prescribed inputs stay at bed resolution as the view changes.
		if(hasOwners()){
			vec4 bed=inputAt(DEPTH,request.xy);
			if(layer==FLOW && cfg[391].w==0.0 && !onBeach(request.xy)) v=vec4(forcingAt(request.xy).xy,0,0);
			if(layer==CLIP && cfg[397].w==0.0) v=cfg[371];
			if(!river() && !inStream(request.xy) && (layer==LEVEL || layer==WAVES) && cfg[390].w==0.0){
				float level=cfg[364].x+(bed.x>-65504.0?bed.w:0.0);
				if(layer==LEVEL) v.x=level;
				else v.w=level;
			}
		}
		if(layer==WAVES){
			v.y+=v.w;
			if(!separateDynamic()) query[id*12]=v;
		}
		if(layer==DEPTH){
			if(islandBed()) v=inputAt(DEPTH,request.xy);
			v.x=p.clock.w-v.x;
		}
		if(layer==CLIP && islandBed() && !covered(request.xy)) v.x=1.0;
		if(visualOnly && layer==SHADOW) v.w=float(route);
		query[id*12+layer+1]=v;
	}
	if(physics && !incident) query[id*12+SHADOW+1].w=0.0;
}
vec2 jitter(vec2 pos){
	uvec3 v=uvec3(abs(pos*10.0),p.clock.y*120.0);
	v=1103515245u*((v>>1u)^v.yzx);
	uint h=1103515245u*((v.x^v.z)^(v.y>>3u));
	h^=h>>16u;
	return vec2(uvec2(h,h*16807u)&0x7fffffffu)/2147483647.0-0.5;
}
vec2 shadowSample(int s,vec2 at){
	vec4 shift=getField(WAVES,s,at);
	vec2 pos=at+shift.xz;
	vec4 light=inputAt(SHADOW,pos);
	vec2 diameters=cfg[362].zw;
	if(cfg[359].z>0.0){
		vec3 a=enabled(ABSORB)?getField(ABSORB,s,pos).rgb:cfg[363+ABSORB].rgb;
		vec3 b=enabled(SCATTER)?getField(SCATTER,s,pos).rgb:cfg[363+SCATTER].rgb;
		vec3 ext=a+b;
		diameters.x=32.0*(1.0-sat(min(ext.x,min(ext.y,ext.z))*cfg[359].w));
	}
	float y=p.clock.w+shift.y+shift.w;
	vec2 visibility;
	for(int i=0;i<2;i++){
		vec2 sampleAt=pos+(i==0?diameters.x:diameters.y)*jitter(pos);
		bool blocked=y>getField(DEPTH,s,at).x && y<getField(DEPTH,s,sampleAt).x;
		vec2 lighting=blocked?vec2(1.0):inputAt(SHADOW,sampleAt).xy;
		if(i==0) visibility.x=lighting.x;
		else visibility.y=lighting.y;
	}
	return 1.0-clamp(visibility+light.z,0.0,1.0);
}
vec4 encodeField(int layer,vec4 v){
	// Preserve storage precision while exposing a uniform inspection layout.
	float format=cfg[389+layer].y;
	if(format>0.0) return round(clamp(v,0.0,1.0)*format)/format;
	if(format<0.0) return vec4(unpackHalf2x16(packHalf2x16(v.xy)),unpackHalf2x16(packHalf2x16(v.zw)));
	return v;
}
vec4 tap(int layer,int s,ivec2 cell,bool vertical){
	int n=sizeOf(layer);
	cell=clamp(cell,ivec2(0),ivec2(n-1));
	if(vertical) return blur[(s*n+cell.y)*n+cell.x];
	return field[address(layer,s,cell,false)];
}
// JumpFloodSDF. Carry nearest dry and wet seeds together in the blur scratch.
void shoreDistance(ivec2 cell){
	int side=int(cfg[378].w);
	if(any(greaterThanEqual(cell,ivec2(side)))) return;
	int pixel=cell.y*side+cell.x;
	int index=int(cfg[389].x)+pixel;
	int src=p.pass.w*side*side;
	vec2 pos=vec2(cell);
	bool wet=islandBed()?maps[index].z>0.0:maps[index].x<p.clock.w+cfg[364].x;
	if(p.pass.z==5){
		blur[pixel]=wet?vec4(vec2(-65504),pos):vec4(pos,vec2(-65504));
		return;
	}
	vec4 closest=blur[src+pixel];
	if(p.pass.z==7){
		vec2 seed=wet?closest.xy:closest.zw;
		float metres=seed.x<0.0?65504.0:length(seed-pos)*cfg[378].z/float(side);
		maps[index].y=wet?metres:-metres;
		return;
	}
	for(int z=-1;z<=1;z++) for(int x=-1;x<=1;x++){
		ivec2 q=cell+ivec2(x,z)*p.pass.y;
		if(any(lessThan(q,ivec2(0)))||any(greaterThanEqual(q,ivec2(side)))) continue;
		vec4 other=blur[src+q.y*side+q.x];
		if(distance(other.xy,pos)<distance(closest.xy,pos)) closest.xy=other.xy;
		if(distance(other.zw,pos)<distance(closest.zw,pos)) closest.zw=other.zw;
	}
	blur[(1-p.pass.w)*side*side+pixel]=closest;
}
// Area.hlsl and ClipPrimitive.compute. Apply in queue order before format conversion.
vec4 drawInputs(int layer,int s,vec2 at,vec4 target,float dt){
	ivec2 rangeInfo=ivec2(cfg[389+layer].zw);
	for(int i=0;i<rangeInfo.y;i++){
		int j=rangeInfo.x+6*i;
		vec4 src=cfg[j+3],opt=cfg[j+4],bounds=cfg[j+5];
		if(distance(at,bounds.xy)>bounds.z) continue;
		float y=0.0;
		if(layer==CLIP && opt.w!=5.0){
			vec4 wave=getField(WAVES,s,at);
			y=p.clock.w+wave.y+wave.w;
		}
		vec4 world=vec4(at.x,y,at.y,1);
		vec3 position=vec3(dot(cfg[j],world),dot(cfg[j+1],world),dot(cfg[j+2],world));
		vec3 local=abs(position);
		float edge=max(local.x,local.z);
		if(layer==CLIP){
			float sdf=opt.w==0.0?length(local):(opt.w==3.0?max(edge,local.y):edge);
			target.x=bounds.w>0.0?min(target.x,sdf):max(target.x,1.0-sdf);
			continue;
		}
		if(layer==WAVES && src.w==5.0){
			target.xyz*=opt.y>0.0?sat((0.5-edge)/opt.y):step(edge,0.5);
			continue;
		}
		if(edge>0.5 || (opt.w==0.0 && dot(position.xz,position.xz)>0.25)) continue;
		if(layer==ALBEDO && opt.w==10.0){
			vec4 texel=inputAt(ALBEDO,vec2(position.x,-position.z));
			if(texel.a>=src.w-0.0001) target=mix(target,vec4(texel.rgb*src.rgb,1.0),texel.a);
			continue;
		}
		if(layer==WAVES){
			float r2=4.0*dot(position.xz,position.xz);
			if(src.w==1.0 && r2<1.0) target.y+=opt.x*src.x*(1.0-r2)*(1.0-r2);
			if(src.w==2.0 && r2<1.0){
				float bottom=src.x-src.y*sqrt(1.0-r2);
				target.y=min(target.y,opt.x*(bottom-p.clock.w-target.w));
			}
			if(src.w==7.0){
				vec3 localShape=vec3(0);
				float minimum=2.0*grid(WAVES,s,false).z;
				for(int k=0;k<16;k++){
					float width=0.5*float(1<<k);
					if(width/(8.0*src.z)>=minimum) localShape+=sampleFFT(k,at/width,int(src.y),int(src.x));
				}
				float fade=opt.y>0.0?sat((0.5-edge)/opt.y):1.0;
				target.xyz=mix(target.xyz,localShape,fade*opt.x);
			}
			if(src.w==6.0) target.y+=opt.x*src.x*sin((position.x+0.5+p.clock.y*src.z)*src.y);
			if(src.w==4.0){
				float fade=opt.y>0.0?sat((0.5-edge)/opt.y):1.0;
				target.xyz*=mix(1.0,src.x,fade);
			}
			if(src.w==3.0){
				int base=int(cfg[363+WAVES].w);
				float weight=opt.y>0.0?sat((0.5-edge)/opt.y):1.0;
				float minimum=2.0*grid(WAVES,s,false).z;
				for(int k=0;k<14 && base>0;k++){
					float wl=0.0625*float(1<<k);
					if(wl>=minimum) target.xyz+=weight*swell(base,k,at,sat(depthAt(s,at)/(wl*1.5)));
				}
			}
			continue;
		}
		if(layer==DYNAMIC){
			// RippleGenerator.cs gates DynamicWavesAddBump.shader in simulation time.
			float elapsed=p.clock.y-src.y;
			if(elapsed<0.0 || (src.z>0.0 && mod(elapsed,src.z)>=src.w)) continue;
			float r2=4.0*dot(position.xz,position.xz);
			if(r2>=1.0) continue;
			vec4 g=grid(DYNAMIC,s,false);
			vec2 uv=abs((at-g.xy)/g.w);
			float fade=sat((0.5-max(uv.x,uv.y))*10.0);
			target.y+=dt*src.x*opt.x*pow(1.0-r2,0.1)*fade/float(p.sizes.x);
			continue;
		}
		if(layer==LEVEL){
			float height=src.x+dot(position.xz,src.yz)+src.w*sqrt(max(0.0,1.0-4.0*position.z*position.z));
			src=vec4(height,0,0,0);
		}
		float alpha=opt.x*(opt.y>0.0?sat((0.5-edge)/opt.y):1.0);
		if(alpha<=0.0) continue;
		switch(int(opt.z)){
			case 1: target+=src*alpha*(layer==FOAM?dt:1.0); break;
			case 2: target=min(target,src*alpha); break;
			case 3: target=max(target,src*alpha); break;
			case 4: target=mix(target,src,alpha); break;
			default: target=src*alpha;
		}
	}
	return target;
}

void main(){
	ivec2 pixel=ivec2(gl_GlobalInvocationID.xy);
	if(p.pass.z==-5){
		if(any(greaterThanEqual(pixel,ivec2(cfg[378].w)))) return;
		vec2 pos=cfg[378].xy+((vec2(pixel)+0.5)/cfg[378].w-0.5)*cfg[378].z;
		imageStore(incoming,ivec3(pixel,0),filtered(WAVES,pos,0.0));
		return;
	}
	if(p.pass.z>=5){shoreDistance(pixel);return;}
	if(p.pass.z==2 || p.pass.z==-2){
		if(pixel.y==0 && pixel.x<p.sizes.w) readQuery(pixel.x);
		return;
	}
	int layer=p.pass.x;
	int s=p.pass.y<0?int(gl_GlobalInvocationID.z):p.pass.y;
	if(any(greaterThanEqual(pixel,ivec2(sizeOf(layer))))) return;
	int index=address(layer,s,pixel,false);
	if(p.pass.z==3 || p.pass.z==4){
		bool vertical=p.pass.z==4;
		ivec2 axis=vertical?ivec2(0,1):ivec2(1,0);
		vec4 value=0.4026*tap(layer,s,pixel,vertical);
		value+=0.2442*(tap(layer,s,pixel+axis,vertical)+tap(layer,s,pixel-axis,vertical));
		value+=0.0545*(tap(layer,s,pixel+2*axis,vertical)+tap(layer,s,pixel-2*axis,vertical));
		if(vertical) field[index]=encodeField(layer,value);
		else blur[index-int(cfg[layer].y)]=encodeField(layer,value);
		return;
	}
	if(p.pass.z==1){
		history[address(layer,s,pixel,true)]=field[index];
		return;
	}
	int prev=clamp(s+int(p.state.x),0,p.sizes.x-1);
	vec4 g=grid(layer,s,false);
	vec2 at=g.xy+(vec2(pixel)+0.5)*g.z-0.5*g.w;
	if(p.pass.z==-6){
		if(!onBeach(at) || inStream(at)) return;
		vec2 uv=beachUV(at);
		vec4 b=textureLod(beach,uv,0.0);
		float alpha=computeAlpha(uv,b.w);
		if(alpha<=0.0) return;
		alpha*=alpha;
		vec4 value=field[index];
		value.xyz*=1.0-alpha;
		value.y+=b.x*alpha;
		field[index]=encodeField(layer,value);
		return;
	}
	// ShapeCombineDynamicWaves reads the next coarser slice of the temporary target.
	if(p.pass.z==-3){
		vec3 wave=dynamicDisplacement(s,at);
		if(s+1<p.sizes.x) wave+=getField(WAVES,s+1,at).xyz;
		blur[index-int(cfg[WAVES].y)]=encodeField(WAVES,vec4(wave,0));
		return;
	}
	if(p.pass.z==-4){
		field[index]=encodeField(WAVES,field[index]+blur[index-int(cfg[WAVES].y)]);
		return;
	}
	if(p.pass.z==-1){
		field[index]=encodeField(layer,drawInputs(layer,s,at,field[index],p.clock.x));
		return;
	}
	vec2 flow=layer>FLOW?getField(FLOW,s,at).xy:vec2(0);
	vec4 result=inputAt(layer,at);
	if(hasOwners()){
		if(layer==LEVEL){
			vec4 bed=inputAt(DEPTH,at);
			if(!river() && bed.x>-65504.0) result.x+=bed.w;
		}
		if(layer==FLOW) result=vec4(forcingAt(at).xy,0,0);
	}
	if(layer==ALBEDO){
		ivec2 entries=ivec2(cfg[389+ALBEDO].zw);
		for(int i=0;i<entries.y;i++) if(cfg[entries.x+6*i+4].w==10.0) result=cfg[363+ALBEDO];
	}
	float dt=p.clock.x;
	if(layer==DYNAMIC) result=advanceWave(s,prev,at,flow,dt);
	if(layer==WAVES) result=combine(s,at,flow);
	if(layer==FOAM){
		result=foam(s,prev,at,flow,dt);
		if(inStream(at)) result.x+=injectFoam(streamLiquid,streamHeight,streamUV(at),streamRect().z,dt,true);
		else if(onBeach(at)) result.x+=injectFoam(liquid,beach,beachUV(at),cfg[378].z,dt,false);
	}
	if(layer==ABSORB || layer==SCATTER){
		int slot=374+2*(layer-ABSORB);
		vec3 shore=cfg[slot+1].xyz;
		if(shore.x>0.0){
			float d=shore.x>1.0?getField(DEPTH,s,at).y:depthAt(s,at);
			result.rgb=mix(result.rgb,cfg[slot].rgb,pow(1.0-sat(d/max(1e-6,shore.y)),shore.z));
		}
	}
	if(hasOwners() && cfg[380].w>0.0 && (layer==ABSORB || layer==SCATTER)) result.rgb*=forcingAt(at).w;
	if(layer==SHADOW){
		vec2 previous=sampleGrid(SHADOW,prev,at,true).xy;
		// Camera input holds soft/hard light visibility, distance fade and frustum mask.
		vec4 wave=getField(WAVES,s,at);
		vec4 light=inputAt(SHADOW,at+wave.xz);
		int j=int(p.substep.z);
		float fade=0.0;
		if(j>0){
			vec3 world=vec3(at.x,p.clock.w+wave.w,at.y)+wave.xyz;
			vec4 clip=mat4(cfg[j],cfg[j+1],cfg[j+2],cfg[j+3])*vec4(world,1.0);
			if(clip.w<=0.0 || any(greaterThanEqual(abs(clip.xyz),vec3(clip.w)))) light.w=0.0;
			vec4 eye=cfg[j+4];
			if(eye.w>0.0){
				float start=eye.w*cfg[j+5].x;
				fade=sat((distance(eye.xyz,world)-start)/max(eye.w-start,0.0001));
			}
		}
		vec2 shadow=light.w>0.0?max(vec2(0),shadowSample(s,at)-fade):previous;
		result=vec4(mix(previous,shadow,cfg[362].xy*dt*60.0*light.w),0,0);
	}
	if(layer!=WAVES) result=drawInputs(layer,s,at,result,dt);
	if(layer==LEVEL && inStream(at)){
		vec4 source=textureLod(streamHeight,streamUV(at),0.0);
		result.x=max(result.x,cfg[364].x+max(source.z,source.x));
	}else if(layer==LEVEL && river() && onBeach(at)){
		vec2 uv=beachUV(at);
		vec4 source=textureLod(beach,uv,0.0);
		// Direct level geometry precedes CrestInjectLevel (weight 1).
		result.x=max(result.x,cfg[364].x+source.z);
		if(computeAlpha(uv,1.0)>0.0) result.x=max(result.x,cfg[364].x+source.x);
	}
	if(layer==FLOW && inStream(at))
		result.xy=injectFlow(streamFlow,result.xy,streamUV(at),g.z,true);
	else if(layer==FLOW && cfg[377].w>0.0 && onBeach(at))
		result.xy=injectFlow(previousFlow,result.xy,beachUV(at),g.z,false);
	field[index]=encodeField(layer,result);
}
