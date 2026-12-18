// Full-screen ink-wash pass: turns the rendered scene into layered ink washes on paper.
// Keeps some hue on strongly coloured things (banners, fire, armies), draws brush lines on
// depth edges, adds paper grain and a darkened rim. Drawn first among transparents
// (render_priority -100) so highlights and labels stay in colour on top.
shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 paper : source_color = vec3(0.88, 0.85, 0.77);
uniform vec3 ink : source_color = vec3(0.09, 0.08, 0.07);
uniform float line_strength = 0.85;
uniform float colour_keep = 0.75;
uniform float wash_keep = 0.34;      // 담채: light colour kept even on muted surfaces (water, foliage, hills, sky)

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float lin_depth(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_tex, uv).r;
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return -v.z / v.w;
}

// Additive effects (fire, flashes, lightning) can push the HDR buffer past 1 or to NaN/inf,
// which the wash maths turned into black blots: sanitise every screen sample.
vec3 scr(vec2 uv) {
	vec3 c = textureLod(screen_tex, uv, 0.0).rgb;
	if (any(isnan(c)) || any(isinf(c))) {
		return vec3(1.0, 0.92, 0.75);
	}
	return clamp(c, vec3(0.0), vec3(1.0));
}


void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = 1.0 / VIEWPORT_SIZE;
	float aspect = VIEWPORT_SIZE.x / VIEWPORT_SIZE.y;
	float nz = texture(noise_tex, uv * vec2(aspect, 1.0) * 2.5).r;
	float nfine = texture(noise_tex, uv * VIEWPORT_SIZE / 170.0).r;
	vec2 wob = (vec2(nz, texture(noise_tex, uv * 2.5 + 0.5).r) - 0.5) * px * 3.0;
	vec3 c = scr(uv + wob);

	// brush lines on depth discontinuities
	float dc = lin_depth(uv, INV_PROJECTION_MATRIX);
	float w = 1.5;
	// second difference: zero across any flat face, however steeply it is seen, so a wall seen
	// edge-on no longer fills with ink and flickers as the camera moves; creases and silhouettes keep it
	float dl = lin_depth(uv - vec2(px.x * w, 0.0), INV_PROJECTION_MATRIX);
	float dr = lin_depth(uv + vec2(px.x * w, 0.0), INV_PROJECTION_MATRIX);
	float du = lin_depth(uv - vec2(0.0, px.y * w), INV_PROJECTION_MATRIX);
	float dd = lin_depth(uv + vec2(0.0, px.y * w), INV_PROJECTION_MATRIX);
	float e = (abs(dl + dr - 2.0 * dc) + abs(du + dd - 2.0 * dc)) * 2.0;
	e /= max(dc, 0.001);
	float line = smoothstep(0.03, 0.1, e) * smoothstep(0.2, 0.55, nfine + 0.25);
	line *= step(dc, 120.0);
	// no brush line where paper meets paper (faded ground against the sky or mountain mist)
	vec3 cl = scr(uv - vec2(px.x * w, 0.0));
	vec3 cr = scr(uv + vec2(px.x * w, 0.0));
	vec3 cu = scr(uv - vec2(0.0, px.y * w));
	vec3 cd = scr(uv + vec2(0.0, px.y * w));
	line *= smoothstep(0.015, 0.06, length(cr - cl) + length(cd - cu));

	// tone → layered ink wash
	float lum = pow(max(dot(c, vec3(0.299, 0.587, 0.114)), 0.0), 1.0 / 2.2);
	float mx = max(c.r, max(c.g, c.b));
	float mn = min(c.r, min(c.g, c.b));
	float sat = (mx - mn) / max(mx, 0.001);
	float t = smoothstep(0.12, 1.0, lum);
	t = pow(t, 1.45);
	t *= 0.82 + 0.3 * nz;  // mottled wash, heavier in places
	t = mix(t, floor(t * 5.0 + nz * 0.8) / 5.0, 0.35);
	vec3 grey = mix(ink, paper, t);
	float l_lin = max(dot(c, vec3(0.299, 0.587, 0.114)), 0.02);
	vec3 tint = grey * clamp(c / l_lin, 0.0, 2.2);
	float green = clamp((c.g - max(c.r, c.b)) / max(mx, 0.001), 0.0, 1.0);
	float fol = smoothstep(0.04, 0.18, green);
	float keep = mix(wash_keep, colour_keep, smoothstep(0.3, 0.7, sat)) * (1.0 - 0.35 * fol);
	t *= 1.0 - 0.2 * fol;  // foliage reads as darker ink
	grey = mix(ink, paper, t);
	// foliage leans to 石綠 (mineral green), water and shadow to 花靑 (indigo): the classic light palette
	float blue = clamp((c.b - max(c.r, c.g) * 0.9) / max(mx, 0.001), 0.0, 1.0);
	tint = mix(tint, grey * vec3(0.78, 1.06, 0.92) * 1.05, fol * 0.5);
	tint = mix(tint, grey * vec3(0.80, 0.96, 1.12), smoothstep(0.02, 0.2, blue) * 0.5);
	vec3 col = mix(grey, tint, keep);

	col *= 0.92 + 0.08 * nfine;
	col = mix(col, ink, line * line_strength);
	float v = length((uv - 0.5) * vec2(aspect * 0.8, 1.0));
	col = mix(col, col * vec3(0.74, 0.70, 0.64), smoothstep(0.4, 1.0, v));
	ALBEDO = col;
}
