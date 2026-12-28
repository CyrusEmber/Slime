#[compute]
#version 450
// Shallow Water 1.4.7. H at centres, u and v on the east and north faces.
// Positions used for advection are in cells. Surface and bed use world metres.
layout(local_size_x=8,local_size_y=8) in;
layout(constant_id=0) const bool TRACK_BALANCE=false;
layout(constant_id=1) const bool USE_TILES=true;
layout(constant_id=2) const bool COMPACT=false;
layout(set=0,binding=0) uniform sampler2D state;
layout(set=0,binding=1,rgba32f) uniform writeonly image2D target;
layout(set=0,binding=2) uniform sampler2D ground;
layout(set=0,binding=3) uniform sampler2DArray incident;
layout(set=0,binding=4,std430) buffer Budget { vec4 balance[]; };
// Height and peak correction finish before the display passes reuse both planes.
layout(set=0,binding=5,std430) buffer HeightScratch { float heights[]; };
layout(set=0,binding=6,std430) buffer Activity { uint tile_flags[]; };
shared uint activity;
layout(push_constant,std430) uniform Settings {
	int pass;
	float dx;
	float dt;
	float gravity;
	float level;
	float depth;
	float friction;
	float courant;
	float overshoot;
	float drain;
	float evaporation;
	float push_up;
	float minimum_depth;
	float blend_range;
	float extra;
	float inputMode; // -1 open mainland shelf, 0 Beach, 1 River
} p;

const ivec2 X=ivec2(1,0), Z=ivec2(0,1);
const float DRY=0.001;
int side(){return imageSize(target).x;}
bool outside(ivec2 i){return any(lessThan(i,ivec2(0))) || any(greaterThanEqual(i,ivec2(side())));}
bool edge(ivec2 i){return outside(i-1) || outside(i+1);}
bool river(){return p.inputMode>0.0;}
float terrain(ivec2 i){
	// InitializeGroundHeight: the direct depth probe uses id / resolution.
	if(river()) return textureLod(ground,vec2(i)/float(side()),0.0).x;
	return texelFetch(ground,i,0).x;
}
float bed(ivec2 i){return max(p.level-p.depth,terrain(i));}
// A whole 8x8 workgroup must agree on dry (1) or still, flat, unforced
// deep water (2). Any other state needs the full update.
void publish_tile(ivec2 i,vec4 q,int id){
	if(gl_LocalInvocationIndex==0u) activity=7u;
	barrier();
	bool quiet=all(equal(q.yz,vec2(0)));
	bool interior=all(lessThanEqual(abs(vec2(i)/float(side())-0.5),vec2(0.4)));
	bool at_rest=!river() && q.x==p.depth && q.w==0.0 && interior && bed(i)==p.level-p.depth;
	uint kind=quiet?(q.x==0.0?1u:(at_rest?2u:0u)):0u;
	if(p.evaporation!=0.0) kind=0u;
	if(COMPACT && q.w==0.0) kind|=4u;
	atomicAnd(activity,kind);
	barrier();
	if(gl_LocalInvocationIndex==0u) tile_flags[id]=activity;
}
uint tile_state(int id,int n){
	// One inactive ring covers the bilinear face stencil, height flux,
	// peak correction and acceleration. Re-evaluate before every substep.
	uint kind=tile_flags[id];
	if(kind==0u) return 0u;
	ivec2 tile=ivec2(gl_WorkGroupID.xy);
	for(int y=-1;y<=1;y++) for(int x=-1;x<=1;x++){
		ivec2 j=clamp(tile+ivec2(x,y),ivec2(0),ivec2(n-1));
		kind&=tile_flags[j.y*n+j.x];
	}
	return kind;
}
vec4 cell(ivec2 i){return texelFetch(state,i,0);}
vec2 uv(vec2 at){return (at+0.5)/float(side());}
float levelInput(ivec2 i){return textureLod(incident,vec3(uv(vec2(i)),0),0.0).y;}
float height(vec2 at){return textureLod(state,uv(at),0.0).x;}
vec2 velocity(vec2 at){
	return vec2(textureLod(state,uv(at-0.5*X),0.0).y,textureLod(state,uv(at-0.5*Z),0.0).z);
}

