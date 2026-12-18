// Soldiers of a troop block (MultiMesh): per-instance colour, a march bob while moving,
// stepped ink shading. The outline pass uses the same file with OUTLINE defined-like uniform.
shader_type spatial;
render_mode diffuse_toon, specular_disabled, cull_back;

uniform float moving = 0.0;
uniform float lunge = 0.0;         // thrust pulse: soldiers jab forward
uniform float scatter = 0.0;       // hit: soldiers thrown apart, then regroup
uniform vec3 hit_dir = vec3(0.0, 0.0, 1.0);
uniform vec3 centre = vec3(0.0);
        // 0 idle .. 1 marching / charging
uniform float outline = 0.0;       // 1 = inverted-hull outline pass
uniform float outline_w = 0.03;     // model space (soldiers are ~1.8 tall)
uniform vec3 ink : source_color = vec3(0.06, 0.05, 0.05);
varying vec3 tint;
varying vec3 vcol;
uniform bool solid = false;

void vertex() {
	tint = INSTANCE_CUSTOM.yzw;
	vcol = COLOR.rgb;
	float ph = INSTANCE_CUSTOM.x * 6.2831;
	float bob = abs(sin(TIME * 13.0 + ph)) * 0.15 * moving;
	float sway = sin(TIME * 6.5 + ph) * 0.06 * moving;
	// lean into the advance, bounce in step
	VERTEX.z += VERTEX.y * 0.25 * moving;
	VERTEX.x += VERTEX.y * sway * 0.3;
	VERTEX.y += bob;
	// thrust: every soldier jabs forward a little (staggered)
	VERTEX.z += lunge * (0.4 + 0.3 * fract(ph * 3.1)) * (1.0 + VERTEX.y * 0.25);
	// scatter: thrown away from the blow and out from the block centre, knocked askew
	if (scatter > 0.001) {
		vec3 org = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		vec3 out_ = org - centre;
		out_.y = 0.0;
		float r = fract(ph * 7.3);
		vec3 w = (normalize(out_ + vec3(0.001)) * 0.7 + hit_dir * (0.6 + r)) * scatter * (0.2 + 0.2 * r);
		w.y = 0.0;
		vec3 l = (inverse(MODEL_MATRIX) * vec4(w, 0.0)).xyz;
		VERTEX += l;
		VERTEX.x += VERTEX.y * scatter * (r - 0.5) * 0.9;
	}
	if (outline > 0.5) {
		VERTEX += NORMAL * outline_w;
	}
}

void fragment() {
	if (outline > 0.5) {
		ALBEDO = ink;
	} else {
		vec3 c = vcol;
		// magenta marks the cloth that takes the army colour
		if (solid || (c.r > 0.8 && c.g < 0.2 && c.b > 0.8)) {
			c = tint;
		}
		ALBEDO = c;
	}
	ROUGHNESS = 1.0;
}
