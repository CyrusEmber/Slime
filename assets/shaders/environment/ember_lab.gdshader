shader_type spatial;

// Stone is sampled in metres. Blender's second UV identifies the finish,
// independently of the colour variation supplied by the placement batch.
uniform sampler2D limestone : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D stone_detail : repeat_enable, filter_linear_mipmap;
uniform sampler2D minerals : repeat_enable, filter_linear_mipmap;
uniform sampler2D stone_response : repeat_enable, filter_linear_mipmap;
uniform mat4 room_inverse;
uniform vec2 flight;
uniform bool lime_render = false;
varying vec3 room;
varying vec3 plane;
varying vec3 axis;
varying float finish;

// Only the fine crack in the plaster needs a procedural contour.
float mineral(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 v = cell.xyxy + vec4(0.,0.,1.,1.);
	vec4 h = fract(v.xzxz * 0.1031 + v.yyww * 0.11369);
	h *= h + 33.33;
	h = fract(h * (h + h));
	return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}

#ifdef LIVE_MINERALS
// Same periodic lattice as the offline baker, including the shifted streaks.
float periodic_layer(vec2 at, vec2 period, float offset) {
	vec2 pos = fract(at) * period + fract(offset);
	vec4 v = mod(floor(pos).xyxy + vec4(0.0, 0.0, 1.0, 1.0), period.xyxy) + floor(offset);
	vec4 h = fract(v.xzxz * 0.1031 + v.yyww * 0.11369);
	h *= h + 33.33;
	h = fract(h * (h + h));
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(pos));
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}

vec4 live_minerals(vec2 tile) {
	// Match the baker's 256 px mip for pigment. Broader footprints keep
	// filtering in the distance, including the recessed sides of the joints.
	vec2 dx = dFdx(tile * 1024.0);
	vec2 dy = dFdy(tile * 1024.0);
	float lod = max(0.0, 0.5 * log2(max(max(dot(dx, dx), dot(dy, dy)), 1.0)));
	vec2 gs = vec2(textureLod(stone_detail, tile * 4.0, lod + 1.0).r,
			texture(stone_detail, tile).r);
	vec2 point = tile + gs * (0.14 * 0.91 / 4.0);
	float cloud = 0.50 * periodic_layer(point, vec2(7.0), 0.0)
			+ 0.30 * periodic_layer(point, vec2(21.0), 0.0)
			+ 0.20 * periodic_layer(point, vec2(59.0), 0.0);
	float streak = periodic_layer(point, vec2(31.0, 4.0), 12.6);
	return vec4(gs, cloud, streak);
}
#endif

