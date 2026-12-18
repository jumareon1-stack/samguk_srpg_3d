// 수묵-도트 화풍 셰이더 (화면 픽셀 정렬 HD-Pixel):
//   - display_size / dot_px 로 실제 화면 픽셀에 정확히 맞춘 정수 격자를 사용해 뭉개짐/깜빡임을 없앤다.
//   - 2x2 블러 대신 중심 샘플 + 언샤프 마스크로 얼굴·눈·갑옷·먹선을 또렷하게 유지한다.
//   - 밝기(luma) 기준 양자화 + 중간톤 한정 미세 디더링으로 한지·하늘 얼룩 없이 깔끔한 색감을 만든다.
//   - 한글 대사·말풍선·캡션·명패·효과음·쪽번호·상단 제목은 원본 그대로 선명하게 보호한다.
shader_type canvas_item;

uniform float enabled : hint_range(0.0, 1.0) = 1.0;
uniform vec2 display_size = vec2(800.0, 600.0);
uniform float dot_px : hint_range(1.0, 6.0) = 2.0;
uniform float color_steps : hint_range(6.0, 24.0) = 14.0;
uniform float dither_strength : hint_range(0.0, 0.1) = 0.018;
uniform float sharpen : hint_range(0.0, 1.0) = 0.42;
uniform float ink_outline : hint_range(0.0, 1.0) = 0.16;
uniform float protect_text : hint_range(0.0, 1.0) = 1.0;
uniform float top_protect : hint_range(0.0, 0.25) = 0.0;

varying vec4 v_mod;

void vertex() {
	v_mod = COLOR;
}

float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

float bayer4(ivec2 p) {
	int idx = (p.y & 3) * 4 + (p.x & 3);
	const float M[16] = float[16](
		0.0 / 16.0,  8.0 / 16.0,  2.0 / 16.0, 10.0 / 16.0,
		12.0 / 16.0, 4.0 / 16.0, 14.0 / 16.0,  6.0 / 16.0,
		3.0 / 16.0, 11.0 / 16.0,  1.0 / 16.0,  9.0 / 16.0,
		15.0 / 16.0, 7.0 / 16.0, 13.0 / 16.0,  5.0 / 16.0
	);
	return M[idx];
}

bool is_pure_white(vec3 c) {
	float mn = min(c.r, min(c.g, c.b));
	float mx = max(c.r, max(c.g, c.b));
	return mn > 0.985 && (mx - mn) < 0.015;
}

bool is_cap_bg(vec3 c) {
	return abs(c.r - 0.094) < 0.05 && abs(c.g - 0.082) < 0.05 && abs(c.b - 0.071) < 0.05;
}

bool is_cap_red(vec3 c) {
	return abs(c.r - 0.698) < 0.08 && abs(c.g - 0.118) < 0.08 && abs(c.b - 0.118) < 0.08;
}

bool is_plate_bg(vec3 c) {
	// 인물 명패 상자(여포 봉선, 장비 익덕 등)의 고유한 한지빛 배경 RGB(244, 236, 218)
	return abs(c.r - 0.957) < 0.025 && abs(c.g - 0.925) < 0.025 && abs(c.b - 0.855) < 0.025;
}

bool is_ui_ink(vec3 c) {
	return c.r < 0.24 && c.g < 0.22 && c.b < 0.20;
}

