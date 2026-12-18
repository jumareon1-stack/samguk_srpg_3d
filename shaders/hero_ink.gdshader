// 시험: 장수 전용 먹 재질 (--hero_style=ink). 옷 색은 종이에 옅게 편 담채로, 그늘 쪽만 먹 농담 2단으로 얹는다.
// 면에는 마른 붓 자국(모형 공간 잡음)이 지나가 농담 경계가 붓질처럼 흔들린다.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, hint_default_white;
uniform bool use_vertex = true;
uniform vec3 paper : source_color = vec3(0.90, 0.87, 0.79);
uniform vec3 ink : source_color = vec3(0.08, 0.07, 0.06);
uniform float wash_amt = 0.9;     // 담채: 원래 색을 종이에 이만큼 펴 바른다
uniform vec3 light_dir = vec3(-0.45, 0.75, 0.5);   // 시점 공간: 왼쪽 위에서

varying vec3 mpos;

void vertex() {
	mpos = VERTEX;
}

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

void fragment() {
	vec3 base = albedo.rgb * texture(albedo_tex, UV).rgb;
	if (use_vertex) {
		base *= pow(COLOR.rgb, vec3(2.2));   // 정점색은 sRGB 로 들어 있다 (MeshMerge.flat)
	}
	float lum = dot(base, vec3(0.299, 0.587, 0.114));
	float shade = clamp(dot(normalize(NORMAL), normalize(light_dir)) * 0.5 + 0.5, 0.0, 1.0);
	// 붓 결: 세로로 길쭉한 잡음 (붓을 위아래로 쓴 듯)
	float stroke = vnoise(mpos * vec3(9.0, 2.2, 9.0)) * 0.6 + vnoise(mpos * vec3(26.0, 6.0, 26.0)) * 0.4;
	// 담채: 종이에 원래 색을 옅게 펴 바른다
	vec3 wash = mix(paper, mix(vec3(lum), base, 0.85), wash_amt);
	// 그늘 쪽에만 먹을 얹는다: 짙은 먹 / 옅은 먹 / 없음, 경계는 붓 결로 흔들린다
	float v = shade * 0.75 + lum * 0.25 + (stroke - 0.5) * 0.32;
	float inkamt = v < 0.36 ? 0.82 : (v < 0.56 ? 0.3 : 0.0);
	// 마른 붓 틈: 먹 사이로 종이가 비친다
	float dry = step(0.74, vnoise(mpos * vec3(40.0, 9.0, 40.0)));
	inkamt *= 1.0 - dry * 0.55;
	ALBEDO = mix(wash, ink, inkamt);
}
