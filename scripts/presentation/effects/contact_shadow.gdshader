shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Soft grounding blob drawn on a flat quad under units, buildings and trees.
// Per-instance alpha arrives through the MultiMesh instance colour (COLOR.a).
uniform vec3 shadow_color : source_color = vec3(0.04, 0.06, 0.12);
uniform float opacity : hint_range(0.0, 1.0) = 0.5;
uniform float core : hint_range(0.0, 1.0) = 0.3;

varying float v_strength;

void vertex() {
	v_strength = COLOR.a;
}

void fragment() {
	vec2 q = (UV - 0.5) * 2.0;
	float d = length(q);
	float soft = 1.0 - smoothstep(core * 0.35, 1.0, d);
	soft = soft * soft * (3.0 - 2.0 * soft);
	float contact = 1.0 - smoothstep(0.0, core * 1.6, d);
	ALBEDO = shadow_color;
	ALPHA = clamp((soft * 0.72 + contact * 0.28) * opacity * v_strength, 0.0, 1.0);
}
