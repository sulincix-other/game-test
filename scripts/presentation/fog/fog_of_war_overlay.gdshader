shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;

// R = currently visible (1/0), G = explored (1/0). Linear filtering softens
// cell edges across the low-resolution fog grid texture.
uniform sampler2D fog_state : filter_linear, repeat_disable;
uniform vec4 unexplored_color : source_color = vec4(0.025, 0.045, 0.095, 0.96);
uniform vec4 explored_color : source_color = vec4(0.30, 0.37, 0.46, 0.62);
uniform float visible_alpha : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 uv = clamp(UV, vec2(0.0), vec2(1.0));
	vec4 state = texture(fog_state, uv);
	float explored = clamp(state.g, 0.0, 1.0);
	float visible = clamp(state.r, 0.0, 1.0);
	vec3 fog_color = mix(unexplored_color.rgb, explored_color.rgb, explored);
	float fog_alpha = mix(unexplored_color.a, explored_color.a, explored);
	ALBEDO = fog_color;
	ALPHA = mix(fog_alpha, visible_alpha, visible);
}
