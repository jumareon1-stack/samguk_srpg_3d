// Distant ink mountains painted on the inside of an open cylinder around the map.
// Three ridge layers (far = pale, near = dark); each is darkest along its ridge line and
// dissolves into mist below. Noise is sampled on a circle, so there is no seam.
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 paper : source_color = vec3(0.88, 0.85, 0.77);
uniform vec3 ink : source_color = vec3(0.10, 0.09, 0.08);
uniform float height = 14.0;
uniform vec3 bases = vec3(0.52, 0.44, 0.34);   // ridge base per layer (far, mid, near), 0..1 of height
uniform vec3 amps = vec3(0.30, 0.26, 0.20);
uniform vec3 tones = vec3(0.38, 0.6, 0.85);
// 담채 ridge colours: far = pale indigo, mid = blue-green, near = ochre-tinged ink
uniform vec3 tint_far : source_color = vec3(0.30, 0.40, 0.52);
uniform vec3 tint_mid : source_color = vec3(0.22, 0.34, 0.34);
uniform vec3 tint_near : source_color = vec3(0.16, 0.14, 0.11);

varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

float ridge(float ang, float f, float seed) {
	vec2 q = vec2(cos(ang), sin(ang)) * f + seed;
	return texture(noise_tex, q).r * 0.7 + texture(noise_tex, q * 3.1 + 0.3).r * 0.3;
}

void fragment() {
	float ang = atan(lp.z, lp.x);
	float y = lp.y / height + 0.5;
	vec3 col = paper;
	float freqs[3] = float[](0.35, 0.6, 1.0);
	for (int i = 0; i < 3; i++) {
		float top = bases[i] + (ridge(ang, freqs[i], float(i) * 0.31) - 0.35) * amps[i] * 2.0;
		float inside = smoothstep(top + 0.004, top - 0.004, y);
		float k = smoothstep(top - 0.32, top - 0.01, y);
		float streak = 0.8 + 0.4 * texture(noise_tex, vec2(ang * 3.0, y * 9.0) + float(i)).r;
		vec3 ti = i == 0 ? tint_far : (i == 1 ? tint_mid : tint_near);
		// colour sits in the mist-washed body; the ridge line itself stays dark ink
		vec3 body = mix(ti, ink, k * 0.55);
		vec3 layer = mix(paper, body, clamp(tones[i] * (0.25 + 0.75 * k) * streak, 0.0, 1.0));
		col = mix(col, layer, inside * smoothstep(0.02, 0.3, y));  // mist at the foot
	}
	ALBEDO = col;
}
