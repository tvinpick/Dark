shader_type spatial;
render_mode cull_disabled;
// Flowing lava: two scrolling samples of a PBR lava set, bright emission that pulses.

uniform sampler2D lava_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D emit_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float speed = 0.03;
uniform float scale = 0.6;

void fragment() {
	vec2 uv = UV * scale;
	vec2 a = uv + vec2(TIME * speed, TIME * speed * 0.4);
	vec2 b = uv * 1.6 + vec2(-TIME * speed * 0.7, TIME * speed * 0.25);
	vec3 col = mix(texture(lava_tex, a).rgb, texture(lava_tex, b).rgb, 0.5);
	vec3 em = mix(texture(emit_tex, a).rgb, texture(emit_tex, b).rgb, 0.5);
	float pulse = 0.85 + 0.15 * sin(TIME * 1.6 + UV.x * 2.0);
	ALBEDO = col * 0.35;
	EMISSION = em * 2.2 * pulse + col * 0.25;
	NORMAL_MAP = normalize(texture(normal_tex, a).rgb + texture(normal_tex, b).rgb - 1.0) * 0.5 + 0.5;
	ROUGHNESS = 0.35;
}
