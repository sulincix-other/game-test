shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

// Soft glowing selection ring with a gentle time-based pulse.
//
// Works on any flat ring-shaped mesh in the local XZ plane (TorusMesh or the
// dashed bar ring): brightness comes from each fragment's cross-section
// distance to the ring centreline, so tube rims fade smoothly instead of
// showing hard polygon edges. Depth testing stays on (terrain and buildings
// occlude the ring) and scene fog still applies for distance consistency.

uniform vec4 ring_color : source_color = vec4(0.95, 0.81, 0.39, 1.0);
uniform float ring_radius = 0.5;
uniform float ring_half_width = 0.05;
uniform float ring_half_height = 0.05;
uniform float glow_energy = 1.35;
uniform float edge_softness : hint_range(0.05, 1.0) = 0.78;
uniform float pulse_speed = 2.6;
uniform float pulse_amount : hint_range(0.0, 0.6) = 0.22;
uniform float pulse_phase = 0.0;
uniform float breath_amount : hint_range(0.0, 0.06) = 0.016;
uniform float base_alpha : hint_range(0.0, 1.0) = 1.0;

varying vec3 ring_local;

void vertex() {
	float pulse = 0.5 + 0.5 * sin(TIME * pulse_speed + pulse_phase);
	VERTEX.xz *= 1.0 + breath_amount * (pulse * 2.0 - 1.0);
	ring_local = VERTEX;
}

void fragment() {
	float planar = length(ring_local.xz);
	vec2 offset = vec2(planar - ring_radius, ring_local.y);
	float d = length(offset / vec2(max(ring_half_width, 0.0005), max(ring_half_height, 0.0005)));
	float mask = 1.0 - smoothstep(1.0 - edge_softness, 1.0, d);
	if (mask <= 0.003) {
		discard;
	}
	float pulse = 0.5 + 0.5 * sin(TIME * pulse_speed + pulse_phase);
	float core = pow(mask, 1.6);
	float energy = glow_energy * (1.0 + pulse_amount * (pulse - 0.5));
	ALBEDO = ring_color.rgb * (0.70 + 0.55 * core) * energy;
	ALPHA = clamp(mask * ring_color.a * base_alpha, 0.0, 1.0);
}
