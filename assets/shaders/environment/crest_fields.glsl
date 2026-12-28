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
layout(set=0,binding=8,rgba32f) uniform image2DArray incoming;
layout(set=0,binding=9) uniform sampler2D beach;
layout(set=0,binding=10,rg32f) uniform image2D beachGround;
layout(set=0,binding=11) uniform sampler2D liquid;
layout(set=0,binding=12) uniform sampler2D previousFlow;
layout(set=0,binding=13) uniform sampler2D riverLiquid;
layout(set=0,binding=14) uniform sampler2D riverHeight;
layout(set=0,binding=15) uniform sampler2D riverFlow;
layout(set=0,binding=16) uniform sampler2D riverBed;
layout(push_constant,std430) uniform Pass {
	ivec4 pass; // layer, slice (-1 for all), mode, first step
	ivec4 sizes; // slices, FFT resolution, sphere count, query count
	vec4 clock; // dt, time, gravity, water level
	vec4 view; // center XZ, scale, scale blend
	vec4 state; // source LOD shift, prewarm, foam filter, wave attenuation depth
	vec4 substep; // seconds from this input sample to the end of the frame
	ivec4 overlap; // inclusive foam history bounds in the last slice
} p;
const float TAU=6.28318530718;
const int DEPTH=0, LEVEL=1, FLOW=2, DYNAMIC=3, WAVES=4, FOAM=5, ABSORB=6, SCATTER=7, CLIP=8, ALBEDO=9, SHADOW=10;
// Nonnegative specializations select a layer's mode-zero update. Beach
// input and blend use their negative pass IDs. Other passes stay dynamic.
const int GENERIC=99;
layout(constant_id=0) const int FIELD_PASS=GENERIC;
int fieldMode(){return FIELD_PASS==GENERIC ? p.pass.z : min(FIELD_PASS,0);}
bool separateDynamic(){return cfg[363+DYNAMIC].w>0.0;}
float sat(float x){return clamp(x,0.0,1.0);}
int sizeOf(int layer){return int(cfg[layer].x);}
bool enabled(int layer){return cfg[layer].w>0.0;}
vec4 grid(int layer,int slice,bool old){
	bool previous=old && p.pass.w!=0;
	return cfg[11+15*layer+slice+(previous?165:0)];
}
int address(int layer,int slice,ivec2 cell,bool old){
	int n=sizeOf(layer);
	return int(old?cfg[layer].z:cfg[layer].y)+(slice*n+cell.y)*n+cell.x;
}
int wakeAddress(int slice,ivec2 cell){
	int n=sizeOf(WAVES);
	return ((slice&1)*n+cell.y)*n+cell.x;
}
vec4 readAt(int layer,int slice,ivec2 cell,bool old){
	cell=clamp(cell,ivec2(0),ivec2(sizeOf(layer)-1));
	if(layer==WAVES && fieldMode()==-3) return blur[wakeAddress(slice,cell)];
	int i=address(layer,slice,cell,old);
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
		int viewIndex=int(p.substep.z);
		if(viewIndex==0 || cfg[viewIndex+5].w==0.0) return vec4(1,1,0,0);
		vec2 coords=(at-cfg[viewIndex+6].xy)/p.substep.y+0.5;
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
float profile(float x){
	float t=x*x;
	return x/(1.0+t*t*t);
}
bool inReach(vec2 at);
vec2 riverUV(vec2 at);
// One flag per 8x8 workgroup, appended to the history allocation. Published
// after inputs, quantization and any blur, before the next step or composition.
shared uint tileActive;
int tileBase(){return int(cfg[363+DYNAMIC].z);}
int tileIndex(int s,ivec2 tile){
	int n=sizeOf(DYNAMIC)/8;
	return tileBase()+(s*n+tile.y)*n+tile.x;
}
void publishWakeTile(int s,vec2 state){
	if(gl_LocalInvocationIndex==0) tileActive=0u;
	barrier();
	if(any(notEqual(state,vec2(0)))) atomicOr(tileActive,1u);
	barrier();
	if(gl_LocalInvocationIndex==0)
		history[tileIndex(s,ivec2(gl_WorkGroupID.xy))]=vec4(float(tileActive),0,0,0);
}
bool wakeNearby(int s,vec4 g,vec2 pos){
	if(tileBase()==0) return true;
	// The five-point stencil plus bilinear interpolation fits within three
	// cells of its centre, spanning at most two tiles along each axis.
	int n=sizeOf(DYNAMIC);
	vec2 cell=((pos-g.xy)/g.w+0.5)*float(n);
	ivec2 a=ivec2(clamp(cell-3.0,0.0,float(n-1)))/8;
	ivec2 b=ivec2(clamp(cell+3.0,0.0,float(n-1)))/8;
	return history[tileIndex(s,a)].x+history[tileIndex(s,b)].x+
		history[tileIndex(s,ivec2(a.x,b.y))].x+history[tileIndex(s,ivec2(b.x,a.y))].x>0.0;
}
float acceleration(int s,vec2 at,float wl){
	float a=0.0;
	for (int j=0;j<p.sizes.z;j++){
		vec4 body=cfg[400+4*j], motion=cfg[401+4*j], params=cfg[402+4*j], travel=cfg[403+4*j];
		if(travel.z*body.z<grid(DYNAMIC,s,false).z || motion.w<=0.0) continue;
		vec2 offset=at-body.xy+travel.xy*(p.substep.x-params.x);
		if(length(offset)>4.0*body.z) continue;
		float r=length(offset), d=r-body.z;
		vec2 normal=r>0.0001?offset/r:vec2(1,0);
		float force=-motion.y*params.y*profile(1.67*d/wl);
		if (d>0.0 || d< -params.z*body.z)
			force+=dot(normal,motion.xz)*profile(1.43*d/wl)*(d<0.0?params.w:1.0);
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
	float impulse=dt*inputWeight*acceleration(s,at,2.0*dx);
	int sourceSlice=s+int(p.state.x);
	vec4 source=grid(DYNAMIC,prev,true);
	vec2 pos=at-flow*dt;
	if(sourceSlice<0 || sourceSlice>=p.sizes.x || !wakeNearby(prev,source,pos)) return vec4(0,impulse,0,0);
	float depth=depthAt(s,at);
	// The generated reach sits above sea level. Its solver already owns the
	// live water column, including dry banks. Use that depth for wakes only.
	if(inReach(at)) depth=textureLod(riverLiquid,riverUV(at),0.0).x;
	if (depth<=0.0) return vec4(0,impulse,0,0);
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
vec3 ambient(int s,vec2 at,float dx,float exposure){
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
		sum+=weight*exposure*mix(1.0,fade,attenuation)*sampleFFT(k,at/width,p.sizes.y,0);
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
	if(!wakeNearby(s,grid(DYNAMIC,s,false),at)) return vec3(0);
	vec3 result=vec3(0);
	vec2 h=vec2(grid(DYNAMIC,s,false).z,0);
	vec2 grad=vec2(getField(DYNAMIC,s,at+h).x-getField(DYNAMIC,s,at-h).x,
		getField(DYNAMIC,s,at+h.yx).x-getField(DYNAMIC,s,at-h.yx).x);
	float limit=h.x*cfg[359].y;
	result.xz+=clamp(grad*cfg[359].x*1.5/TAU,-limit,limit);
	result.y+=getField(DYNAMIC,s,at).x;
	return result;
}
float windExposure(vec2 at);
vec4 combine(int s,vec2 at,vec2 flow){
	float dx=grid(WAVES,s,false).z;
	float period=max(1.0,3.0*dx);
	float a=mod(p.clock.y,period), b=mod(p.clock.y+period*0.5,period);
	float weight=1.0-abs(2.0*a/period-1.0);
	// Apply once per wind band, before adding the coarser cascade or local wakes.
	float gain=windExposure(at);
	vec3 result=enabled(FLOW) && any(notEqual(flow,vec2(0)))?
		mix(ambient(s,at-b*flow,dx,gain),ambient(s,at-a*flow,dx,gain),weight):ambient(s,at,dx,gain);
	if(s+1<p.sizes.x) result+=getField(WAVES,s+1,at).xyz;
	if(enabled(DYNAMIC) && !separateDynamic()) result+=dynamicDisplacement(s,at);
	return vec4(result,getField(LEVEL,s,at+result.xz).x);
}
vec4 foam(int s,int prev,vec2 at,vec2 flow,float dt,float shoreWeight){
	vec4 spec=cfg[360],shore=cfg[361];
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
	if(shore.w>0.0 && shoreWeight>0.0){
		float depth=p.clock.w-getField(DEPTH,s,at+wave.xz).x+wave.y+wave.w;
		float t=shoreWeight*(prewarm?max(dt,1.0/decay):dt);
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
bool inLake(vec2 at){
	vec4 lake=cfg[401+4*p.sizes.z];
	if(lake.z<=0.0) return false;
	vec2 offset=(at-lake.xy)/lake.zw;
	return dot(offset,offset)<1.44;
}
vec4 reach(){return cfg[400+4*p.sizes.z];}
// The first optional bed is vertex-centred. XYZ are elevation and velocity,
// W blends offshore swell into the sheltered streams. Use the same diagonal
// as the terrain mesh and Jolt, including on the last row of the grid.
vec4 valleyBed(vec2 at){
	int j=402+4*p.sizes.z;
	vec4 away=vec4(-1e5,0,0,0);
	if(reach().w<1.0 || cfg[j+1].y==0.0) return away;
	vec4 tile=cfg[j];
	vec2 uv=(at-tile.xy)/tile.z+0.5;
	if(any(greaterThanEqual(abs(uv-0.5),vec2(0.5)))) return away;
	vec2 g=uv*(tile.w-1.0);
	int n=int(tile.w);
	ivec2 b=min(ivec2(g),ivec2(n-2));
	vec2 f=g-vec2(b);
	int k=int(cfg[j+1].x)+b.y*n+b.x;
	if(f.x+f.y<=1.0)
		return maps[k]*(1.0-f.x-f.y)+maps[k+1]*f.x+maps[k+n]*f.y;
	return maps[k+n+1]*(f.x+f.y-1.0)+maps[k+n]*(1.0-f.x)+maps[k+1]*(1.0-f.y);
}
vec4 beachInfo(){return cfg[402+4*p.sizes.z+2*int(reach().w)];}
vec2 beachCenter(){return beachInfo().xy;}

// Integrate unobstructed fetch over a fan. Nearby headlands block oblique
// waves in coves even when the central ray looks out to sea.
float landAt(vec2 at){
	return smoothstep(0.0,0.22,valleyBed(at).x-p.clock.w-cfg[364].x);
}
void surveyFetch(ivec2 cell){
	vec4 info=beachInfo();
	int n=int(info.w);
	if(any(greaterThanEqual(cell,ivec2(n)))) return;
	vec2 center=cfg[402+4*p.sizes.z].xy;
	vec2 at=center+2.0*(vec2(cell)-0.5*float(n-1));
	vec2 wind=cfg[341].xy;
	vec2 crosswind=vec2(-wind.y,wind.x);
	vec2 fetch=vec2(0);
	float shore=0.0;
	for(int ray=-2;ray<=2;ray++){
		float a=float(ray)*0.48;
		vec2 dir=cos(a)*wind+sin(a)*crosswind;
		float weight=ray==0?0.32:(abs(ray)==1?0.23:0.11);
		float clear=1.0;
		// Four close soundings followed by eight offshore soundings.
		for(int i=0;i<12;i++){
			float d=i<4?2.0+4.0*float(i):20.0+8.0*float(i-4);
			clear*=1.0-landAt(at-dir*d);
			if(i<4) fetch.x+=weight*clear*0.25;
			fetch.y+=weight*clear/12.0;
		}
		float ahead=max(landAt(at+dir*6.0),landAt(at+dir*14.0));
		shore+=weight*max(ahead,0.5*landAt(at+dir*26.0));
	}
	maps[int(info.z)+cell.y*n+cell.x]=vec4(fetch,shore,0);
}
float windExposure(vec2 at){
	vec4 info=beachInfo();
	if(info.w==0.0) return 1.0;
	vec2 cell=(at-cfg[402+4*p.sizes.z].xy)*0.5+0.5*(info.w-1.0);
	vec2 edge=min(cell,info.w-1.0-cell);
	if(min(edge.x,edge.y)<=0.0) return 1.0;
	int n=int(info.w);
	int i=int(info.z)+int(cell.y)*n+int(cell.x);
	vec2 f=fract(cell);
	vec3 fetch=mix(mix(maps[i],maps[i+1],f.x),mix(maps[i+n],maps[i+n+1],f.x),f.y).xyz;
	float speed=cfg[341].z; // mean m/s, including the active Crest override
	float open=sat(mix(fetch.x,fetch.y,smoothstep(0.0,6.0,speed)));
	float shoaling=0.28*fetch.z*smoothstep(0.0,3.5,speed);
	float response=sqrt(mix(0.045,1.0,open))*(1.0+shoaling*open);
	return mix(1.0,response,smoothstep(0.0,16.0,min(edge.x,edge.y)));
}
vec2 riverUV(vec2 at){return (at-reach().xy)/reach().z+0.5;}
bool inReach(vec2 at){
	return reach().z>0.0 && all(lessThan(abs(at-reach().xy),vec2(reach().z*0.5-2.0)));
}
float injectFoam(sampler2D liquidState,sampler2D shape,vec2 uv,float width,float dt,bool channel){
	vec4 q=textureLod(liquidState,uv,0.0);
	float alpha=channel?1.0:computeAlpha(uv,q.w);
	float h=waterHeight(liquidState,shape,uv,0.0);
	if(alpha<=0.0 || h<=0.0) return 0.0;
	vec2 dx=vec2(1.0/float(textureSize(liquidState,0).x),0.0);
	float x=waterHeight(liquidState,shape,uv+dx,h)+waterHeight(liquidState,shape,uv-dx,h)-2.0*h;
	float z=waterHeight(liquidState,shape,uv+dx.yx,h)+waterHeight(liquidState,shape,uv-dx.yx,h)-2.0*h;
	float curvature=max(abs(x),abs(z))/(2.0*dx.x*width);
	float speed=length(q.yz);
	float source=10.0*curvature*speed*((channel || river())?0.3:0.5);
	if(!channel && beachCenter()!=vec2(0.0)){
		// Fast, thin sheets entrain air at the advancing front and in backwash.
		float front=smoothstep(0.003,0.025,q.x)*(1.0-smoothstep(0.06,0.32,q.x));
		source+=5.0*front*smoothstep(0.12,0.65,speed);
	}
	return cfg[363+FOAM].z*source*alpha*dt;
}
vec2 injectFlow(sampler2D velocities,vec2 target,vec2 uv,float spacing){
	float alpha=computeAlpha(uv,textureLod(velocities,uv,0.0).w);
	if(alpha<=0.0) return target;
	// UVToWorld(uv + 8 / resolution) - position, on both cascade axes.
	float mip=log2(8.0*spacing);
	vec2 velocity=textureLod(velocities,uv,mip).yz;
	vec2 result=target*(1.0-alpha)+velocity*alpha;
	return target+result;
}

vec2 beachUV(vec2 at){return (at-beachCenter())/cfg[378].z+0.5;}
bool onBeach(vec2 at){
	return cfg[375].w>0.0 && all(lessThan(abs(beachUV(at)-0.5),vec2(0.5)));
}

// Match shallow_coverage in crest_surface for the material's outer LOD fallback.
// Use the simulation footprint even when a calm cell emits no foam this frame.
float shallowCoverage(vec2 at){
	float coverage=0.0;
	if(onBeach(at)){
		vec2 uv=beachUV(at);
		coverage=smoothstep(0.0,0.75,computeAlpha(uv,textureLod(liquid,uv,0.0).w));
	}
	if(inReach(at)){
		vec2 d=abs(at-reach().xy);
		coverage=max(coverage,smoothstep(0.0,2.0,0.5*reach().z-2.0-max(d.x,d.y)));
	}
	return coverage;
}

void readQuery(int id){
	vec4 request=query[id*12];
	vec2 pos=request.xy;
	for (int step=0;step<4;step++) pos=request.xy-filtered(WAVES,pos,request.z).xz;
	bool incident=fieldMode()==-2;
	// Save the incident result in the WAVES output until the request is consumed.
	if(!incident && separateDynamic()) query[id*12]=query[id*12+WAVES+1];
	for(int layer=incident?WAVES:0;layer<(incident?WAVES+1:11);layer++){
		vec4 v=filtered(layer,layer==WAVES?pos:request.xy,request.z);
		if(layer==WAVES){
			v.y+=v.w;
			if(!separateDynamic()) query[id*12]=v;
		}
		if(layer==DEPTH) v.x=p.clock.w-v.x;
		query[id*12+layer+1]=v;
	}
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
	// The Forward+ receiver is at base sea level. Trace the displaced
	// sample back to that plane along the primary light, after jitter.
	int j=int(p.substep.z);
	vec2 projection=j>0?(y-p.clock.w)*cfg[j+5].yz:vec2(0);
	float terrain=getField(DEPTH,s,pos).x;
	vec2 visibility;
	for(int i=0;i<2;i++){
		vec2 sampleAt=pos+(i==0?diameters.x:diameters.y)*jitter(pos);
		bool blocked=y>terrain && y<getField(DEPTH,s,sampleAt).x;
		vec2 lighting=blocked?vec2(1.0):inputAt(SHADOW,sampleAt-projection).xy;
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
	bool wet=maps[index].x<p.clock.w+cfg[364].x;
	if(fieldMode()==5){
		blur[pixel]=wet?vec4(vec2(-65504),pos):vec4(pos,vec2(-65504));
		return;
	}
	vec4 closest=blur[src+pixel];
	if(fieldMode()==7){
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

// Strongest wet contact per world metre. Only read the completed Beach step.
void rockImpact(ivec2 pixel){
	int side=int(gl_NumWorkGroups.x)*8;
	vec2 base=floor(p.view.xy)+vec2(pixel)-float(side/2);
	vec4 hit=vec4(0), face=vec4(0);
	float level=p.clock.w+cfg[364].x;
	for(int i=0;i<16;i++){
		vec2 pos=base+(vec2(i%4,i/4)+0.5)*0.25;
		if(!onBeach(pos)) continue;
		ivec2 cell=ivec2(beachUV(pos)*cfg[378].w);
		vec4 q=texelFetch(liquid,cell,0);
		if(q.x<0.012 || q.w<0.9) continue;
		vec2 at=beachCenter()+((vec2(cell)+0.5)/cfg[378].w-0.5)*cfg[378].z;
		vec4 bed=valleyBed(at);
		if(bed.w>0.1 || inLake(at)) continue;
		// Read from the wet side of a solid face. The velocity on the
		// blocked edge itself can already be zero after the pressure step.
		ivec2 d=ivec2(2,0);
		if(any(lessThan(cell,ivec2(2))) || any(greaterThanEqual(cell,imageSize(beachGround)-2))) continue;
		vec2 mid=imageLoad(beachGround,cell).xy;
		vec2 e=imageLoad(beachGround,cell+d).xy, w=imageLoad(beachGround,cell-d).xy;
		vec2 s=imageLoad(beachGround,cell+d.yx).xy, n0=imageLoad(beachGround,cell-d.yx).xy;
		bool reef=mid.y>=mid.x || e.y>=e.x || w.y>=w.x || s.y>=s.x || n0.y>=n0.x;
		vec2 slope;
		if(reef){
			bed.x=mid.x;
			slope=vec2(e.x-w.x,s.x-n0.x)/(4.0*cfg[378].z/cfg[378].w);
		}else{
			vec2 dx=vec2(0.5,0);
			slope=vec2(valleyBed(at+dx).x-valleyBed(at-dx).x,
				valleyBed(at+dx.yx).x-valleyBed(at-dx.yx).x);
		}
		if(abs(bed.x-level)>0.75) continue;
		float grade=length(slope);
		if(grade<0.4 || grade>100.0) continue;
		vec2 n=slope/grade;
		float speed=dot(q.yz,n);
		float impact=speed*smoothstep(0.4,0.75,grade)*smoothstep(0.012,0.09,q.x);
		if(impact>hit.w){
			hit=vec4(at.x,bed.x+q.x,at.y,impact);
			face=vec4(n,q.yz-n*speed);
		}
	}
	vec4 info=beachInfo();
	int k=int(info.z)+int(info.w)*int(info.w)+2*(pixel.y*side+pixel.x);
	maps[k]=hit;
	maps[k+1]=face;
}

void main(){
	ivec2 pixel=ivec2(gl_GlobalInvocationID.xy);
	if(fieldMode()==-8){rockImpact(pixel);return;}
	if(fieldMode()==-7){surveyFetch(pixel);return;}
	if(fieldMode()==-5){
		if(any(greaterThanEqual(pixel,ivec2(cfg[378].w)))) return;
		vec2 origin=beachCenter();
		vec2 pos=origin+((vec2(pixel)+0.5)/cfg[378].w-0.5)*cfg[378].z;
		if(cfg[377].w==0.0){
			// Rebuild only on reset, before the first shallow substep.
			float y=max(inputAt(DEPTH,pos).x,valleyBed(pos).x);
			// Preserve the independent rock cap across sea-level and terrain resets.
			float reef=imageLoad(beachGround,pixel).y;
			imageStore(beachGround,pixel,vec4(max(y,reef),reef,0.0,0.0));
		}
		bool lake=inLake(pos);
		// After initialization the bed mask is fixed until the next reset.
		// Beach pumping has weight 4*m*(1-m). Only its transition band
		// consumes incident waves, including during catch-up substeps.
		vec4 incident=vec4(0);
		// Solver input is layer 0.y, sand reads layer 1.r. The spare channels
		// hold the two scroll displacements on the fixed mainland grid.
		ivec3 trail=ivec3(pixel,1);
		vec4 historyTexel=vec4(0);
		vec4 bottom=origin!=vec2(0.0)?valleyBed(pos):vec4(0);
		if(cfg[377].w>0.0 && !lake){
			vec4 q=texelFetch(liquid,pixel,0);
			if(q.w<=0.0) return; // The reset cleared this permanently unexposed trail.
			if(q.w<1.0) incident=filtered(WAVES,pos,0.0);
			float contact=smoothstep(0.003,0.018,q.x)*smoothstep(0.75,0.95,q.w);
			vec4 last=imageLoad(incoming,trail);
			historyTexel.r=max(contact,last.r-p.clock.x/4.0);
			if(origin!=vec2(0.0)){
				// Integrate the current at this cell over each Crest phase. A
				// passing breaker can reverse many times within one second.
				vec2 phase=fract(p.clock.y+vec2(0.0,0.5));
				vec2 v=q.yz*q.w*(1.0-bottom.w);
				incident.xz=(phase.x<p.clock.x?vec2(0):imageLoad(incoming,ivec3(pixel,0)).xz)+v*min(phase.x,p.clock.x);
				historyTexel.gb=(phase.y<p.clock.x?vec2(0):last.gb)+v*min(phase.y,p.clock.x);
				historyTexel.a=1.0-abs(2.0*phase.x-1.0);
				incident.w=q.w;
			}
		}else if(!lake) incident=filtered(WAVES,pos,0.0);
		// Drive Beach from Animated Waves once. A second depth-phased swell
		// forces the entire shelf in sync along each contour.
		if(origin!=vec2(0.0)){
			incident.y*=1.0-bottom.w;
			if(cfg[377].w==0.0 || lake) incident.xzw=vec3(0);
		}
		imageStore(incoming,ivec3(pixel,0),incident);
		imageStore(incoming,trail,historyTexel);
		return;
	}
	if(fieldMode()>=5){shoreDistance(pixel);return;}
	if(fieldMode()==2 || fieldMode()==-2){
		if(pixel.y==0 && pixel.x<p.sizes.w) readQuery(pixel.x);
		return;
	}
	int layer=FIELD_PASS==GENERIC ? p.pass.x : (FIELD_PASS<0 ? WAVES : FIELD_PASS);
	int s=p.pass.y<0?int(gl_GlobalInvocationID.z):p.pass.y;
	if(any(greaterThanEqual(pixel,ivec2(sizeOf(layer))))) return;
	int index=address(layer,s,pixel,false);
	if(fieldMode()==3 || fieldMode()==4){
		bool vertical=fieldMode()==4;
		ivec2 axis=vertical?ivec2(0,1):ivec2(1,0);
		vec4 value=0.4026*tap(layer,s,pixel,vertical);
		value+=0.2442*(tap(layer,s,pixel+axis,vertical)+tap(layer,s,pixel-axis,vertical));
		value+=0.0545*(tap(layer,s,pixel+2*axis,vertical)+tap(layer,s,pixel-2*axis,vertical));
		if(vertical) field[index]=encodeField(layer,value);
		else blur[index-int(cfg[layer].y)]=encodeField(layer,value);
		return;
	}
	if(fieldMode()==1){
		vec4 value=field[index];
		history[address(layer,s,pixel,true)]=value;
		if(layer==DYNAMIC && tileBase()>0) publishWakeTile(s,value.xy);
		return;
	}
	int prev=clamp(s+int(p.state.x),0,p.sizes.x-1);
	vec4 g=grid(layer,s,false);
	vec2 at=g.xy+(vec2(pixel)+0.5)*g.z-0.5*g.w;
	if(fieldMode()==-6){
		if(inLake(at)){field[index]=vec4(0);return;}
		float shelter=valleyBed(at).w;
		if(shelter>0.0){
			field[index].xyz*=1.0-0.96*shelter;
			if(shelter>=1.0) return;
		}
		if(inReach(at)){
			vec2 uv=riverUV(at);
			vec4 source=textureLod(riverHeight,uv,0.0);
			float bed=textureLod(riverBed,uv,0.0).x;
			if(bed>p.clock.w || textureLod(riverLiquid,uv,0.0).x>=0.001){
				vec4 value=field[index];
				value.xyz=vec3(0);
				value.w=max(value.w,cfg[364].x+max(source.x,source.z));
				field[index]=encodeField(layer,value);
			}
			return;
		}
		if(!onBeach(at)) return;
		vec2 uv=beachUV(at);
		vec4 b=textureLod(beach,uv,0.0);
		float alpha=computeAlpha(uv,b.w)*(1.0-shelter);
		if(alpha<=0.0) return;
		alpha*=alpha;
		vec4 value=field[index];
		value.xyz*=1.0-alpha;
		value.y+=b.x*alpha;
		field[index]=encodeField(layer,value);
		return;
	}
	// ShapeCombineDynamicWaves reads the next coarser slice of the temporary target.
	if(fieldMode()==-3){
		vec3 wave=dynamicDisplacement(s,at);
		if(s+1<p.sizes.x) wave+=getField(WAVES,s+1,at).xyz;
		// Only the next finer dispatch needs the wake alone. Never feed ambient waves back.
		vec4 wake=encodeField(WAVES,vec4(wave,0));
		if(s>0) blur[wakeAddress(s,pixel)]=wake;
		field[index]=encodeField(WAVES,field[index]+wake);
		return;
	}
	if(fieldMode()==-1){
		field[index]=encodeField(layer,drawInputs(layer,s,at,field[index],p.clock.x));
		return;
	}
	vec2 flow=layer>FLOW?getField(FLOW,s,at).xy:vec2(0);
	vec4 result=layer==WAVES ? vec4(0) : inputAt(layer,at);
	if(layer==ALBEDO){
		ivec2 entries=ivec2(cfg[389+ALBEDO].zw);
		for(int i=0;i<entries.y;i++) if(cfg[entries.x+6*i+4].w==10.0) result=cfg[363+ALBEDO];
	}
	float dt=p.clock.x;
	if(layer==DYNAMIC) result=advanceWave(s,prev,at,flow,dt);
	if(layer==WAVES) result=combine(s,at,flow);
	if(layer==FOAM){
		float shoreWeight=mix(1.0,cfg[363+FOAM].w,shallowCoverage(at));
		result=foam(s,prev,at,flow,dt,shoreWeight);
		if(inReach(at)) result.x+=injectFoam(riverLiquid,riverHeight,riverUV(at),reach().z,dt,true);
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
	if(layer==SHADOW && p.substep.z>0.0 && cfg[int(p.substep.z)+5].w==0.0) result=vec4(0);
	if(layer!=WAVES) result=drawInputs(layer,s,at,result,dt);
	if(layer==LEVEL && river() && onBeach(at)){
		vec2 uv=beachUV(at);
		vec4 source=textureLod(beach,uv,0.0);
		// Direct level geometry precedes CrestInjectLevel (weight 1).
		result.x=max(result.x,cfg[364].x+source.z);
		if(computeAlpha(uv,1.0)>0.0) result.x=max(result.x,cfg[364].x+source.x);
	}
	if(layer==DEPTH){
		if(inReach(at)) result.x=textureLod(riverBed,riverUV(at),0.0).x;
		for(int i=0;i<int(reach().w);i++){
			int j=402+4*p.sizes.z+2*i;
			if(cfg[j+1].y>0.0){
				vec4 bed=valleyBed(at);
				if(bed.x>cfg[j+1].z) result.x=onBeach(at)?max(result.x,bed.x):bed.x;
				continue;
			}
			vec4 tile=cfg[j];
			vec2 uv=(at-tile.xy)/tile.z+0.5;
			if(any(greaterThanEqual(abs(uv-0.5),vec2(0.5)))) continue;
			ivec2 coord=ivec2(uv*tile.w);
			result.x=maps[int(cfg[j+1].x)+coord.y*int(tile.w)+coord.x].x;
		}
	}
	if(layer==FLOW && inReach(at))
		result.xy+=textureLod(riverFlow,riverUV(at),log2(8.0*g.z)).yz;
	else if(layer==FLOW && cfg[377].w>0.0 && onBeach(at))
		result.xy=injectFlow(previousFlow,result.xy,beachUV(at),g.z);
	if((layer==FOAM || layer==FLOW) && inLake(at)) result=vec4(0);
	if(layer==FOAM || layer==FLOW){
		vec4 bed=valleyBed(at);
		if(layer==FLOW) result.xy=mix(result.xy,bed.yz,bed.w);
		else result.x*=1.0-0.96*bed.w;
	}
	field[index]=encodeField(layer,result);
}
