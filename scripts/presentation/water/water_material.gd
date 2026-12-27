class_name WaterMaterial
extends RefCounted
## Shared water/vertex materials and the animated ripple shader used by
## [ValleyWater]. Split out of valley_water.gd to keep files within the
## project hygiene line budget.

static var _materials: Dictionary = {}

const SHADER_CODE: String = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;
uniform float ripple_speed = 0.42;
uniform float ripple_scale = 0.78;
uniform float ripple_strength : hint_range(0.0, 0.6) = 0.18;
uniform float glint_threshold : hint_range(0.3, 0.95) = 0.7;
uniform float glint_strength : hint_range(0.0, 1.0) = 0.22;
uniform float emission_boost : hint_range(0.0, 0.6) = 0.075;
uniform vec3 deep_tint : source_color = vec3(0.04, 0.28, 0.45);
uniform vec3 shallow_tint : source_color = vec3(0.42, 0.78, 0.74);
uniform vec3 sky_reflect : source_color = vec3(0.6, 0.76, 0.9);
uniform vec3 sun_glint : source_color = vec3(1.0, 0.88, 0.62);
varying vec3 world_pos;
float water_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float water_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = water_hash(i);
	float b = water_hash(i + vec2(1.0, 0.0));
	float c = water_hash(i + vec2(0.0, 1.0));
	float d = water_hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}
float water_fbm(vec2 p) {
	float sum = water_noise(p) * 0.62;
	sum += water_noise(p * 2.07 + vec2(3.1, 7.4)) * 0.38;
	return sum;
}
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = world_pos.xz;
	float t = TIME * ripple_speed;
	// Layered wind ripples drifting in two directions.
	float w1 = water_fbm(p * ripple_scale + vec2(t * 0.55, t * 0.32));
	float w2 = water_fbm(p * ripple_scale * 2.6 + vec2(-t * 0.38, t * 0.6) + vec2(11.3, 5.7));
	float w3 = water_noise(p * ripple_scale * 6.1 + vec2(t * 0.9, -t * 0.55) + vec2(23.1, 9.4));
	float wave = w1 * 0.56 + w2 * 0.32 + w3 * 0.12;
	vec3 tint = COLOR.rgb;
	float alpha = COLOR.a;
	float body = smoothstep(0.0, 0.55, alpha);
	float depth = smoothstep(0.30, 0.95, alpha);
	// Depth grade: glassy turquoise shallows falling to rich teal-blue depths.
	vec3 graded = mix(shallow_tint, deep_tint, depth);
	graded = mix(graded, tint, 0.5);
	vec3 col = mix(tint, graded, mix(0.34, 0.78, depth) * smoothstep(0.12, 0.5, alpha));
	float ripple_mod = (wave - 0.5) * 2.0;
	// Soft caustic ribbons drifting through the shallows and mid-water.
	float caustic = water_fbm(p * 1.9 + vec2(t * 0.22, -t * 0.18));
	float ribbons = pow(clamp(0.5 + 0.5 * sin((p.x + p.y * 1.4) * 2.2 + caustic * 9.0 + t * 0.8), 0.0, 1.0), 3.0);
	col += vec3(0.20, 0.34, 0.28) * ribbons * (1.0 - depth * 0.65) * body * 0.55;
	col *= 1.0 + ripple_strength * ripple_mod * (0.35 + 0.65 * body);
	// View-angle sky sheen (fresnel) with a warm golden-hour horizon bounce.
	vec3 n_view = normalize(NORMAL + vec3((w1 - 0.5) * 0.42, (w2 - 0.5) * 0.34, 0.0));
	float fresnel = pow(1.0 - clamp(dot(n_view, VIEW), 0.0, 1.0), 3.0);
	float sheen = clamp(fresnel * 0.72 + depth * 0.1, 0.0, 1.0);
	col = mix(col, mix(sky_reflect, vec3(0.98, 0.86, 0.66), 0.36), sheen * 0.38 * body);
	ALBEDO = col;
	ALPHA = clamp(alpha * (0.95 + 0.07 * wave), 0.0, 1.0);
	ROUGHNESS = mix(0.2, 0.08, sheen);
	METALLIC = 0.0;
	SPECULAR = 0.5;
	float glint = smoothstep(glint_threshold, glint_threshold + 0.14, wave + (w2 - 0.5) * 0.5);
	float sparkle = smoothstep(0.82, 0.96, w3 * 0.55 + w2 * 0.45) * body;
	EMISSION = col * emission_boost + sun_glint * (glint * glint_strength * body + sparkle * 0.36);
	NORMAL = n_view;
}
"""
## Shared ripple material. Falls back to a vertex-coloured StandardMaterial3D
## when a ShaderMaterial cannot be created.
static func water_material() -> Material:
	if _materials.has(&"water"):
		return _materials[&"water"] as Material
	var shader := Shader.new()
	var material: Material = null
	if shader != null:
		shader.code = SHADER_CODE
		if not shader.code.is_empty():
			var shader_material := ShaderMaterial.new()
			shader_material.shader = shader
			shader_material.render_priority = 2
			material = shader_material
	if material == null:
		var fallback := StandardMaterial3D.new()
		fallback.albedo_color = Color.WHITE
		fallback.vertex_color_use_as_albedo = true
		fallback.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fallback.roughness = 0.18
		fallback.metallic = 0.0
		fallback.emission_enabled = true
		fallback.emission = Color(0.04, 0.12, 0.15)
		fallback.emission_energy_multiplier = 0.25
		fallback.cull_mode = BaseMaterial3D.CULL_DISABLED
		fallback.render_priority = 2
		material = fallback
	_materials[&"water"] = material
	return material
## Opaque vertex-coloured material shared by every dressing mesh.
static func vertex_material() -> StandardMaterial3D:
	if _materials.has(&"vertex"):
		return _materials[&"vertex"] as StandardMaterial3D
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.WHITE
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.92
	material.metallic = 0.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_materials[&"vertex"] = material
	return material
## Translucent vertex-coloured fallback shared by non-water overlays if needed.
static func clear_water_material_cache() -> void:
	_materials.clear()
