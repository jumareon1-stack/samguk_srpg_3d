// Inverted-hull ink outline (front faces culled, grown along normals), pushed a little deeper than
// the model so it never wins the depth test against a real surface: walls, roofs and blocks that
// touch each other no longer flicker black where one's outline shell meets the other's face.
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;

uniform float grow = 0.008;
uniform vec3 ink : source_color = vec3(0.06, 0.05, 0.05);
uniform float push = 0.012;     // fraction of the view distance the outline is drawn behind

void vertex() {
	VERTEX += NORMAL * grow;
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION.z *= (1.0 - push);   // reverse-Z: a smaller z is farther away
}

void fragment() {
	ALBEDO = ink;
}
