// One painted backdrop layer (ink only, alpha = ink density) wrapped around the map on the inside
// of a cylinder. Several layers at different radii stack like a scroll painting and shift against
// each other as the camera turns. Drawn after the ink post pass (they are already ink).
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled, depth_draw_never;

uniform sampler2D tex : source_color, filter_linear, repeat_enable;
uniform float bottom = -10.0;   // world y of the image's lower edge
uniform float top = 0.0;        // world y of the image's upper edge
uniform float repeat_u = 4.0;   // image repeats around the ring (keeps its aspect)
uniform float offset_u = 0.0;
uniform float opacity = 1.0;
uniform vec3 paper : source_color = vec3(0.88, 0.85, 0.77);
uniform float haze = 0.0;       // 0 = full ink, 1 = melted into paper (aerial perspective)
// angular windows around the ring (u: 0.5 = east, 0/1 = west, 0.25 = north): centres a, b and half width
// mode 0 = none, 1 = cut the layer there (a river running off into the distance), 2 = show only there
uniform vec3 window = vec3(0.0, 0.5, 0.06);
uniform int window_mode = 0;

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - MODEL_MATRIX[3].xyz;
}

void fragment() {
	float v = (wp.y + MODEL_MATRIX[3].y - bottom) / (top - bottom);
	if (v < 0.0 || v > 1.0) discard;
	float u = atan(wp.z, wp.x) / 6.2831853 + 0.5;
	vec4 c = textureLod(tex, vec2(u * repeat_u + offset_u, 1.0 - v), 0.0);
	// 담채: the farther (hazier) the layer, the more its ink leans to indigo; near layers keep a warm ochre-green
	float l = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	vec3 wash = mix(vec3(0.20, 0.24, 0.17), vec3(0.30, 0.40, 0.54), smoothstep(0.0, 0.6, haze));
	vec3 tinted = mix(c.rgb, wash * (0.6 + l * 1.4), 0.45 * (1.0 - l));
	ALBEDO = mix(tinted, paper, haze);
	float win = 0.0;
	if (window_mode != 0) {
		float da = abs(fract(u - window.x + 0.5) - 0.5);
		float db = abs(fract(u - window.y + 0.5) - 0.5);
		win = max(1.0 - smoothstep(window.z * 0.55, window.z, da), 1.0 - smoothstep(window.z * 0.55, window.z, db));
	}
	float wmask = window_mode == 1 ? 1.0 - win : (window_mode == 2 ? win : 1.0);
	ALPHA = c.a * opacity * smoothstep(0.0, 0.2, v) * wmask;
}
