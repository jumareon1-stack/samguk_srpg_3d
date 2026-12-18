// Ink-wash (수묵) battle ground: blends 8 terrain layers from two splat maps.
// Splat edges are noise-warped and sharpened, layer boundaries get an ink "bleed",
// tile borders a dry-brush grid line, and the ground dissolves into paper outside the grid.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D splat_a : filter_linear, repeat_disable;   // r grass, g earth/road/camp, b field, a village
uniform sampler2D splat_b : filter_linear, repeat_disable;   // r hill, g river, b forest, a rock
uniform sampler2D splat_c : filter_linear, repeat_disable;   // r sand, g snow, b plaza (paving), a marsh
uniform sampler2D splat_d : filter_linear, repeat_disable;   // r sea, g mud (tidal flat), b paddy, a shingle
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec2 ext_origin;
uniform vec2 ext_size;
uniform vec2 grid_size;
// the area in play (x0, z0, x1, z1): grid lines inside, ground fading to paper outside.
// Defaults to the whole grid; a map can start smaller and widen (revealed by events).
uniform vec4 active_rect = vec4(0.0, 0.0, -1.0, -1.0);
// streaming: ground also fades with distance from the camera focus (x, z, fade start, fade end)
uniform vec4 cam_fade = vec4(0.0, 0.0, 1e6, 2e6);
uniform vec2 fade = vec2(0.3, 2.8);   // backdrop: distance beyond the grid where ground turns to paper
uniform vec3 paper : source_color = vec3(0.88, 0.85, 0.77);
uniform vec3 ink : source_color = vec3(0.10, 0.09, 0.08);
// 화공: per-cell burn state (r = burnt to ash, g = burning now) over burn_rect (x0, z0, cols, rows)
global uniform sampler2D burn_map;
global uniform vec4 burn_rect;

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// water swells gently: a slow, small rise and fall on river and sea ground
	vec2 suv = (wpos.xz - ext_origin) / ext_size;
	float wet = textureLod(splat_b, suv, 0.0).g + textureLod(splat_d, suv, 0.0).r;
	float sw = sin(wpos.x * 0.9 + TIME * 1.1) * 0.5 + sin(wpos.z * 1.3 - TIME * 0.8 + wpos.x * 0.4) * 0.5;
	VERTEX.y += sw * 0.03 * smoothstep(0.5, 0.9, wet);
	wpos.y += sw * 0.03 * smoothstep(0.5, 0.9, wet);
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float n1(vec2 p) { return texture(noise_tex, p).r; }

