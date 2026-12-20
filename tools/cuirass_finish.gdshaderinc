// Trial-only material response. UV holds membership and signed curvature.
uniform int finish_stage = 1;
uniform int chest_role = 0;

float forge_hash(vec2 p) {
	vec3 t = fract(p.xyx * vec3(.1031, .11369, .13787));
	t += dot(t, t.yzx + 19.19);
	return fract((t.x + t.y) * t.z);
}

float forge_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = smoothstep(vec2(0.), vec2(1.), fract(p));
	return mix(mix(forge_hash(cell), forge_hash(cell + vec2(1,0)), f.x),
		mix(forge_hash(cell + vec2(0,1)), forge_hash(cell + vec2(1)), f.x), f.y);
}

void chest_finish(vec3 p, vec2 flags, inout vec3 tint, inout float dry,
		inout float metallic, inout vec3 normal) {
	vec2 q = vec2(atan(p.x, p.z) * .107, p.y) * 1000.;
	float footprint = max(length(dFdx(q)), length(dFdy(q)));
	float patch = forge_noise(q / 14.) * .6 + forge_noise(q / 4.7) * .4;
	float fine = forge_noise(q / 1.1);
	float grain = forge_noise(q * vec2(.21, 4.6)) - .5;
	float taper = 1. - smoothstep(.08, .38, footprint);
	if (finish_stage == 4) {
		// Follow the fan of the engraving instead of horizontal stock grain.
		vec2 arc = vec2(atan(q.x, max(q.y - 684., 1.)) * 138., length(q - vec2(0.,684.)));
		arc.x += .17 * forge_noise(q*.39) + .38 * forge_noise(q*.075);
		grain = .65*forge_noise(arc*vec2(3.1,.19)) + .35*forge_noise(arc*vec2(5.3,.38)) - .5;
	}
	float dent = (forge_noise(q / 6.) - .5) * .083 + (forge_noise(q / 2.7) - .5) * .024;
	float relief = dent + grain * .008 * taper;
	vec2 gradient = vec2(dFdx(relief), dFdy(relief)) / max(.035, footprint);
	if (flags.x < .5) { return; }
	bool wire = chest_role == 1;
	bool edge = chest_role == 2;
	bool brass = wire || edge || chest_role == 3;
	bool steel = chest_role == 4;
	bool score = chest_role == 5;
	bool polish = chest_role == 6;
	if (finish_stage == 4 && (steel || wire || edge || score)) {
		float convex = smoothstep(.04,.6,flags.y*2.-1.);
		float patina = .56*patch + .27*fine + .17*forge_noise(q/31.);
		float ridge = 1.-smoothstep(.001,.005,abs(p.x));
		float rub = convex*smoothstep(.28,.77,patina);
		vec3 iron = vec3(.103,.089,.078) * (.77+.43*patina);
		vec3 gold = vec3(.54,.305,.124);
		if (steel) {
			tint = iron * (1.+.14*grain*taper);
			dry = .466 + (patina-.5)*.20 + grain*.092*taper - .08*rub;
			metallic = .83;
		} else if (wire) {
			float crest = smoothstep(.66,.91,flags.x);
			float opening = smoothstep(.751,.89,p.y);
			float reveal = (.20+.80*crest)*(.24+.69*opening)*(.83+.33*patina);
			tint = mix(iron*.86, gold, reveal);
			dry = mix(.49,.32,reveal) - .052*rub;
		} else if (edge) {
			tint = gold*(.52+.45*ridge+.32*rub+.18*patina);
			dry = .392 - .063*ridge - .063*rub + (patina-.5)*.12;
		} else {
			tint = mix(tint,iron*.43,.63);
			dry = .54;
		}
		vec3 texture_slope = vec3(-gradient.x,gradient.y,0.);
		normal = normalize(normal + (steel ? .62 : .18)*(texture_slope-normal*dot(texture_slope,normal)));
		return;
	}
	if (wire || edge) {
		tint *= wire ? .60 : .75;
		dry += wire ? .105 : .074;
	}
	if (finish_stage >= 2) {
		float curvature = flags.y * 2. - 1.;
		float raised = smoothstep(.055, .59, curvature);
		float hollow = smoothstep(.06, .52, -curvature);
		float ridge = 1. - smoothstep(.001, .006, abs(p.x));
		float contact = max(ridge, 1. - smoothstep(.007, .045, abs(p.y - .75)));
		float abrasion = smoothstep(.26, .76, .69*patch + .31*fine);
		float rubbed = clamp((raised*.88 + contact*.42) * (.16 + .84*abrasion), 0., 1.);
		float grime = clamp(hollow*.76 + (score ? .25 : .0), 0., 1.) * (1.15 - .65*patch);
		if (polish) { rubbed = max(rubbed, .64); }
		tint *= 1. - .42*grime;
		dry += .16*grime;
		metallic *= 1. - .20*grime;
		vec3 bright = brass ? vec3(.81,.418,.124) : vec3(.26,.199,.15);
		tint = mix(tint, bright, rubbed*(brass ? .48 : .36));
		dry = mix(dry, .24, rubbed*.8);
		if (finish_stage >= 3 && (brass || steel)) {
			float strength = steel ? 1. : .38;
			float cloud = forge_noise(q/24.) - .5;
			float variation = (patch-.5)*.21 + cloud*.14 + grain*.13*taper;
			dry += strength * variation;
			tint *= 1. + strength * (cloud*.20 + (fine-.5)*.08);
			vec3 delta = vec3(-gradient.x, gradient.y, 0.);
			normal = normalize(normal + strength*(delta - normal*dot(delta, normal)));
		}
	}
	dry = clamp(dry, .14, .9);
}
