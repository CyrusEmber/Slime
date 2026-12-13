#[compute]
#version 450

// One moving tile in world XZ. State is surface offset, two discharges and
// breaking-water tracer mass. The RK predictor and corrector never alias.
layout(local_size_x=8, local_size_y=8) in;
layout(set=0,binding=0,rgba32f) uniform readonly image2D state_in;
layout(set=0,binding=1,rgba32f) uniform readonly image2D original;
layout(set=0,binding=2,rgba32f) uniform writeonly image2D state_out;
layout(set=0,binding=3) uniform sampler2D bed;
layout(set=0,binding=4,std430) buffer Crest { vec4 samples[]; };
// World-space backtrace offset (metres), signed spin and convergence.
layout(set=0,binding=5) uniform sampler2D history_in;
layout(set=0,binding=6,rgba16f) uniform writeonly image2D history_out;
layout(push_constant, std430) uniform Params {
	vec4 grid;       // origin, cell spacing, signed substep (-predict, +correct, 0 gather)
	vec3 lake;       // extent, level, active layer depth
	uint following;  // trailing current in m/s, packed half2
	vec4 body;       // centre, radius, positive load or negative sleep damping (1/s)
	vec2 motion;
	int shift;       // signed 16-bit texel shifts, X then Z
	int rotation;    // signed 10-bit speeds down XZ and yaw, bit 30 enables Crest bow
	vec4 returns[4]; // landing position, horizontal impulse
} p;

const float g = 9.81;
const float dry = 0.003;
const ivec2 X = ivec2(1,0);
const ivec2 Z = ivec2(0,1);

float depth_at(ivec2 i) {
	vec2 xz = p.grid.xy + (vec2(i) + 0.5) * p.grid.z;
	float depth = p.lake.y - textureLod(bed, xz / p.lake.x + 0.5, 0.0).r;
	return clamp(depth, 0.0, p.lake.z);
}

bool outside(ivec2 i) {
	return any(lessThan(i,ivec2(0))) || any(greaterThanEqual(i,imageSize(state_in)));
}

vec4 read_cell(ivec2 i) {
	return outside(i) ? vec4(0) : imageLoad(state_in,i);
}

// Monotonized central limiter. Reconstruct the FREE SURFACE over a sloping bed.
vec4 slope(vec4 a, vec4 b) {
	return (sign(a) + sign(b)) * min(min(abs(a),abs(b)),0.25*abs(a+b));
}

vec4 flux(vec4 q, float un, vec2 axis) {
	return q * un + vec4(0,0.5*g*q.x*q.x*axis,0);
}

// Hydrostatic reconstruction at the shallower face. Remove the resting
// pressure on this side of the bed step (zero net acceleration at rest).
vec4 hll(vec4 l, vec4 r, vec2 axis, float depth, float rest) {
	if (depth < dry) return vec4(0);
	l.x = max(dry, depth+l.x);
	r.x = max(dry, depth+r.x);
	l.yz *= min(1.0,1.3*l.x/max(1e-6,length(l.yz)));
	r.yz *= min(1.0,1.3*r.x/max(1e-6,length(r.yz)));
	float u = dot(l.yz,axis)/l.x;
	float v = dot(r.yz,axis)/r.x;
	float a = sqrt(g*l.x), b = sqrt(g*r.x);
	float lo = min(0.0,min(u-a,v-b));
	float hi = max(0.0,max(u+a,v+b));
	vec4 f = (hi*flux(l,u,axis)-lo*flux(r,v,axis)+lo*hi*(r-l))/(hi-lo);
	float h = max(dry,depth+rest);
	f.yz -= axis*(0.5*g*h*h);
	return f;
}

vec4 divergence(ivec2 i, ivec2 j, ivec2 axis, vec4 q, float d) {
	vec4 a=read_cell(j-axis), b=read_cell(j+axis);
	vec4 s=0.5*slope(q-a,b-q);
	vec4 left=a+0.5*slope(a-read_cell(j-2*axis),q-a);
	vec4 right=b-0.5*slope(b-q,read_cell(j+2*axis)-b);
	return hll(q+s,right,vec2(axis),min(d,depth_at(i+axis)),q.x)
			- hll(left,q-s,vec2(axis),min(d,depth_at(i-axis)),q.x);
}

