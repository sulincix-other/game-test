shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Soft radial billboard used by BattlefieldVfxController for sparks, motes,
// puffs and campfire smoke. Replaces opaque square quads with a hot core and
// feathered halo so combat feedback reads cleanly at RTS zoom.

uniform vec4 tint : source_color = vec4(1.0, 0.85, 0.5, 1.0);
uniform float intensity : hint_range(0.0, 4.0) = 1.4;
uniform float softness : hint_range(0.2, 3.0) = 1.0;
uniform float hot_core : hint_range(0.0, 1.0) = 0.45;
uniform float wisp : hint_range(0.0, 1.0) = 0.0;

float vfx_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vfx_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(vfx_hash(i), vfx_hash(i + vec2(1.0, 0.0)), u.x),
		mix(vfx_hash(i + vec2(0.0, 1.0)), vfx_hash(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void vertex() {
	// Camera-facing quad that preserves the mesh instance's uniform scale.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0)
	);
}

void fragment() {
	vec2 q = (UV - 0.5) * 2.0;
	float d = length(q);
	float halo = pow(clamp(1.0 - d, 0.0, 1.0), 1.45 * softness);
	float core = pow(clamp(1.0 - d / max(hot_core, 0.05), 0.0, 1.0), 2.0);
	float shape = halo * (0.58 + 0.42 * core);
	if (wisp > 0.001) {
		float n = vfx_noise(q * 3.1 + vec2(TIME * 0.35, -TIME * 0.22));
		float cloud = vfx_noise(q * 6.3 - vec2(TIME * 0.21, TIME * 0.3));
		float body = 1.0 - wisp * 0.6 + wisp * 0.6 * (n * 0.65 + cloud * 0.35);
		shape = halo * body;
	}
	vec3 color = tint.rgb * (intensity + core * (1.0 - wisp) * 1.2);
	color = mix(color, vec3(1.0, 0.96, 0.86), core * (1.0 - wisp) * 0.32);
	ALBEDO = color;
	ALPHA = clamp(shape * mix(1.0, 0.78, wisp), 0.0, 1.0);
}
