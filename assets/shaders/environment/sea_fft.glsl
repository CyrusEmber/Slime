#[compute]
#version 450

// One workgroup per row or column. Two complex transforms carry three
// real fields: elevation, and horizontal displacement packed as X + iZ.
layout(local_size_x = 256) in;
layout(set=0,binding=0,rgba32f) uniform image2DArray rows;
layout(set=0,binding=1,rgba16f) uniform image2DArray displacement;
layout(set=0,binding=2,rgba16f) uniform image2DArray slopes;
layout(set=0,binding=3,std430) readonly buffer Spectrum {
	vec4 bands[14]; // linear spectrum density, chop, reserved
};
layout(push_constant, std430) uniform Control {
	vec4 clock; // pass, seconds, seed, active layers
	vec4 wind;  // heading unit vector, speed, alignment
	vec4 tiles;
} p;

const float TAU = 6.28318530718;
shared vec4 line[256];

// Crest 5.10 FFTSpectrum.compute. Keep the RNG sequence independent of
// scheduling and use the profile seed as a stream offset.
uint wang(uint n) {
	n = (n ^ 61u) ^ (n >> 16);
	n *= 9u;
	n ^= n >> 4;
	n *= 0x27d4eb2du;
	return n ^ (n >> 15);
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
	float alignment = p.wind.w;
	float turbulence = p.tiles.w;
	float weight = max(cosine,mix(1.0,0.1,alignment))*mix(0.25,1.5,alignment);
	float aligned = 2.0*weight*pow(abs(cosine),mix(1.0,16.0,alignment));
	float turbulent = mix(0.63661977236*pow(max(0.0,cosine),2.0),0.33661977236,turbulence);
	return mix(turbulent,aligned,alignment*(1.0-turbulence));
}

vec2 spectrum(ivec2 coord,int slice,float facing,float density,float phase) {
	ivec2 index = coord+128;
	uint rng = wang(uint(slice*65536+index.y*256+index.x)+uint(p.clock.z));
	float forward = gaussian(rng)*sqrt(2.0*density*spread_power(facing));
	float backward = gaussian(rng)*sqrt(2.0*density*spread_power(-facing));
	float a = TAU*uniform_sample(rng)+phase;
	float b = TAU*uniform_sample(rng)-phase;
	return 1.5*(forward*vec2(cos(a),-sin(a))+backward*vec2(cos(b),-sin(b)));
}

vec4 wave(ivec2 id, int layer) {
	// Pack exact powers-of-two world sizes into three periodic output maps.
	// Each slice occupies the square frequency annulus [4,8), except the
	// longest slice which also includes the low modes. DC is always zero.
	ivec2 mode = (id+128)%256-128;
	int highest = max(abs(mode.x),abs(mode.y));
	if (highest==0 || highest>=32) return vec4(0);
	int scale = highest<8 ? 1 : (highest<16 ? 2 : 4);
	if ((layer==1 && scale>2) || (layer!=0 && highest<4) || any(notEqual(mode%scale,ivec2(0)))) return vec4(0);
	ivec2 coord = mode/scale;
	float size = p.tiles[layer]/float(scale);
	int slice = int(round(log2(size)))+1;
	float dk = TAU/size;
	float k = dk*length(vec2(coord));
	float octave = clamp(log2(TAU/k)+4.0,0.0,13.0);
	int band = int(octave);
	float power = mix(bands[band].x,bands[min(13,band+1)].x,fract(octave));
	float omega = sqrt(9.81*k);
	float ratio = 0.87*9.81/(omega*max(0.01,p.wind.z));
	float density = power*exp(-1.291*pow(ratio,4.0))*dk*dk*9.81/(2.0*omega*k);
	vec2 axis = vec2(coord)*dk/k;
	float facing = dot(axis,p.wind.xy);
	vec2 a = spectrum(coord,slice,facing,density,omega*p.clock.y);
	vec2 b = spectrum(-coord,slice,-facing,density,omega*p.clock.y);
	// Project onto real fields before packing both horizontal transforms.
	vec2 h = 0.5*(a+vec2(b.x,-b.y));
	vec2 drift = multiply(h,vec2(-axis.y,axis.x))*bands[band].y*k/(k+0.00001);
	return vec4(h,drift);
}

vec3 sample_at(ivec3 q) {
	return imageLoad(displacement,ivec3((q.xy+256)%256,q.z)).xyz;
}

void main() {
	int i = int(gl_LocalInvocationID.x);
	int j = int(gl_WorkGroupID.x);
	int layer = int(gl_WorkGroupID.y);
	int pass_id = int(p.clock.x);
	ivec3 q = ivec3(i,j,layer);
	if (pass_id == 2) {
		float scale = 128.0/p.tiles[layer];
		ivec3 x = ivec3(1,0,0), z = ivec3(0,1,0);
		vec3 dx = (sample_at(q+x)-sample_at(q-x))*scale;
		vec3 dz = (sample_at(q+z)-sample_at(q-z))*scale;
		float jac = (1.0+dx.x)*(1.0+dz.z) - dx.z*dz.x;
		// Transform both slope components through the displaced surface Jacobian.
		vec2 grad = vec2((1.0+dz.z)*dx.y-dx.z*dz.y,
				(1.0+dx.x)*dz.y-dz.x*dx.y)/max(0.3,jac);
		imageStore(slopes,q,vec4(grad,jac,smoothstep(0.25,0.78,1.0-jac)));
		return;
	}
	int rev = int(bitfieldReverse(uint(i)) >> 24);
	line[rev] = pass_id == 0 ? wave(q.xy,layer) : imageLoad(rows,q.yxz);
	barrier();
	for (int span=1; span<256; span*=2) {
		int base = i & ~span;
		float angle = TAU*float(i & (span-1))/float(2*span);
		vec2 w = vec2(cos(angle),sin(angle));
		vec4 even = line[base], odd = line[base+span];
		vec4 v = vec4(multiply(odd.xy,w),multiply(odd.zw,w));
		barrier();
		line[i] = even + ((i & span)==0 ? v : -v);
		barrier();
	}
	vec4 result = line[i];
	if (pass_id == 0) imageStore(rows,q,result);
	else imageStore(displacement,q.yxz,vec4(result.z,result.x,result.w,0.0));
}
