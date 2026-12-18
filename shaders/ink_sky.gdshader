// Sky over the battlefield: paper at the horizon washing into a pale indigo-blue overhead, with
// slow ink-wash clouds (soft grey bellies, paper-white tops) drifting across.
shader_type sky;

uniform vec3 paper : source_color = vec3(0.88, 0.85, 0.77);
uniform vec3 zenith : source_color = vec3(0.62, 0.72, 0.80);
uniform vec3 cloud_ink : source_color = vec3(0.52, 0.54, 0.58);
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

void sky() {
	vec3 d = EYEDIR;
	float up = clamp(d.y, 0.0, 1.0);
	vec3 col = mix(paper, zenith, smoothstep(0.0, 0.3, up));
	if (d.y > 0.0) {
		vec2 q = d.xz / (d.y + 0.25) * 0.35 + vec2(TIME * 0.004, TIME * 0.002);
		float n = texture(noise_tex, q).r * 0.65 + texture(noise_tex, q * 2.7 + 0.3).r * 0.35;
		float body = smoothstep(0.5, 0.72, n);
		float belly = smoothstep(0.55, 0.85, texture(noise_tex, q * 1.3 + vec2(0.11, 0.07)).r);
		vec3 cl = mix(vec3(0.95, 0.94, 0.90), cloud_ink, belly * 0.6);
		col = mix(col, cl, body * smoothstep(0.0, 0.06, up) * 0.85);
	}
	COLOR = col;
}
