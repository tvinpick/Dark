shader_type spatial;
render_mode cull_disabled;
// Spectator imps (MultiMesh): each bounces, sways and pumps its raised arms on its own phase.
// INSTANCE_CUSTOM.x = phase, COLOR = tint.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
varying vec3 tint;

void vertex() {
	float ph = INSTANCE_CUSTOM.x;
	float t = TIME * (2.2 + 0.6 * fract(ph * 3.7)) + ph;
	float hop = max(0.0, sin(t)) * 0.07;
	float sway = sin(t * 0.5) * 0.07;
	// raised arms pump up and down
	float arm = smoothstep(0.55, 0.8, VERTEX.y) * smoothstep(0.12, 0.3, abs(VERTEX.x));
	VERTEX.y += arm * sin(t * 2.0) * 0.05;
	VERTEX.x += arm * sign(VERTEX.x) * sin(t * 2.0) * 0.02;
	// sway around the feet
	float c = cos(sway), s = sin(sway);
	VERTEX.xy = vec2(c * VERTEX.x - s * VERTEX.y, s * VERTEX.x + c * VERTEX.y);
	VERTEX.y += hop;
	tint = COLOR.rgb;
}

void fragment() {
	ALBEDO = texture(albedo_tex, UV).rgb * tint;
	ROUGHNESS = 0.8;
}
