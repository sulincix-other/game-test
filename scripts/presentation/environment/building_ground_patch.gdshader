shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_lambert, specular_disabled;
// Visual-only dirt/stone ground patch draped under a building footprint.
// Mesh UVs hold local normalized ellipse coordinates (-1..1); FastNoiseLite
// detail texture feathers the rim and mottles packed earth and stone chips.
// No per-pixel loops; Compatibility / WebGL safe.

uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform float noise_ready : hint_range(0.0, 1.0) = 0.0;
uniform float noise_scale = 0.085;
uniform float edge_noise_scale = 0.16;
uniform vec4 dirt_color : source_color = vec4(0.45, 0.35, 0.21, 1.0);
uniform vec4 stone_color : source_color = vec4(0.56, 0.52, 0.44, 1.0);
uniform vec4 rim_color : source_color = vec4(0.52, 0.44, 0.30, 1.0);
uniform float opacity : hint_range(0.0, 1.0) = 0.98;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 l = UV;
	float r = length(l);
	float ang = atan(l.y, l.x);
	vec4 n = vec4(0.5);
	vec4 e = vec4(0.5);
	if (noise_ready >= 0.5) {
		n = texture(noise_tex, world_pos.xz * noise_scale);
		e = texture(noise_tex, world_pos.xz * edge_noise_scale + vec2(0.37, 0.61));
	}
	float lobes = 0.05 * sin(ang * 5.0 + e.a * 6.2832) + 0.035 * sin(ang * 9.0 - e.g * 4.0);
	float edge_r = r + (e.g - 0.5) * 0.22 + (n.b - 0.5) * 0.12 + lobes * 0.7;
	float alpha = 1.0 - smoothstep(0.66, 0.985, edge_r);
	alpha *= 1.0 - smoothstep(0.93, 0.998, r);
	// Packed earth centre with stone chips and a slightly drier trodden fringe.
	float mottle = n.r * 0.55 + n.b * 0.45;
	vec3 earth = mix(dirt_color.rgb * 0.74, dirt_color.rgb * 1.14, mottle);
	float chip = smoothstep(0.58, 0.78, n.a * 0.6 + e.b * 0.4);
	vec3 stone = mix(stone_color.rgb * 0.80, stone_color.rgb * 1.12, e.r);
	vec3 col = mix(earth, stone, chip * 0.68);
	float fringe = smoothstep(0.58, 0.90, edge_r);
	col = mix(col, rim_color.rgb * mix(0.84, 1.05, e.b), fringe * 0.48);
	// Subtle darkening right under the foundation edge.
	float contact = smoothstep(0.18, 0.48, r) * (1.0 - smoothstep(0.48, 0.72, r));
	col *= 1.0 - contact * 0.18;
	ALBEDO = col;
	ALPHA = alpha * opacity;
	ROUGHNESS = 0.97;
	SPECULAR = 0.06;
}
