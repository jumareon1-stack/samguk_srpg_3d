// Backdrop peaks and pillar cliffs (봉우리·석주) in light-colour landscape style (淺絳/靑綠):
// axe-cut vertical strokes (皴), ochre lower faces turning blue-green toward the crown, dark ink
// on the silhouette, pine dabs on the top, and the foot dissolving into mist.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 paper : source_color = vec3(0.88, 0.85, 0.77);
uniform vec3 ink : source_color = vec3(0.10, 0.09, 0.08);
uniform vec3 ochre : source_color = vec3(0.62, 0.50, 0.33);
uniform vec3 jade : source_color = vec3(0.30, 0.44, 0.42);
uniform float mist_top = 1.2;      // world y below which the foot fades into paper

varying vec3 wpos;
varying vec3 wnorm;
varying float hfrac;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	hfrac = UV.y;                   // 0 foot .. 1 crown (set by the mesh builder)
}

float n1(vec2 p) { return texture(noise_tex, p).r; }

void fragment() {
	float ang = atan(wnorm.z, wnorm.x);
	vec2 hp = vec2(wpos.x + wpos.z, wpos.y);
	// 斧劈皴: long vertical strokes, broken by a slower noise
	float cun = smoothstep(0.52, 0.8, n1(vec2(hp.x * 1.6, hp.y * 0.18) + 0.13)) * smoothstep(0.3, 0.6, n1(hp * 0.25 + 0.7));
	float cun2 = smoothstep(0.6, 0.85, n1(vec2(hp.x * 4.0, hp.y * 0.4) + 0.51));
	vec3 col = mix(ochre, jade, smoothstep(0.25, 0.85, hfrac + (n1(hp * 0.3) - 0.5) * 0.3));
	col *= 0.85 + 0.3 * n1(hp * 0.8);
	col = mix(col, ink, clamp(cun * 0.75 + cun2 * 0.35, 0.0, 1.0));
	// silhouette: dark where the face turns away from the view
	float rim = 1.0 - abs(dot(normalize(NORMAL), vec3(0.0, 0.0, 1.0)));
	col = mix(col, ink, smoothstep(0.6, 0.95, rim) * 0.7);
	// flat-ish tops get grass and pine dabs
	float top = smoothstep(0.55, 0.85, wnorm.y);
	float pine = smoothstep(0.62, 0.8, n1(wpos.xz * 2.3 + 0.3));
	col = mix(col, mix(vec3(0.34, 0.44, 0.30), vec3(0.08, 0.14, 0.10), pine), top * 0.85);
	// mist at the foot
	float mist = 1.0 - smoothstep(mist_top - 0.9, mist_top + 0.6 + n1(wpos.xz * 0.2) * 0.8, wpos.y);
	ALBEDO = mix(col, paper, mist);
	EMISSION = paper * mist * 0.85;
	ROUGHNESS = 1.0;
}