// Curl of the surface velocity, using the same shifted stencil as the flux.
// A dry neighbour has no discharge. Limit the correction near the wet front.
vec2 velocity_at(ivec2 i, ivec2 j) {
	vec4 q = read_cell(j);
	return q.yz / max(0.025, depth_at(i) + q.x);
}

float curl_at(ivec2 i, ivec2 j) {
	vec2 dx = velocity_at(i+X,j+X) - velocity_at(i-X,j-X);
	vec2 dz = velocity_at(i+Z,j+Z) - velocity_at(i-Z,j-Z);
	return (dx.y - dz.x) / (2.0 * p.grid.z);
}

// Scan the leading waterline, returning only the strongest crest per sector.
// The CPU can animate the membrane without reading the full grid back.
void gather_rim(int k) {
	vec2 heading = normalize(p.motion);
	float angle = (float(k)/31.0-0.5)*4.64;
	vec2 dir = mat2(heading,vec2(-heading.y,heading.x))*vec2(cos(angle),sin(angle));
	vec4 best = vec4(0);
	for (int n=0;n<7;n++) {
		vec2 world = p.body.xy + dir*(p.body.z*0.80 + float(n)*p.grid.z);
		ivec2 i = ivec2(floor((world-p.grid.xy)/p.grid.z));
		vec4 q = read_cell(i);
		vec2 u = q.yz/max(0.02,depth_at(i)+q.x);
		float fall = q.x - read_cell(i+ivec2(round(dir))).x;
		float steep = max(0.0,fall)/p.grid.z;
		float energy = max(0.0,q.x)*6.0 + max(0.0,dot(u,dir))*0.6 + 0.50*steep;
		if (energy > best.w) best = vec4(q.x,u,energy);
	}
	samples[k] = best;
}

// Mean height and first angular harmonic at the floating skin. The mean
// lifts the gel, differences across the ring raise one side first.
void gather_support() {
	vec3 support = vec3(0);
	for (int k=0; k<16; ++k) {
		float a = 6.2831853 * float(k) / 16.0;
		vec2 dir = vec2(cos(a),sin(a));
		vec2 world = p.body.xy + dir*(p.body.z + p.grid.z);
		ivec2 cell = ivec2(floor((world - p.grid.xy)/p.grid.z));
		float level = 0.064 * tanh(1.52 * read_cell(cell).x / 0.064);
		support += vec3(2.0*dir.x,1.0,2.0*dir.y)*level;
	}
	samples[32] = vec4(support/16.0,0.0);
}