// Advect: backtrace, reverse the prediction and correct the departure point.
float advect(vec2 at,int channel){
	float step_size=p.dt/p.dx;
	vec2 flow=velocity(at);
	// With zero transport both traces end at their starting point.
	// At a face, the corresponding velocity component is already zero.
	if(all(equal(flow,vec2(0)))) return channel==0?height(at):0.0;
	vec2 prediction=at-step_size*flow;
	vec2 predicted_velocity=velocity(prediction);
	vec2 corrected=prediction-0.5*(prediction+step_size*predicted_velocity-at);
	if(channel==0) return height(corrected);
	vec2 face=channel==1?vec2(0.5,0.0):vec2(0.0,0.5);
	float v=textureLod(state,uv(corrected-face),0.0)[channel];
	vec4 stencil=channel==1?textureGather(state,uv(at-face),1):textureGather(state,uv(at-face),2);
	float low=min(min(stencil.x,stencil.y),min(stencil.z,stencil.w));
	float high=max(max(stencil.x,stencil.y),max(stencil.z,stencil.w));
	if(v<low || v>high) v=predicted_velocity[channel-1];
	float drag=p.friction*p.dt/max(0.001,pow(abs(height(corrected)),1.333333));
	float limit=p.courant*p.dx/p.dt;
	return clamp(v-abs(v)*v*drag,-limit,limit);
}

float update_height(ivec2 i,vec4 q,int index){
	if(edge(i)) return q.x;
	float pump=0.0,drain=0.0;
	if(q.x>0.01){
		vec2 border=abs(vec2(i)/float(side())-0.5);
		drain=p.drain*smoothstep(0.4,0.5,max(border.x,border.y));
		float wave=levelInput(i);
		float weight=river()?1.0:4.0*q.w*(1.0-q.w);
		float difference=p.level+wave-(q.x+bed(i));
		// Crest UpdateHeight only adds incident water. Gravity and the outer
		// drain release it without pulling the whole shelf down with a trough.
		pump=p.push_up*weight*max(0.0,difference);
	}
	vec4 west=cell(i-X),south=cell(i-Z);
	float east=cell(i+X).x,north=cell(i+Z).x;
	float avg=0.25*(west.x+east+south.x+north);
	float adjustment=max(0.0,avg-2.0*p.dx/(p.gravity*p.dt));
	vec2 hx=(q.y<=0.0?vec2(q.x,east):vec2(west.x,q.x))-adjustment;
	vec2 hz=(q.z<=0.0?vec2(q.x,north):vec2(south.x,q.x))-adjustment;
	float change=-(q.y*hx.y-west.y*hx.x+q.z*hz.y-south.z*hz.x)*p.dt/p.dx;
	float h=q.x+change+pump+drain-p.evaporation;
	if(TRACK_BALANCE) balance[index]+=vec4(pump,drain,-p.evaporation,max(0.0,-h));
	return max(0.0,h);
}

float reduce_peak(ivec2 i,int index){
	float h=heights[index];
	if(edge(i)) return h;
	float y=h+bed(i);
	for(int axis=0;axis<2;axis++){
		ivec2 d=axis==0?X:Z;
		int stride=axis==0?1:side();
		float a=heights[index-stride],b=heights[index+stride];
		float lo=a+bed(i-d),hi=b+bed(i+d);
		if(y-lo>2.0*p.dx && y>hi) h+=p.overshoot*(max(0.0,0.5*(h+b))-h);
		if(y-hi>2.0*p.dx && y>lo) h+=p.overshoot*(max(0.0,0.5*(h+a))-h);
	}
	return h;
}

float accelerate(ivec2 i,ivec2 d,float v,float h,float other){
	float a=-p.gravity*((other+bed(i+d))-(h+bed(i)))/p.dx;
	if((h<DRY && other<DRY) || (a<0.0 && other<DRY) || (a>0.0 && h<DRY)) return 0.0;
	return v+a*p.dt;
}

// Beach render passes. Keep the MAC state intact for the next substep.
// Mainland troughs have signed elevations. Keep missing samples below the
// deepest possible bed until the last expansion, never in the output texture.
float emptyHeight(){return p.inputMode<0.0 ? -p.depth-1.0 : 1.175494351e-38;}
float drySurface(ivec2 i){return p.inputMode<0.0 ? min(0.0,bed(i)-p.level) : 1.175494351e-38;}
vec4 display(ivec2 i,vec4 q){
	float sum=0.0,n=0.0;
	if(q.x>=DRY){
		for(int z=-1;z<=1;z++) for(int x=-1;x<=1;x++){
			ivec2 j=clamp(i+ivec2(x,z),ivec2(0),ivec2(side()-1));
			if(cell(j).x>=DRY){sum+=cell(j).x+bed(j);n++;}
		}
	}
	return vec4(n>0.0?max(0.0,sum/n-bed(i)):0.0,bed(i)-p.level+p.depth,river()?levelInput(i):0.0,q.w);
}
float margin(ivec2 i,float h,int source){
	float g=bed(i)-p.level;
	bool mask=p.pass==7;
	if(mask && h>0.0) return h+g;
	if(!mask && h>emptyHeight()) return h;
	float sum=0.0,n=0.0;
	for(int z=-1;z<=1;z++) for(int x=-1;x<=1;x++){
		ivec2 j=i+ivec2(x,z);
		if(outside(j)) continue;
		float a=mask?cell(j).x:heights[source+j.y*side()+j.x];
		if(mask){
			if(a>0.0 && a+bed(j)>bed(i)) return g;
		}else if(a>emptyHeight() && a<g){sum+=a;n++;}
	}
	return n>0.0?sum/n:emptyHeight();
}

