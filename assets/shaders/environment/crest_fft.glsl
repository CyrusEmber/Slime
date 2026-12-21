#[compute]
#version 450
// FFTSpectrum and FFTCompute, 16 periodic slices independent of camera LOD.
// Pack two real horizontal transforms in one complex lane.
layout(local_size_x=128) in;
layout(set=0,binding=0,std430) readonly buffer Parameters { vec4 cfg[]; };
layout(set=0,binding=1,std430) buffer Waves { vec4 fft[]; };
layout(push_constant,std430) uniform Control { int size; int stage; float time; float gravity; ivec4 table; } p;
#define n p.size
const float TAU=6.28318530718;
shared vec4 line[512];
uint wang(uint key) {
	uint value = (key ^ 61u) ^ (key >> 16);
	value *= 9u;
	value ^= value >> 4;
	value *= 0x27d4eb2du;
	return value ^ (value >> 15);
}

float uniform_sample(inout uint seed) {
	seed ^= seed << 13;
	seed ^= seed >> 17;
	seed ^= seed << 5;
	return float(seed)/4294967296.0;
}

float gaussian(inout uint seed) {
	float u = max(1e-6,uniform_sample(seed));
	float angle = TAU*uniform_sample(seed);
	return sqrt(-2.0*log(u))*cos(angle);
}

vec2 multiply(vec2 a, vec2 b) {
	return a.x*b + a.y*vec2(-b.y,b.x);
}

float spread_power(float cosine) {
	float alignment = cfg[p.table.x+1].x;
	float turbulence = cfg[p.table.x+0].w;
	float weight = max(cosine,mix(1.0,0.1,alignment))*mix(0.25,1.5,alignment);
	float aligned = 2.0*weight*pow(abs(cosine),mix(1.0,16.0,alignment));
	float turbulent = mix(0.63661977236*pow(max(0.0,cosine),2.0),0.33661977236,turbulence);
	return mix(turbulent,aligned,alignment*(1.0-turbulence));
}

vec2 spectrum(ivec2 coord,int slice,float facing,float density,float phase) {
	ivec2 index = coord+n/2;
	uint rng = wang(uint(slice*n*n+index.y*n+index.x));
	float forward = gaussian(rng)*sqrt(2.0*density*spread_power(facing));
	float backward = gaussian(rng)*sqrt(2.0*density*spread_power(-facing));
	float a = TAU*uniform_sample(rng)+phase;
	float b = TAU*uniform_sample(rng)-phase;
	return 1.5*(forward*vec2(cos(a),-sin(a))+backward*vec2(cos(b),-sin(b)));
}


vec4 wave(ivec2 mode,int slice) {
	int band=max(abs(mode.x),abs(mode.y));
	if (band==0 || (slice<15 && band<4) || p.gravity<=0.0) return vec4(0);
	float dk=TAU/(0.5*float(1<<slice));
	float k=length(vec2(mode))*dk;
	float octave=clamp(log2(TAU/k)+4.0,0.0,13.0);
	int low=int(octave);
	vec4 controls=cfg[p.table.x+3+low];
	float power=mix(controls.x,cfg[p.table.x+3+min(13,low+1)].x,fract(octave));
	float omega=sqrt(p.gravity*k);
	if (cfg[p.table.x+1].y>0.0) omega=TAU*ceil(cfg[p.table.x+1].y*omega/TAU)/cfg[p.table.x+1].y;
	float ratio=0.87*p.gravity/(omega*max(0.0001,cfg[p.table.x+0].z));
	float density=power*exp(-1.291*pow(ratio,4.0))*dk*dk*p.gravity/(2.0*omega*k);
	vec2 axis=vec2(mode)*dk/k;
	float facing=dot(axis,cfg[p.table.x+0].xy);
	float phase=omega*p.time*cfg[p.table.x+1].z*controls.z;
	vec2 a=spectrum(mode,slice,facing,density,phase);
	vec2 b=spectrum(-mode,slice,-facing,density,phase);
	vec2 height=0.5*(a+vec2(b.x,-b.y));
	vec2 horizontal=multiply(height,vec2(-axis.y,axis.x))*controls.y*cfg[p.table.x+1].w*k/(k+0.00001);
	return vec4(height,horizontal);
}

void main() {
	int row=int(gl_WorkGroupID.x),slice=int(gl_WorkGroupID.y);
	int rows=p.table.z;
	int base=p.table.y+slice*n*n;
	int scratch=p.table.y+16*n*n+slice*rows*n;
	int lane=int(gl_LocalInvocationID.x);
	for (int i=lane;i<n;i+=128) {
		int rev=int(bitfieldReverse(uint(i)) >> (32-findMSB(n)));
		// Store only the nonzero frequency rows. The column FFT still spans all n samples.
		int mode=i<n/2 ? i : i-n;
		line[rev]=vec4(0);
		if (abs(mode)<=rows/2) {
			if (p.stage==0) line[rev]=wave(ivec2(mode,row-rows/2),slice);
			else line[rev]=fft[scratch+(mode+rows/2)*n+row];
		}
	}
	barrier();
	for (int span=1;span<n;span*=2) {
		for (int i=lane;i<n/2;i+=128) {
			int k=(i/span)*2*span+i%span;
			float angle=TAU*float(i%span)/float(2*span);
			vec2 w=vec2(cos(angle),sin(angle));
			vec4 a=line[k],b=line[k+span];
			vec4 v=vec4(multiply(b.xy,w),multiply(b.zw,w));
			line[k]=a+v;
			line[k+span]=a-v;
		}
		barrier();
	}
	for (int i=lane;i<n;i+=128) {
		vec4 v=line[i];
		if (p.stage==0) fft[scratch+row*n+i]=v;
		else fft[base+i*n+row]=vec4(v.z,v.x,v.w,1);
	}
}
