// 월드맵 행군 그림: 자홍색 천(밝기는 명암)을 세력 색으로 칠한다. 그림은 tools/world/bake_march.gd
shader_type canvas_item;
uniform vec3 tint = vec3(0.4);
void fragment() {
	vec4 t = COLOR;                 // 그림 × 그리기 색
	float m = min(t.r, t.b);
	float k = clamp((m - t.g) * 2.2 - 0.25, 0.0, 1.0) * step(abs(t.r - t.b), 0.25);
	COLOR = vec4(mix(t.rgb, tint * m * 1.15, k), t.a);
}