void fragment() {
	vec4 orig = texture(TEXTURE, UV);
	if (enabled < 0.5) {
		COLOR = orig * v_mod;
	} else {
		vec2 tex_size = vec2(textureSize(TEXTURE, 0));
		vec2 inv_size = 1.0 / max(tex_size, vec2(1.0));
		vec2 grid = max(vec2(1.0), floor(max(display_size, vec2(1.0)) / max(dot_px, 1.0)));
		vec2 inv_grid = 1.0 / grid;
		vec2 cell = floor(UV * grid);
		vec2 cell_uv = (cell + 0.5) * inv_grid;

		// 선명한 중심 샘플 + 4방향 언샤프 마스크 (2x2 블러 제거)
		vec3 c = textureLod(TEXTURE, cell_uv, 0.0).rgb;
		vec3 cl = textureLod(TEXTURE, cell_uv + vec2(-inv_grid.x, 0.0), 0.0).rgb;
		vec3 cr = textureLod(TEXTURE, cell_uv + vec2( inv_grid.x, 0.0), 0.0).rgb;
		vec3 cu = textureLod(TEXTURE, cell_uv + vec2(0.0, -inv_grid.y), 0.0).rgb;
		vec3 cd = textureLod(TEXTURE, cell_uv + vec2(0.0,  inv_grid.y), 0.0).rgb;
		vec3 avg_n = (cl + cr + cu + cd) * 0.25;
		vec3 sharp = clamp(c + (c - avg_n) * sharpen, vec3(0.0), vec3(1.0));

		// 밝기(luma) 기준 셀-수묵 양자화 + 중간톤 한정 베이어 디더링
		float lum = luma(sharp);
		float mid_mask = smoothstep(0.10, 0.24, lum) * (1.0 - smoothstep(0.74, 0.86, lum));
		float d = (bayer4(ivec2(int(mod(cell.x, 4.0)), int(mod(cell.y, 4.0)))) - 0.5) * dither_strength * mid_mask;
		float levels = max(color_steps - 1.0, 1.0);
		float q_lum = floor(clamp(lum + d, 0.0, 1.0) * levels + 0.5) / levels;

		float lum_scale = q_lum / max(lum, 0.001);
		vec3 q = clamp(sharp * clamp(lum_scale, 0.35, 1.45), vec3(0.0), vec3(1.0));

		// 극단적인 암부·명부만 부드럽게 먹빛·한지빛으로 조화
		vec3 sumi = vec3(0.09, 0.08, 0.07);
		vec3 xuan = vec3(0.95, 0.92, 0.85);
		q = mix(q, sumi, (1.0 - smoothstep(0.0, 0.14, q_lum)) * 0.22);
		q = mix(q, xuan, smoothstep(0.88, 1.0, q_lum) * 0.18);

		// 어두운 먹선 위주로만 선별적인 윤곽 강조 (얼굴·밝은 면 오염 방지)
		float lc = luma(c);
		float edge_diff = max(
			max(abs(lc - luma(cl)), abs(lc - luma(cr))),
			max(abs(lc - luma(cu)), abs(lc - luma(cd)))
		);
		float edge = smoothstep(0.12, 0.34, edge_diff) * smoothstep(0.50, 0.25, lc) * ink_outline;
		vec3 pixel_rgb = mix(q, sumi, edge);

		float mask = 0.0;
		if (protect_text > 0.5) {
			if (UV.y < top_protect || UV.y > 0.962 || UV.y < 0.02 || UV.x < 0.025 || UV.x > 0.975 || is_pure_white(orig.rgb)) {
				mask = 1.0;
			} else {
				const vec2 DIRS[8] = vec2[8](
					vec2(1.0, 0.0), vec2(-1.0, 0.0), vec2(0.0, 1.0), vec2(0.0, -1.0),
					vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071), vec2(0.7071, -0.7071), vec2(-0.7071, -0.7071)
				);
				int white_near = 0;
				int cap_near = 0;
				int plate_near = 0;
				int bright_near = 0;
				int red_near = 0;
				int ink_near = 0;
				for (int i = 0; i < 8; i++) {
					vec3 s1 = textureLod(TEXTURE, UV + DIRS[i] * 5.0 * inv_size, 0.0).rgb;
					if (is_pure_white(s1)) white_near++;
					if (is_cap_bg(s1)) cap_near++;
					if (is_plate_bg(s1)) plate_near++;
					if (luma(s1) > 0.50) bright_near++;
					if (is_cap_red(s1)) red_near++;
					if (is_ui_ink(s1)) ink_near++;

					vec3 s2 = textureLod(TEXTURE, UV + DIRS[i] * 14.0 * inv_size, 0.0).rgb;
					if (is_pure_white(s2)) white_near++;
					if (is_cap_bg(s2)) cap_near++;
					if (is_plate_bg(s2)) plate_near++;
					if (luma(s2) > 0.50) bright_near++;
					if (is_cap_red(s2)) red_near++;
					if (is_ui_ink(s2)) ink_near++;
				}
				if (white_near >= 2) {
					mask = 1.0;
				} else if (luma(orig.rgb) > 0.22 && cap_near >= 3) {
					mask = 1.0;
				} else if (is_cap_bg(orig.rgb) && cap_near >= 6 && (bright_near >= 1 || red_near >= 1)) {
					mask = 1.0;
				} else if (is_cap_red(orig.rgb) && (cap_near >= 1 || plate_near >= 1 || red_near >= 1)) {
					mask = 1.0;
				} else if (plate_near >= 3 && (is_plate_bg(orig.rgb) || is_ui_ink(orig.rgb) || is_cap_red(orig.rgb) || red_near >= 1 || ink_near >= 1)) {
					mask = 1.0;
				} else if (red_near >= 2 && (luma(orig.rgb) > 0.72 || is_ui_ink(orig.rgb))) {
					mask = 1.0;
				}
			}
		}

		vec3 final_rgb = mix(pixel_rgb, orig.rgb, mask);
		COLOR = vec4(final_rgb * v_mod.rgb, orig.a * v_mod.a);
	}
}
