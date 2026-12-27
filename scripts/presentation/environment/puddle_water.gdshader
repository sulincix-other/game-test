shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Shallow swamp puddle surface: murky depth-tinted vertex colours feathered
// to transparent at the rim, plus a warm golden-hour sky sheen and gently
// animated ripple glints. Drawn over the damp-earth outer ring of the same
// mesh so puddles melt into the terrain instead of reading as hard discs.

uniform vec3 sheen_color : source_color = vec3(0.96, 0.85, 0.66);
uniform float sheen_strength : hint_range(0.0, 1.0) = 0.58;
uniform float ripple_strength : hint_range(0.0, 1.0) = 0.2;
uniform float ripple_speed : hint_range(0.0, 2.0) = 0.35;
uniform float opacity : hint_range(0.0, 1.0) = 0.9;

varying vec3 v_world;
varying float v_fade;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_fade = COLOR.a;
}

void fragment() {
	vec2 p = v_world.xz;
	float t = TIME * ripple_speed;
	float r1 = sin(p.x * 2.3 + t) * cos(p.y * 2.7 - t * 0.8);
	float r2 = sin((p.x + p.y) * 4.1 - t * 1.6);
	float ripple = r1 * 0.6 + r2 * 0.4;
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - v_world);
	float graze = 1.0 - clamp(view_dir.y, 0.0, 1.0);
	float water_mask = smoothstep(0.12, 0.72, v_fade);
	float sheen = clamp(
		sheen_strength * (0.48 + 1.25 * graze * graze) + ripple * ripple_strength * (0.22 + graze),
		0.0, 0.88
	) * water_mask;
	vec3 col = mix(COLOR.rgb, sheen_color, sheen);
	float glint = smoothstep(0.78, 1.0, ripple * 0.5 + 0.5) * graze * water_mask;
	col += vec3(1.0, 0.93, 0.78) * glint * 0.2;
	ALBEDO = col;
	ALPHA = clamp(v_fade * opacity, 0.0, 1.0);
}
