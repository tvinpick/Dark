shader_type spatial;
// Arena floor: tiled sandstone flagstones + glowing cracks and sigil from a planar overlay.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_roughness_gray, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D emit_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float tile = 9.5;
uniform vec3 tint = vec3(0.50, 0.42, 0.40);

void fragment() {
	vec2 uv = UV * tile;
	vec3 base = texture(albedo_tex, uv).rgb;
	// large-scale variation so the repeat is not obvious
	float macro = dot(texture(albedo_tex, UV * 1.37 + vec2(0.31, 0.17)).rgb, vec3(0.333));
	base *= tint * (0.7 + 0.9 * macro);
	vec3 e = texture(emit_tex, UV).rgb;
	float glow = clamp(dot(e, vec3(0.5, 0.35, 0.15)) * 1.6, 0.0, 1.0);
	float r = length(UV - vec2(0.5)) * 2.0;
	base *= mix(1.0, 0.55, smoothstep(0.82, 1.0, r));
	ALBEDO = mix(base, vec3(0.10, 0.025, 0.015), glow);
	NORMAL_MAP = texture(normal_tex, uv).rgb;
	ROUGHNESS = texture(rough_tex, uv).r;
	EMISSION = e * (1.25 + 0.25 * sin(TIME * 1.8 + r * 6.0));
}
