// 시험: 장수 붓 외곽선. 굵기가 자리마다 들쭉날쭉해 붓으로 그은 선처럼 보인다.
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;

uniform float grow = 0.03;
uniform vec3 ink : source_color = vec3(0.05, 0.04, 0.04);
uniform float push = 0.012;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	float w = 0.25 + 1.5 * vnoise(VERTEX * 5.0);
	VERTEX += NORMAL * grow * w;
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION.z *= (1.0 - push);
}

void fragment() {
	ALBEDO = ink;
}
