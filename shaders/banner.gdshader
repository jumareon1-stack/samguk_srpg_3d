// Troop banner: cloth flutters in the wind, harder while charging.
shader_type spatial;
render_mode cull_disabled, diffuse_toon, specular_disabled;
uniform vec3 color : source_color = vec3(0.2, 0.25, 0.5);   // troop colour (border)
uniform vec3 team : source_color = vec3(0.1, 0.28, 0.78);   // army colour (field)
uniform float moving = 0.0;
void vertex() {
	float t = UV.x;                            // 0 at the pole, 1 at the free edge
	float w = sin(TIME * (5.0 + 7.0 * moving) - t * 7.0) * (0.03 + 0.05 * moving) * t;
	VERTEX.z += w;
	VERTEX.y += sin(TIME * 4.0 - t * 5.0) * 0.01 * t;
	VERTEX.x -= moving * 0.04 * t;             // streams back from the pole
}
void fragment() {
	// army-coloured field, troop-coloured flame-tooth border on the free edge and top/bottom
	float teeth = 0.08 * (0.5 + 0.5 * sin(UV.y * 31.4));
	float border = max(step(0.86 - teeth, UV.x), max(step(UV.y, 0.1), step(0.9, UV.y)));
	ALBEDO = mix(team, color, border) * (0.85 + 0.15 * UV.y);
	ROUGHNESS = 1.0;
}
