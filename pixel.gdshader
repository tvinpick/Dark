shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_nearest;
void fragment() {
    vec2 cells = vec2(480.0, 270.0);
    vec2 uv = (floor(SCREEN_UV * cells) + vec2(0.5)) / cells;
    COLOR = vec4(texture(screen_tex, uv).rgb, 1.0);
}
