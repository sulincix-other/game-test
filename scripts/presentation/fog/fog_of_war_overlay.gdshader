shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix, fog_disabled;

// Fog-of-war terrain shroud.
// R = currently visible (1/0), G = explored (1/0). UV spans the FogGrid bounds
// (playable bounds); anything outside that rectangle is rendered as unexplored.
// Unexplored cells are fully opaque pure black with no tint or mist. Explored
// cells not currently in vision sit under a dark translucent veil. Currently
// visible cells are fully transparent.
uniform sampler2D fog_state : filter_linear, repeat_disable;
uniform vec4 unexplored_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 explored_color : source_color = vec4(0.10, 0.13, 0.19, 0.42);
uniform float visible_alpha : hint_range(0.0, 1.0) = 0.0;
uniform float edge_softness : hint_range(0.0, 1.0) = 0.2;

void fragment() {
	vec2 uv = UV;
	float inside = step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
	vec2 cuv = clamp(uv, vec2(0.0), vec2(1.0));
	vec2 texel = 1.0 / vec2(textureSize(fog_state, 0));
	vec4 center = texture(fog_state, cuv);
	vec4 blur = texture(fog_state, cuv + vec2(texel.x, 0.0));
	blur += texture(fog_state, cuv - vec2(texel.x, 0.0));
	blur += texture(fog_state, cuv + vec2(0.0, texel.y));
	blur += texture(fog_state, cuv - vec2(0.0, texel.y));
	vec4 state = mix(center, blur * 0.25, edge_softness);
	float explored = clamp(state.g, 0.0, 1.0) * inside;
	float visible = clamp(state.r, 0.0, 1.0) * inside;

	// Sharper mask keeps unexplored cells pure black even where bilinear taps
	// bleed a fraction of a neighbouring explored texel into the frontier.
	float explored_mask = smoothstep(0.35, 0.65, explored);
	float visible_mask = smoothstep(0.45, 0.85, visible);
	vec3 veil_color = mix(unexplored_color.rgb, explored_color.rgb, explored_mask);
	float veil_alpha = mix(unexplored_color.a, explored_color.a, explored_mask);
	ALBEDO = veil_color;
	ALPHA = clamp(mix(veil_alpha, visible_alpha, visible_mask), 0.0, 1.0);
}