void vertex() {
	room = (room_inverse * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	axis = abs(normalize(mat3(room_inverse) * MODEL_NORMAL_MATRIX * NORMAL));
	plane = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	finish = UV2.x;
}

void fragment() {
	vec3 n = normalize(axis);
	vec2 p = n.y > max(n.x,n.z) ? room.xz : (n.x > n.z ? room.zy : room.xy);
	vec4 deposits = vec4(0.0);
	vec2 grain;
	float grit, wear, pore;
	vec4 response = vec4(0.0);
	if (finish < 0.5) {
		// Both maps share a footprint. Keep high-frequency grit and height
		// dependent terms live so moving up the stairs doesn't repeat wet bands.
		vec2 tile = p * (0.91 / 4.0);
#ifdef LIVE_MINERALS
		deposits = live_minerals(tile);
#else
		deposits = texture(minerals, tile);
#endif
#ifndef BAKED_RESPONSE
		float pigment = deposits.r;
		float stain = deposits.g;
		response = vec4((1.28 * pigment + 0.70 * stain) / 1.98,
				(0.42 * pigment + 0.34 * stain) / 0.76,
				smoothstep(0.43, 0.68, stain + 0.34 * (pigment - 0.5)),
				smoothstep(0.39, 0.65, pigment));
#else
		response = texture(stone_response, tile);
#endif
		vec2 detail = texture(stone_detail, p * 4.3 + vec2(0.13)).rg;
		grain = vec2(deposits.r, detail.g);
		grit = detail.r;
		wear = clamp(response.r * 1.98 - 0.04 + 0.54 * (grit - 0.5), 0.26, 1.46);
		pore = texture(stone_detail, p * 12.0).r;
	} else {
		grain = texture(limestone, p * 0.91).rg;
		grit = texture(limestone, p * 4.3 + vec2(0.13)).r;
		float stain = texture(limestone, p * 0.24).r;
		wear = clamp(0.95 + 1.28*(grain.r-0.5) + 0.54*(grit-0.5) + 0.7*(stain-0.5),0.26,1.46);
		pore = texture(limestone, p * 12.0).r;
	}
	float grade = clamp(-room.z / flight.x,0.0,1.0) * flight.y;
	float height = max(0.0,room.y-grade);
	float damp = 1.0 - smoothstep(0.0,0.55,height);
	vec3 base = COLOR.rgb;
	float gloss = 0.0;
	float metal = 0.0;
	float bump = 0.0026;
	float erosion = 0.0;
	if (finish < 0.5) {
		float decay = smoothstep(0.52,0.66,0.76*response.g+0.24*grit+0.05*damp);
		base *= wear * mix(vec3(1.0),vec3(0.40,0.52,0.21), response.b * damp * 0.74);
		base *= (1.0 - 0.61*decay) * clamp(0.36 + 1.22*pore,0.45,1.36);
		gloss = 0.47 * damp * response.a;
		// Wet mortar, streaks beneath the vault and a chipped layer of lime.
		// Use the same scale on cut stones, the backing and the vault soffit.
		float cloud = deposits.b;
		float fleck = clamp((grain.r - 0.5) * 2.7 + (grit - 0.5) * 1.2,-0.45,0.45);
		float streak = deposits.a;
		float seep = max(damp, smoothstep(1.6,3.8,height) * (0.4 + 0.6 * streak));
		float patina = cloud + 0.20 * fleck + 0.18 * seep + 0.08 * streak;
		float deposit = smoothstep(0.57,0.94,patina);
		float pits = smoothstep(0.66,0.78,patina + 0.19 * (pore - 0.5));
		base *= clamp(0.90 + 0.82 * fleck + 0.43 * (cloud - 0.5),0.42,1.32);
		base *= mix(vec3(1.0),vec3(0.48,0.46,0.39),deposit);
		base *= mix(vec3(1.0),vec3(0.46,0.55,0.30),seep * pits);
		gloss += seep * deposit * 0.18;
		erosion = 0.005 * cloud - 0.003 * pits;
		bump = 0.007;
		if (lime_render) {
			float split = mineral(p * 0.86 + 2.1) + 0.14 * cloud + 0.05 * fleck;
			float width = max(0.002, fwidth(split) * 0.55);
			float crack = 1.0 - smoothstep(0.001,width + 0.001,abs(split - 0.56));
			crack *= smoothstep(0.27,0.58,cloud) * min(1.0,0.009 / width);
			base *= 1.0 - 0.87 * crack;
			erosion -= 0.005 * crack;
		}
	} else if (finish < 1.5) {
		vec2 wood = abs(plane.z) > abs(plane.y) && n.y > 0.75 ? plane.xz : UV;
		float rings = texture(limestone,wood*vec2(0.54,7.5)).r;
		base *= clamp(wear * (rings*1.6+0.12),0.23,1.42);
		grit = rings;
		bump = 0.0014;
	} else if (finish < 3.5) {
		float rust = smoothstep(0.54,0.72,grain.r * 0.55 + grit * 0.45);
		base = mix(base * wear,vec3(0.148,0.062,0.022),rust * 0.74);
		metal = (1.0-rust) * (finish > 2.5 ? 0.57 : 0.70);
		gloss = (finish > 2.5 ? 0.54 : 0.34) * (1.0-rust);
		bump = 0.00066;
	} else {
		base *= mix(1.0,wear,0.52);
		bump = 0.0006;
	}
	// Derive relief from screen-space height gradients without UV tangent seams.
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 u = cross(dy,NORMAL);
	vec3 v = cross(NORMAL,dx);
	float det = dot(dx,u);
	float relief = erosion + bump * (grain.r+grit*0.56+pore*0.21);
	vec3 grad = (dFdx(relief)*u + dFdy(relief)*v) * sign(det);
	NORMAL = normalize(max(abs(det),1e-8)*NORMAL - grad);
	float cavity = mix(0.68,1.0,smoothstep(0.0,0.32,height));
	cavity *= 1.0 - smoothstep(2.5,4.5,height)*0.65;
	ALBEDO = base * cavity;
	ROUGHNESS = clamp(0.92 - gloss + (grain.g-0.75)*0.19,0.24,1.0);
	METALLIC = metal;
	AO = 0.32 + 0.26 * clamp(wear,0.0,1.0);
}