void fragment() {
	vec2 p = wpos.xz;
	float nA = n1(p * 0.11);
	float nB = n1(p * 0.43 + 0.37);
	float nC = n1(p * 1.7 + 0.71);
	// two-scale warp: broad bends plus a crinkle, so shores and field edges never follow the tile grid
	vec2 warp = (vec2(nA, n1(p * 0.11 + 0.5)) - 0.5) * 0.9 + (vec2(nB, n1(p * 0.43 + 0.9)) - 0.5) * 0.35;
	vec2 suv = (p + warp - ext_origin) / ext_size;
	vec4 a = pow(texture(splat_a, suv), vec4(2.4));
	vec4 b = pow(texture(splat_b, suv), vec4(2.4));
	vec4 c3 = pow(texture(splat_c, suv), vec4(2.4));
	vec4 d4 = pow(texture(splat_d, suv), vec4(2.4));
	float tot = dot(a, vec4(1.0)) + dot(b, vec4(1.0)) + dot(c3, vec4(1.0)) + dot(d4, vec4(1.0)) + 1e-4;
	a /= tot;
	b /= tot;
	c3 /= tot;
	d4 /= tot;
	float slope = 1.0 - clamp(wnorm.y, 0.0, 1.0);

	float dry = smoothstep(0.45, 0.75, n1(vec2(p.x * 0.6, p.y * 2.4) + 0.13));
	// broad soft washes of darker and lighter green, like layered ink on a scroll
	float wash = smoothstep(0.3, 0.75, n1(p * 0.045 + 0.31));
	vec3 grass = mix(vec3(0.46, 0.52, 0.34), vec3(0.20, 0.29, 0.20), clamp(wash * 0.85 + dry * 0.35, 0.0, 1.0)) * (0.9 + 0.2 * nC);
	grass = mix(grass, vec3(0.55, 0.50, 0.30), dry * 0.25);   // dry patches go ochre
	// ink tufts: short upright dabs scattered in clumps
	float tuft = smoothstep(0.78, 0.93, n1(vec2(p.x * 9.0, p.y * 2.4) + 0.4)) * smoothstep(0.45, 0.7, nB);
	grass = mix(grass, vec3(0.10, 0.12, 0.09), tuft * 0.7);
	vec3 earth = mix(vec3(0.70, 0.62, 0.48), vec3(0.52, 0.46, 0.36), nB);
	// each plot ploughed its own way: furrows along x, along z or diagonal, crop tone per plot
	vec2 cellp = floor(p / 3.0 + vec2(nA, nB) * 0.8);
	float pr = fract(sin(dot(cellp, vec2(12.9898, 78.233))) * 43758.5453);
	vec2 fd = pr < 0.33 ? vec2(1.0, 0.0) : (pr < 0.66 ? vec2(0.0, 1.0) : vec2(0.7, 0.7));
	float furrow = smoothstep(0.6, 0.92, sin(dot(p, fd) * 9.0 + nB * 3.0) * 0.5 + 0.5);
	vec3 crop = mix(vec3(0.72, 0.62, 0.38), vec3(0.52, 0.55, 0.34), fract(pr * 7.31));
	vec3 field = mix(crop, crop * 0.62, furrow * 0.5);
	vec3 stone = mix(vec3(0.80, 0.77, 0.70), vec3(0.62, 0.60, 0.55), nC * 0.6);
	float cun = smoothstep(0.5, 0.8, n1(vec2(p.x * 1.3 + p.y * 0.4, p.y * 3.5) + 0.29));
	vec3 hill = mix(vec3(0.46, 0.40, 0.28), vec3(0.10, 0.12, 0.11), clamp(cun * 0.8 + slope * 2.4, 0.0, 1.0));
	hill = mix(hill, vec3(0.24, 0.34, 0.32), cun * (1.0 - slope) * 0.45);
	float flow = smoothstep(0.55, 0.85, n1(vec2(p.x * 1.2 - TIME * 0.05, p.y * 1.2 + TIME * 0.08)));
	// river: blue-grey ink wash with long horizontal ripple strokes drifting downstream
	float ripple = smoothstep(0.72, 0.96, sin(p.y * 4.2 + nA * 11.0 + n1(vec2(p.x * 0.08 - TIME * 0.02, p.y * 0.5)) * 6.0) * 0.5 + 0.5)
		* smoothstep(0.35, 0.7, n1(vec2(p.x * 0.25 - TIME * 0.03, p.y * 1.1)));
	// river: 花靑 indigo-teal wash; ripples shimmer and the light glints drift with the current
	vec3 river = mix(vec3(0.06, 0.17, 0.25), vec3(0.16, 0.33, 0.38), nB);
	float shimmer = sin(p.x * 3.1 + p.y * 1.7 + TIME * 1.6 + nB * 6.0) * sin(p.y * 4.3 - TIME * 1.2 + nA * 5.0);
	float glint = smoothstep(0.82, 0.98, shimmer) * smoothstep(0.4, 0.75, n1(vec2(p.x * 0.5 - TIME * 0.04, p.y * 0.9)));
	river = mix(river, vec3(0.42, 0.58, 0.60), ripple * 0.38 + flow * 0.1);
	river = mix(river, vec3(0.86, 0.88, 0.82), glint * 0.55);
	vec3 forest = mix(vec3(0.26, 0.38, 0.29), vec3(0.12, 0.20, 0.16), nC);
	vec3 rock = mix(vec3(0.54, 0.48, 0.38), vec3(0.08, 0.09, 0.09), clamp(cun * 0.6 + slope * 2.2, 0.0, 1.0));
	rock = mix(rock, vec3(0.26, 0.34, 0.34), cun * 0.3);
	vec3 col = grass * a.r + earth * a.g + field * a.b + stone * a.a
		+ hill * b.r + river * b.g + forest * b.b + rock * b.a;
	// dunes: long soft ripples; snow: near paper with cold grey hollows; plaza: paving slabs; marsh: dark reeds
	float dune = sin((p.x * 0.8 + p.y * 0.35) * 5.0 + nA * 6.0) * 0.5 + 0.5;
	vec3 sand = mix(vec3(0.82, 0.72, 0.52), vec3(0.62, 0.50, 0.34), dune * 0.5 + nC * 0.3);
	vec3 snow = mix(vec3(0.90, 0.90, 0.88), vec3(0.62, 0.64, 0.66), clamp(cun * 0.5 + slope * 1.6, 0.0, 1.0));
	vec2 sl = abs(fract(p * vec2(2.0, 3.0) + vec2(floor(p.y * 3.0) * 0.5, 0.0)) - 0.5);
	float joint = 1.0 - smoothstep(0.0, 0.05, 0.5 - max(sl.x, sl.y));
	vec3 plaza = mix(vec3(0.74, 0.72, 0.66), vec3(0.58, 0.57, 0.53), nC * 0.7) * (1.0 - joint * 0.35);
	float reed = smoothstep(0.6, 0.9, n1(vec2(p.x * 6.0, p.y * 1.5) + 0.61));
	vec3 marsh = mix(vec3(0.34, 0.37, 0.32), vec3(0.12, 0.14, 0.13), reed * 0.8 + flow * 0.2);
	col += sand * c3.r + snow * c3.g + plaza * c3.b + marsh * c3.a;
	// sea: long swell lines; tidal flat: wet mud with shining channels; paddy: flooded plots between
	// bunds; shingle: pebble speckle
	float swell = smoothstep(0.62, 0.92, sin(p.y * 2.6 + p.x * 0.4 + nA * 9.0 + TIME * 0.5) * 0.5 + 0.5) * (0.4 + 0.6 * nB);
	vec3 sea = mix(vec3(0.08, 0.18, 0.30), vec3(0.40, 0.58, 0.62), swell * 0.5 + flow * 0.15);
	sea = mix(sea, vec3(0.88, 0.89, 0.84), glint * 0.4);
	float chan = 1.0 - smoothstep(0.0, 0.04, abs(n1(p * 0.21 + 0.17) - 0.5));
	vec3 mud = mix(vec3(0.44, 0.41, 0.35), vec3(0.30, 0.29, 0.27), nC) ;
	mud = mix(mud, vec3(0.62, 0.65, 0.64), chan * 0.7);
	vec2 plot = abs(fract(p * 0.5 + vec2(nA, nB) * 0.3) - 0.5);
	float bund = 1.0 - smoothstep(0.0, 0.035, 0.5 - max(plot.x, plot.y));
	float rice = smoothstep(0.4, 0.9, sin(p.x * 18.0) * 0.5 + 0.5) * 0.35;
	vec3 paddy = mix(mix(vec3(0.46, 0.52, 0.48), vec3(0.40, 0.50, 0.34), rice + nC * 0.3), vec3(0.62, 0.56, 0.42), bund);
	float peb = smoothstep(0.55, 0.7, n1(p * 4.3 + 0.21)) + smoothstep(0.6, 0.75, n1(p * 7.1 + 0.83)) * 0.6;
	vec3 shingle = mix(vec3(0.70, 0.68, 0.63), vec3(0.34, 0.33, 0.31), clamp(peb, 0.0, 1.0));
	col += sea * d4.r + mud * d4.g + paddy * d4.b + shingle * d4.a;
	// wet margin + a pale line of foam/sand on the land side of every shore
	float water = b.g + d4.r;
	float margin = smoothstep(0.08, 0.35, water) * (1.0 - smoothstep(0.35, 0.7, water));
	col = mix(col, vec3(0.70, 0.68, 0.60) * (0.85 + 0.3 * nC), margin * 0.55);
	// a brushed ink contour on the waterline, thick and thin like a real stroke
	float wl = 1.0 - smoothstep(0.0, 0.05 + 0.05 * nB, abs(water - 0.55));
	col = mix(col, ink, wl * (0.35 + 0.4 * nC) * step(0.02, water));
	// shallows: lighter water near the shore
	col = mix(col, col * 1.25 + 0.05, smoothstep(0.55, 0.75, water) * (1.0 - smoothstep(0.75, 0.95, water)) * 0.5);

	// 절벽: steep faces get axe-cut vertical strokes, ochre rock with dark ink clefts
	float cliffk = smoothstep(0.5, 0.78, slope);
	if (cliffk > 0.0) {
		float along = (p.x + p.y) * 2.4;
		float cut = smoothstep(0.5, 0.82, n1(vec2(along, wpos.y * 0.35) + 0.21));
		vec3 cliffc = mix(vec3(0.56, 0.45, 0.31), vec3(0.30, 0.38, 0.36), smoothstep(0.3, 1.4, wpos.y) * 0.5);
		cliffc = mix(cliffc, ink, cut * 0.8);
		col = mix(col, cliffc, cliffk);
	}

	// 화공 aftermath: burnt cells turn to ash (grey with charcoal streaks; floating soot on water),
	// burning cells glow red-orange and flicker; the glow bleeds a little past the cell
	vec2 buv = (p - burn_rect.xy) / burn_rect.zw;
	if (buv.x > 0.0 && buv.y > 0.0 && buv.x < 1.0 && buv.y < 1.0) {
		vec2 bw = (vec2(nB, n1(p * 0.43 + 0.2)) - 0.5) * 0.7 / burn_rect.zw;
		vec4 bm = texture(burn_map, buv + bw);
		float char_ = smoothstep(0.45, 0.8, n1(vec2(p.x * 3.0, p.y * 3.0) + 0.17));
		vec3 ash = mix(vec3(0.46, 0.44, 0.41), vec3(0.13, 0.12, 0.11), char_ * 0.8);
		ash = mix(ash, vec3(0.62, 0.60, 0.56), smoothstep(0.7, 0.9, nC) * 0.6);   // pale ash drifts
		float ember = smoothstep(0.9, 0.97, n1(p * 5.3 + 0.4)) * (0.6 + 0.4 * sin(TIME * 3.0 + nA * 20.0));
		ash = mix(ash, vec3(0.85, 0.32, 0.08), ember * 0.7);
		col = mix(col, ash, smoothstep(0.15, 0.6, bm.r) * (1.0 - water * 0.35));
		float flick = 0.75 + 0.25 * sin(TIME * 9.0 + nC * 12.0) * sin(TIME * 5.3 + nA * 7.0);
		vec3 glow = mix(vec3(0.75, 0.22, 0.05), vec3(0.95, 0.62, 0.22), nC);
		col = mix(col, glow, smoothstep(0.05, 0.7, bm.g) * 0.65 * flick);
		// 수계: standing floodwater (b), then mud with puddles once it drains (a ~ 0.5)
		float mudk = smoothstep(0.15, 0.35, bm.a) * (1.0 - smoothstep(0.65, 0.8, bm.a));
		float puddle = smoothstep(0.55, 0.7, n1(p * 0.9 + 0.33));
		vec3 mudc = mix(vec3(0.34, 0.29, 0.22), vec3(0.20, 0.17, 0.13), n1(p * 2.1));
		mudc = mix(mudc, vec3(0.36, 0.48, 0.50), puddle * 0.7);
		mudc = mix(mudc, ink, smoothstep(0.8, 0.95, n1(vec2(p.x * 5.0, p.y * 1.2))) * 0.4);   // wheel ruts / streaks
		col = mix(col, mudc, mudk);
		float fl = smoothstep(0.1, 0.6, bm.b);
		float ripple2 = smoothstep(0.75, 0.95, sin(p.x * 5.0 + p.y * 3.0 - TIME * 2.5 + nB * 6.0) * 0.5 + 0.5);
		vec3 floodc = mix(vec3(0.12, 0.25, 0.30), vec3(0.50, 0.60, 0.60), ripple2 * 0.35 + glint * 0.3);
		floodc = mix(floodc, vec3(0.42, 0.36, 0.26), n1(p * 0.7) * 0.25);   // muddy water
		col = mix(col, floodc, fl * 0.85);
		// 낙석: rubble scree (a ~ 1) — grey stones, dark gouges
		float rub = smoothstep(0.75, 0.9, bm.a);
		float stones = smoothstep(0.5, 0.65, n1(p * 6.3 + 0.12)) + smoothstep(0.6, 0.72, n1(p * 11.0 + 0.4)) * 0.7;
		vec3 rubc = mix(vec3(0.58, 0.55, 0.50), vec3(0.24, 0.23, 0.21), clamp(stones, 0.0, 1.0));
		rubc = mix(rubc, ink, smoothstep(0.86, 0.96, n1(vec2(p.x * 1.4 + p.y * 1.4, p.y * 6.0))) * 0.6);
		col = mix(col, rubc, rub * 0.9);
	}

	// ink bleeding where two washes meet
	float edge = dot(a, 1.0 - a) + dot(b, 1.0 - b) + dot(c3, 1.0 - c3) + dot(d4, 1.0 - d4);
	float bleed = smoothstep(0.22, 0.42, edge) * (0.45 + 0.55 * nC);
	col = mix(col, col * 0.5, bleed * 0.6);

	// soft cloud shadows drifting across the field
	float cloud = smoothstep(0.5, 0.78, n1(p * 0.028 + vec2(TIME * 0.006, TIME * 0.0035)));
	col *= 1.0 - cloud * 0.16;

	// dry-brush grid lines inside the battle area
	vec2 g = p;
	vec4 ar = active_rect.z < active_rect.x ? vec4(0.0, 0.0, grid_size) : active_rect;
	if (g.x > ar.x && g.y > ar.y && g.x < ar.z && g.y < ar.w) {
		vec2 f = abs(fract(g) - 0.5);
		float dl = 0.5 - max(f.x, f.y);
		float line = (1.0 - smoothstep(0.0, 0.03, dl)) * smoothstep(0.3, 0.6, nC) * (1.0 - b.g - d4.r);
		col = mix(col, ink, line * 0.4);
	}

	// dissolve into paper beyond the battle area
	vec2 dd = max(max(ar.xy - g, g - ar.zw), vec2(0.0));
	// tall ground beyond the grid (backdrop peaks) turns to inked rock and stays out of the paper fade;
	// only its foot sinks into mist
	float tall = smoothstep(0.7, 2.2, wpos.y) * step(0.001, length(dd));
	col = mix(col, rock * (0.9 + 0.2 * nB), tall);
	float f = smoothstep(fade.x, fade.y, length(dd) + (nA - 0.5) * 1.8);
	f = max(f, smoothstep(cam_fade.z, cam_fade.w, distance(p, cam_fade.xy) + (nA - 0.5) * 4.0));
	f *= 1.0 - smoothstep(0.4, 1.6, wpos.y);
	// faded ground is emitted as flat paper, so it matches the unlit background exactly
	// fully faded ground is cut away, so painted backdrop layers behind it can show
	if (f > 0.97) discard;
	ALBEDO = col * (1.0 - f);
	EMISSION = paper * f;
	ROUGHNESS = 1.0;
}