void main(){
	ivec2 i=ivec2(gl_GlobalInvocationID.xy);
	int n=side()/8;
	int id=int(gl_WorkGroupID.y)*n+int(gl_WorkGroupID.x);
	if(COMPACT && p.pass>=2 && p.pass!=11){
		int offset=p.pass<=5?2:3;
		id=int(tile_flags[offset*n*n+int(gl_WorkGroupID.x)]);
		i=ivec2(id%n,id/n)*8+ivec2(gl_LocalInvocationID.xy);
	}
	if(outside(i)) return;
	int index=i.y*side()+i.x;
	bool tiled=USE_TILES && (side()%8)==0;
	if(tiled && p.pass>=2 && p.pass<=5){
		uint kind=!COMPACT && p.pass==2?tile_state(id,n):tile_flags[n*n+id];
		if(p.evaporation!=0.0) kind=0u;
		if(!COMPACT && p.pass==2 && gl_LocalInvocationIndex==0u) tile_flags[n*n+id]=kind;
		if(kind!=0u){
			// Display reused these intermediates. Restore their values for
			// adjacent active cells, but keep the original state at pass 5.
			if(p.pass==2) imageStore(target,i,cell(i));
			if(p.pass==3 || p.pass==4) heights[(p.pass-3)*side()*side()+index]=kind==1u?0.0:p.depth;
			return;
		}
	}
	// RenderTextureDescriptor.mipCount = 2. Preserve the previous Flow inputs
	// while Animated Waves advances the state for this frame.
	if(p.pass==10){
		imageStore(target,i,cell(i));
		return;
	}
	if(p.pass==11){
		imageStore(target,i,textureLod(state,uv(vec2(i)),0.0));
		return;
	}
	if(p.pass==0){
		if(tiled && gl_LocalInvocationIndex==0u) tile_flags[id]=0u;
		float depth=p.level-terrain(i);
		float mask=1.0-clamp((depth-p.minimum_depth)/p.blend_range,0.0,1.0);
		float h=max(0.0,p.level+(river()?levelInput(i):0.0)-bed(i));
		imageStore(target,i,vec4(h+p.extra,0,0,mask));
		if(TRACK_BALANCE) balance[index]=vec4(0);
		return;
	}
	// The mask and all expansions keep the other three display channels intact.
	if(COMPACT && p.pass>=7 && tile_flags[n*n+id]==1u){
		// An eight-cell dry halo exceeds the four Beach expansion steps.
		if(p.pass==12) imageStore(target,i,vec4(drySurface(i),cell(i).yzw));
		else heights[(p.pass==8?side()*side():0)+index]=emptyHeight();
		return;
	}
	if(p.pass==7){
		heights[index]=margin(i,cell(i).x,0);
		return;
	}
	if(p.pass==8 || p.pass==9 || p.pass==12){
		int plane=side()*side();
		int source=p.pass==8?0:plane;
		float h=margin(i,heights[source+index],source);
		if(p.pass==12) imageStore(target,i,vec4(h==emptyHeight()?drySurface(i):h,cell(i).yzw));
		else heights[plane-source+index]=h;
		return;
	}
	if(p.pass==3){
		heights[index]=update_height(i,cell(i),index);
		return;
	}
	if(p.pass==4){
		heights[side()*side()+index]=reduce_peak(i,index);
		return;
	}
	vec4 q=cell(i);
	if(p.pass==1){
		float sum=0.0,n=0.0;
		for(int z=-1;z<=1;z++) for(int x=-1;x<=1;x++){
			ivec2 j=i+ivec2(x,z);
			if(!outside(j)){sum+=cell(j).w;n++;}
		}
		q.w=sum/n;
	}else if(p.pass==2){
		q.xyz=vec3(advect(vec2(i),0),advect(vec2(i)+0.5*X,1),advect(vec2(i)+0.5*Z,2));
	}else if(p.pass==5){
		int j=side()*side()+index;
		q.x=heights[j];
		if(edge(i)) q.yz=vec2(0);
		else q.yz=vec2(accelerate(i,X,q.y,q.x,heights[j+1]),accelerate(i,Z,q.z,q.x,heights[j+side()]));
		if(tiled) publish_tile(i,q,id);
	}else if(p.pass==6){
		q=display(i,q);
	}
	imageStore(target,i,q);
}
