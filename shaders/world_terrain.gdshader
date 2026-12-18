// 월드맵 3D: 대륙 지형을 수묵으로. height_tex (r 높이, g 물, b 땅) 를 정점 높이와 색에 쓴다.
// 평지 = 한지색, 높을수록 먹 번짐, 비탈은 마른붓 획, 물은 쪽빛 먹, 바다는 옅은 청회색, 세력 판도는 territory_tex 로 물들임.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D height_tex : filter_linear, repeat_disable;
uniform sampler2D territory_tex : filter_linear, repeat_disable;   // rgb faction colour, a strength
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec2 world_size = vec2(104.0, 96.6);
uniform float height_scale = 3.2;
uniform vec3 paper : source_color = vec3(0.9, 0.86, 0.76);
uniform vec3 ink : source_color = vec3(0.12, 0.1, 0.08);
uniform vec3 water : source_color = vec3(0.36, 0.45, 0.47);
uniform vec3 sea : source_color = vec3(0.7, 0.74, 0.72);

varying vec3 wpos;
varying vec2 uv_w;

// 0 at the sheet's border → 1 a little inside: the map dissolves into paper at its edges
float edge_k(vec2 uv) {
	vec2 d = min(uv, 1.0 - uv);
	return smoothstep(0.0, 0.05, min(d.x, d.y));
}

float h_at(vec2 uv) {
	vec4 t = texture(height_tex, uv);
	return (t.b < 0.5 ? -0.15 : t.r * height_scale) * edge_k(uv);
}

void vertex() {
	uv_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz / world_size;
	VERTEX.y = h_at(uv_w);
	vec2 e = vec2(1.0 / 512.0, 0.0);
	float hx = h_at(uv_w + e.xy) - h_at(uv_w - e.xy);
	float hz = h_at(uv_w + e.yx) - h_at(uv_w - e.yx);
	NORMAL = normalize(vec3(-hx, 2.0 * e.x * world_size.x, -hz));
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 t = texture(height_tex, uv_w);
	float n = texture(noise_tex, wpos.xz * 0.06).r;
	float n2 = texture(noise_tex, wpos.xz * 0.4).r;
	float h = t.r;
	vec3 col = paper * (0.96 + 0.06 * n);
	// mountains: wash darkens with height, slopes get dry-brush ink
	float slope = 1.0 - clamp(dot(normalize(NORMAL), vec3(0.0, 1.0, 0.0)), 0.0, 1.0);
	float wash = smoothstep(0.12, 0.9, h + (n - 0.5) * 0.2);
	col = mix(col, mix(vec3(0.5, 0.47, 0.4), ink * 1.6, smoothstep(0.45, 0.95, h)), wash * 0.85);
	float stroke = smoothstep(0.25, 0.55, slope * 1.6 + (n2 - 0.5) * 0.6) * smoothstep(0.08, 0.3, h);
	col = mix(col, ink, stroke * 0.75);
	// territory wash
	vec4 tr = texture(territory_tex, uv_w);
	col = mix(col, tr.rgb, tr.a * 0.32 * (1.0 - wash * 0.5));
	// rivers and lakes
	float wt = smoothstep(0.25, 0.6, t.g + (n2 - 0.5) * 0.15);
	col = mix(col, water, wt);
	// sea
	float land = smoothstep(0.35, 0.65, t.b);
	col = mix(mix(sea, paper, 0.25 + 0.15 * n), col, land);
	// border: fade to paper, with a ragged brush edge
	float ek = smoothstep(0.0, 0.06, min(min(uv_w.x, 1.0 - uv_w.x), min(uv_w.y, 1.0 - uv_w.y)) + (n - 0.5) * 0.03);
	col = mix(paper * (0.97 + 0.05 * n), col, ek);
	ALBEDO = col;
	ROUGHNESS = 1.0;
}