void main() {
	ivec2 i=ivec2(gl_GlobalInvocationID.xy);
	if (p.grid.w == 0.0) {
		if (i.y==0 && p.body.w>0.0) gather_rim(i.x);
		if (i.y==1 && i.x==0) gather_support();
		return;
	}
	if (outside(i)) return;
	bool predictor = p.grid.w < 0.0;
	float d=depth_at(i);
	if (d<dry) {
		imageStore(state_out,i,vec4(0));
		if (!predictor) imageStore(history_out,i,vec4(0));
		return;
	}

	ivec2 old = i + ivec2(bitfieldExtract(p.shift, 0, 16), p.shift >> 16);
	ivec2 j = predictor ? old : i;
	vec4 q=read_cell(j);
	float dt=abs(p.grid.w);
	vec4 div = divergence(i,j,X,q,d)+divergence(i,j,Z,q,d);
	vec4 next = q - (dt/p.grid.z)*div;
	float h = max(dry,d+q.x);
	vec2 u = q.yz/h;
	vec2 world = p.grid.xy + (vec2(i)+0.5)*p.grid.z;
	vec2 offset = world-p.body.xy;
	float r = length(offset);
	float compression = -div.x / (p.grid.z * h);
	float breaking = smoothstep(0.45, 1.8, compression) * smoothstep(0.16, 0.53, length(u));
	// Recover the rolling motion lost to numerical diffusion. Confinement
	// follows the signed shear already present in the two streams.
	float spin = 0.0;
	if (h > 0.04 && dot(u,u) > 0.0004) {
		spin = curl_at(i,j);
		vec2 grad = abs(vec2(curl_at(i+X,j+X),curl_at(i+Z,j+Z)))
				- abs(vec2(curl_at(i-X,j-X),curl_at(i-Z,j-Z)));
		vec2 normal = grad / max(0.25,length(grad));
		float strength = clamp(spin,-6.0,6.0) * p.grid.z * 2.8 * smoothstep(0.04,0.15,d);
		next.yz += dt*h*strength*vec2(normal.y,-normal.x);
		breaking += smoothstep(1.0,4.0,abs(spin))*smoothstep(0.15,0.75,compression)*0.54;
	}
	if ((p.rotation & 0x3fffffff) != 0 && r < 1.8*p.body.z) {
		vec2 n = offset / max(r, 0.001);
		float gap = (r - p.body.z) / max(0.08, 0.22*p.body.z);
		float band = exp(-gap*gap);
		float swirl = float(bitfieldExtract(p.rotation,20,10))/128.0;
		if (swirl != 0.0) {
			vec2 tangent = vec2(n.y, -n.x);
			float slip = swirl - dot(u,tangent);
			next.yz += dt*h*band*(1.28*slip*tangent + 0.20*abs(slip)*n);
			breaking += band*smoothstep(0.4,2.2,abs(slip))*(0.24 + 0.50*breaking);
		}
		// Convert the descending skin's dynamic pressure to radial momentum.
		// The flux builds the crest outside the footprint without adding mass.
		vec2 down = vec2(bitfieldExtract(p.rotation,0,10),bitfieldExtract(p.rotation,10,10))/128.0;
		float plunge = max(0.0,dot(down,n));
		// On the receding side, entrainment carries the falling water
		// forward. Its sideways momentum still spreads the two shoulders.
		float retreat = smoothstep(0.0,sqrt(g*d),-dot(p.motion,n));
		vec2 carry = p.motion / max(1.5, length(p.motion));
		vec2 jet = n + 1.62*retreat*carry;
		float pressure = min(5.0,1.08*plunge*plunge);
		float reaction = max(0.0,pressure - 2.3*max(0.0,dot(u,jet)));
		next.yz += dt*h*band*reaction*jet;
		breaking += band*smoothstep(0.4,2.1,plunge)*0.83;
	}
	if (p.following != 0u && r < 3.0*p.body.z) {
		// Momentum shed by the two flank streams converges astern.
		// Apply it upstream of the skin, without adding any water.
		vec2 current = unpackHalf2x16(p.following);
		vec2 axis = current / max(0.001,length(current));
		vec2 side = vec2(-axis.y,axis.x);
		vec2 arm = vec2(dot(offset,axis),dot(offset,side))/p.body.z;
		vec2 gap = (arm + vec2(1.88,0.0)) / vec2(0.46,0.74);
		float weight = exp(-dot(gap,gap));
		vec2 jet = current - 0.78*length(current)*arm.y*side;
		next.yz += dt*h*weight*8.0*(jet-u);
	}
	if (p.body.w < 1.0 && r < 1.3*p.body.z) {
		// As the push unloads the skin still intercepts incoming water.
		// Remove inward discharge, leaving tangential flow free to go
		// around the body. Continuity piles the returning wake up outside.
		vec2 n = offset / max(r,0.001);
		float gap = (r - 0.865*p.body.z) / max(p.grid.z,0.15*p.body.z);
		float band = exp(-gap*gap)*(1.0-max(0.0,p.body.w));
		float inward = max(0.0,-dot(u,n));
		next.yz += dt*h*band*42.0*inward*n;
	}
	if (p.body.w>0.0 && r<1.8*p.body.z) {
		// Push the wetted strip, letting the continuity flux displace the water.
		vec2 normal = offset/max(r,0.001);
		float band = (r-p.body.z)/max(0.085,0.24*p.body.z);
		float wet = exp(-band*band)*p.body.w;
		float approach = dot(p.motion-u,normal);
		float pressure = max(0.0,approach);
		vec2 tangent = p.motion - normal*dot(p.motion,normal);
		// A curved moving boundary diverts the incident stream sideways.
		// The flank current then collapses back into the low wake behind it.
		float shear = length(tangent);
		float shoulder = shear*shear/max(0.1,length(p.motion));
		float outward = 2.25*pressure + 0.9*min(0.0,approach) + 1.16*shoulder;
		vec2 heading = p.motion / max(0.01, length(p.motion));
		float behind = smoothstep(0.05, 0.80, -dot(normal,heading));
		// The displaced side streams turn into the opening behind the body.
		outward -= behind * 1.55 * shoulder;
		// Crest replaces the radial drive. Keep tangential transport and spin.
		if ((p.rotation & (1 << 30)) == 0) next.yz += dt*h*wet*normal*outward;
		next.yz += dt*h*wet*0.82*tangent;
		// Roll the two separated streams in opposite directions at the
		// trailing shoulders. Only the contact injects angular momentum.
		vec2 side = vec2(-heading.y, heading.x);
		float bank = sign(dot(side,offset));
		vec2 core = (-0.47*heading + 0.84*bank*side)*p.body.z;
		vec2 arm = (offset-core)/max(0.10,0.41*p.body.z);
		vec2 roll = bank * vec2(-arm.y,arm.x) * exp(-dot(arm,arm));
		next.yz += dt*h*roll*(3.35*p.body.w*min(2.6,length(p.motion)));
		breaking += wet * smoothstep(0.8,2.1,abs(approach)+0.84*shear)
				* (0.22+0.78*behind);
	}
	for (int n=0;n<4;n++) {
		vec4 hit=p.returns[n];
		vec2 delta=world-hit.xy;
		float dist2=dot(delta,delta);
		if (dist2<0.08 && dot(hit.zw,hit.zw)>0.0) {
			float weight=exp(-dist2/0.009);
			next.yz += dt*h*weight*(hit.zw + delta*length(hit.zw)*12.0);
			breaking += 1.8*weight;
		}
	}
	next.w += dt*h*min(1.0,breaking)*5.0;
	if (!predictor) next=0.5*(next+(outside(old)?vec4(0):imageLoad(original,old)));

	// Absorbing boundary. Limit depth and speed to the bounds used by the CFL step.
	vec2 edge = min(vec2(i),vec2(imageSize(state_in)-1-i));
	float sponge = 1.0-smoothstep(0.0,1.1,min(edge.x,edge.y)*p.grid.z);
	float t = predictor ? 0.0 : dt;
	// Let the low, outgoing wave travel. Dissipate fast near-body flow
	// separately so a long swim does not keep accelerating the wake.
	float settling = max(0.0, -p.body.w);
	next *= exp(-t*(0.10 + 11.0*sponge + settling));
	next.x = clamp(next.x,max(dry-d,-0.11),0.11);
	float water = d+next.x;
	float speed = length(next.yz) / water;
	float drag = 0.24 + smoothstep(0.24, 0.85, speed);
	next.yz *= min(1.0,1.3/max(speed,1e-6))*exp(-t*drag);
	next.w = clamp(next.w*exp(-t*1.62),0.0,water);
	if (!predictor) {
		// Backtrace through the completed current. The source coordinates
		// include the window shift, so old foam stays in the lake on turns.
		vec2 velocity = next.yz / max(0.025, water);
		vec2 src = (vec2(old) + 0.5 - velocity * dt / p.grid.z) / vec2(imageSize(state_in));
		vec4 memory = outside(old) ? vec4(0.0) : textureLod(history_in,src,0.0);
		memory.xy = (memory.xy + dt * velocity) * exp(-1.62 * dt);
		memory.zw = mix(memory.zw,clamp(vec2(spin,compression),-8.0,8.0),1.0-exp(-dt*8.0));
		imageStore(history_out,i,memory * exp(-dt*(11.0*sponge + settling)));
	}
	imageStore(state_out,i,next);
}
