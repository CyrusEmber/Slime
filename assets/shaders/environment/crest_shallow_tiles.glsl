#[compute]
#version 450
// One lane per 8x8 solver tile. Layout in tile_flags: state, halo state,
// physics list, display list, last published dry interior.
layout(local_size_x=8,local_size_y=8) in;
layout(set=0,binding=0,std430) buffer Activity { uint tile_flags[]; };
layout(set=0,binding=1,std430) buffer Commands { uvec4 physics; uvec4 display; };
layout(push_constant,std430) uniform Plan { int side; int reset; int publish; int initialize; } p;

void main(){
	if(p.reset!=0){
		if(gl_LocalInvocationIndex==0u){
			physics=uvec4(0,1,1,0);
			display=uvec4(0,1,1,0);
		}
		return;
	}
	ivec2 tile=ivec2(gl_GlobalInvocationID.xy);
	int n=p.side;
	if(any(greaterThanEqual(tile,ivec2(n)))) return;
	int id=tile.y*n+tile.x, count=n*n;
	uint near_state=tile_flags[id];
	if(near_state!=0u){
		for(int y=-1;y<=1;y++) for(int x=-1;x<=1;x++){
			ivec2 j=clamp(tile+ivec2(x,y),ivec2(0),ivec2(n-1));
			near_state&=tile_flags[j.y*n+j.x];
		}
	}
	uint kind=near_state&3u;
	tile_flags[count+id]=kind;
	// The first quiet ring restores scratch values for active neighbours.
	// Only omit physics where even those neighbours are quiet.
	uint interior=kind;
	if(interior!=0u){
		for(int y=-2;y<=2;y++) for(int x=-2;x<=2;x++){
			if(max(abs(x),abs(y))!=2) continue;
			ivec2 j=clamp(tile+ivec2(x,y),ivec2(0),ivec2(n-1));
			interior&=tile_flags[j.y*n+j.x];
		}
	}
	if(interior==0u) tile_flags[2*count+atomicAdd(physics.x,1u)]=uint(id);
	if(p.publish!=0){
		// Publish once on drying. Offshore the static zero mask has an
		// eight-cell guard for blur, edge expansion and filtered sampling.
		bool dry=interior==1u;
		bool clean=dry && tile_flags[4*count+id]!=0u;
		if(p.initialize!=0 || (!clean && (near_state&4u)==0u))
			tile_flags[3*count+atomicAdd(display.x,1u)]=uint(id);
		tile_flags[4*count+id]=dry?1u:0u;
	}
}
