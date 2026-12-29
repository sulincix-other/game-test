shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
// Biome ground shader for ValleyGround. Vertex COLOR carries the authored /
// biome-restyled palette; FastNoiseLite look-up textures (TerrainNoiseLut)
// drive macro variation, multi-biome colour transitions, dirt trails, rocky
// patches and humid / marsh / desert tints. Texture sampling only (no loops),
// static (no TIME) and Compatibility / WebGL safe.

uniform int pattern_id = 0;
uniform float pattern_strength : hint_range(0.0, 1.0) = 0.3;
uniform float ripple_strength : hint_range(0.0, 1.0) = 0.0;
uniform float grain_strength : hint_range(0.0, 1.0) = 0.0;
uniform float freckle_strength : hint_range(0.0, 1.0) = 0.0;
uniform float litter_strength : hint_range(0.0, 1.0) = 0.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float moss_strength : hint_range(0.0, 1.0) = 0.0;
uniform float roughness_base : hint_range(0.0, 1.0) = 0.95;
uniform float specular_base : hint_range(0.0, 1.0) = 0.3;
uniform vec4 tint_light : source_color = vec4(0.85, 0.9, 0.55, 1.0);
uniform vec4 tint_accent : source_color = vec4(0.45, 0.6, 0.3, 1.0);
uniform vec4 tint_dark : source_color = vec4(0.2, 0.26, 0.18, 1.0);
// Palette-derived multi-biome tints (configured from ValleyGround palettes).
uniform vec4 terrain_dry : source_color = vec4(0.6, 0.64, 0.37, 1.0);
uniform vec4 terrain_lush : source_color = vec4(0.36, 0.54, 0.27, 1.0);
uniform vec4 terrain_earth : source_color = vec4(0.59, 0.47, 0.31, 1.0);
uniform vec4 terrain_trail : source_color = vec4(0.65, 0.54, 0.36, 1.0);
uniform vec4 terrain_rock : source_color = vec4(0.56, 0.52, 0.44, 1.0);
uniform vec4 terrain_submerged : source_color = vec4(0.24, 0.36, 0.34, 1.0);
uniform float noise_ready : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D biome_noise : filter_linear, repeat_enable;
uniform sampler2D detail_noise : filter_linear, repeat_enable;
uniform float biome_noise_scale = 0.017;
uniform float detail_noise_scale = 0.085;
uniform float macro_strength : hint_range(0.0, 1.0) = 1.0;

varying vec3 world_pos;
varying vec3 world_normal;

vec4 biome_at(vec2 p) {
	if (noise_ready < 0.5) {
		return vec4(0.5);
	}
	return texture(biome_noise, p);
}

vec4 detail_at(vec2 p) {
	if (noise_ready < 0.5) {
		return vec4(0.5);
	}
	return texture(detail_noise, p);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 base = COLOR.rgb;
	vec2 p = world_pos.xz;
	// Multi-octave texture sampling (unrolled): 2 biome octaves + 2 detail
	// octaves + 1 rotated warp/clump sample + 1 forest litter fleck sample.
	vec2 b_uv = p * biome_noise_scale;
	vec4 nb = biome_at(b_uv + vec2(0.13, 0.71)) * 0.62
		+ biome_at(b_uv * 2.07 + vec2(0.57, 0.19)) * 0.38;
	vec2 d_uv = p * detail_noise_scale;
	vec4 nd = detail_at(d_uv) * 0.60
		+ detail_at(d_uv * 2.13 + vec2(0.37, 0.83)) * 0.40;
	vec2 rp = vec2(p.x * 0.82 - p.y * 0.57, p.x * 0.57 + p.y * 0.82);
	vec4 nw = detail_at(rp * detail_noise_scale * 0.55 + vec2(0.41, 0.67));
	float macro = clamp(nb.r, 0.0, 1.0);
	float patch = clamp(nb.g, 0.0, 1.0);
	float rock_field = clamp(nb.b, 0.0, 1.0);
	float humid = clamp(nb.a, 0.0, 1.0);
	float grain = clamp(nd.r, 0.0, 1.0);
	float warp = clamp(nd.g, 0.0, 1.0);
	float clump = clamp(nd.b, 0.0, 1.0);
	float speck = clamp(nd.a, 0.0, 1.0);
	float macro_mod = mix(1.0, mix(0.92, 1.08, macro) * mix(0.97, 1.03, grain), macro_strength);
	float slope = clamp(1.0 - normalize(world_normal).y, 0.0, 1.0);

	float earthy_raw = smoothstep(-0.015, 0.062, base.r - base.g);
	float lum = 0.84 + 0.18 * dot(base, vec3(0.35, 0.55, 0.2));
	vec3 col = base;
	float rough = roughness_base;
	float spec = specular_base;

	if (pattern_id == 0) {
		// Meadow: painterly grass zones with warm/cool/sun sweeps.
		float drift = smoothstep(0.26, 0.74, patch * 0.65 + clump * 0.35);
		float warm_patch = smoothstep(0.42, 0.72, clump * 0.55 + patch * 0.45);
		float cool_patch = smoothstep(0.46, 0.76, humid);
		float sun_sweep = smoothstep(0.50, 0.80, macro * 0.6 + nw.b * 0.4);
		vec3 grass = mix(vec3(0.055, 0.185, 0.055), vec3(0.135, 0.30, 0.085), drift);
		grass = mix(grass, vec3(0.33, 0.33, 0.10), warm_patch * 0.32);
		grass = mix(grass, vec3(0.05, 0.20, 0.12), cool_patch * 0.30);
		grass = mix(grass, vec3(0.37, 0.35, 0.13), sun_sweep * 0.18);
		grass *= mix(0.84, 1.13, macro) * mix(1.0, macro_mod, 0.65);
		float earthiness = smoothstep(0.24, 0.66, earthy_raw * 0.86 + warp * 0.34 - 0.04);
		float dirt_detail = speck * 0.55 + clump * 0.45;
		vec3 dirt = mix(terrain_earth.rgb * 0.88, terrain_trail.rgb * 0.94, dirt_detail);
		dirt *= mix(0.86, 1.12, macro);
		col = mix(grass * lum, dirt * lum, earthiness);
		float soil_field = clump * 0.55 + patch * 0.45;
		float soil_zone = smoothstep(0.60, 0.72, soil_field) * (1.0 - earthiness);
		float soil_rim = smoothstep(0.54, 0.60, soil_field) * (1.0 - smoothstep(0.60, 0.67, soil_field)) * (1.0 - earthiness);
		col = mix(col, col * 1.12 + vec3(0.02, 0.018, 0.008), soil_rim * pattern_strength * 0.45);
		vec3 soil = mix(terrain_earth.rgb * 0.8, terrain_trail.rgb * 0.86, dirt_detail) * mix(0.9, 1.1, macro);
		col = mix(col, soil, clamp(soil_zone * pattern_strength * 0.62, 0.0, 0.55));
		float comb = nw.b * 0.6 + clump * 0.4;
		float comb_light = smoothstep(0.48, 0.78, comb) * pattern_strength * (1.0 - earthiness * 0.8);
		col = mix(col, col * vec3(1.10, 1.06, 0.88) + tint_light.rgb * 0.035, comb_light * 0.55);
		float swale = patch * 0.5 + clump * 0.5;
		col *= mix(0.93, 1.06, swale) * mix(1.0, macro_mod, 0.35);
		float clump_dark = 1.0 - smoothstep(0.34, 0.58, clump * 0.6 + warp * 0.4);
		col *= mix(1.0, 0.90, clump_dark * pattern_strength * 0.7);
	} else if (pattern_id == 1) {
		// Forest floor: deep moss, duff drifts, dappled light, leaf flecks.
		float drift = smoothstep(0.30, 0.72, patch * 0.65 + clump * 0.35);
		float duff_patch = smoothstep(0.40, 0.72, clump * 0.55 + humid * 0.45);
		float moss_patch = smoothstep(0.42, 0.74, patch * 0.55 + macro * 0.45);
		vec3 moss = mix(vec3(0.042, 0.115, 0.05), vec3(0.10, 0.205, 0.075), drift);
		moss = mix(moss, tint_accent.rgb * 0.5, moss_patch * 0.26);
		vec3 duff = mix(vec3(0.15, 0.10, 0.048), vec3(0.24, 0.165, 0.08), clump);
		float duff_mix = clamp(duff_patch * (0.38 + 0.34 * pattern_strength), 0.0, 0.78);
		vec3 floor_col = mix(moss, duff, duff_mix);
		float earthiness = smoothstep(0.32, 0.70, earthy_raw * 0.80 + warp * 0.34 - 0.04);
		vec3 dirt = mix(terrain_earth.rgb * 0.66, terrain_trail.rgb * 0.76, speck * 0.55 + clump * 0.45);
		dirt *= mix(0.86, 1.12, macro);
		col = mix(floor_col * lum, dirt * lum, earthiness);
		float dapple = macro * 0.55 + nw.b * 0.45;
		col *= mix(0.88, 1.13, smoothstep(0.30, 0.72, dapple)) * mix(1.0, macro_mod, 0.4);
		// Leaf-litter flecks from a high-frequency detail sample, thinned with
		// distance and suppressed on trails.
		float fleck = detail_at(p * 0.88 + vec2(warp, clump) * 0.06).a;
		float cluster = smoothstep(0.42, 0.68, patch * 0.55 + speck * 0.45);
		float foot = max(length(fwidth(p)), 0.0005);
		float fleck_fade = 1.0 - smoothstep(0.25, 0.85, foot * 2.6);
		float leaf = smoothstep(0.56, 0.74, fleck) * cluster * fleck_fade * (1.0 - earthiness);
		vec3 leaf_col = mix(tint_light.rgb, tint_dark.rgb * 1.5 + vec3(0.07, 0.05, 0.02), step(0.52, speck));
		col = mix(col, leaf_col, leaf * litter_strength * 0.62);
		float damp = smoothstep(0.50, 0.74, humid * 0.6 + clump * 0.4);
		col *= mix(1.0, 0.80, damp * wetness * pattern_strength);
		rough = mix(roughness_base, 0.60, damp * wetness * 0.5);
	} else if (pattern_id == 2) {
		// Desert: wind-combed sand ripples, soft sheen and dune drifts.
		col *= mix(0.94, 1.06, macro * 0.55 + grain * 0.45);
		col = mix(col, tint_accent.rgb, smoothstep(0.55, 0.85, patch) * 0.16);
		float phase_warp = warp * 2.2 + sin(p.y * 0.31 + p.x * 0.17) * 0.32;
		float lateral = p.x * 0.74 + p.y * 0.67;
		float along = lateral + phase_warp * 0.55 + (1.0 - clump) * 0.28;
		float phase = along * 5.1;
		float ripple_fade = 1.0 - smoothstep(0.55, 1.5, fwidth(phase));
		float r = sin(phase);
		float crest = smoothstep(0.10, 0.88, r);
		float trough = smoothstep(0.10, 0.88, -r);
		float fine_r = sin(phase * 2.0 + 0.7);
		col = mix(col, col * 1.09 + tint_light.rgb * 0.055, clamp(crest + smoothstep(0.3, 0.9, fine_r) * 0.25, 0.0, 1.0) * ripple_strength * ripple_fade * 0.72);
		col = mix(col, col * 0.82 + tint_dark.rgb * 0.03, trough * ripple_strength * ripple_fade * 0.60);
		float wind_band = nw.b * 0.5 + patch * 0.5;
		float g_light = smoothstep(0.52, 0.80, wind_band);
		float g_shadow = 1.0 - smoothstep(0.22, 0.48, wind_band);
		col = mix(col, tint_light.rgb, g_light * grain_strength * 0.16);
		col = mix(col, col * 0.90, g_shadow * grain_strength * 0.22);
		float dune_drift = macro * 0.65 + grain * 0.35;
		col *= mix(0.94, 1.07, dune_drift);
	} else {
		// Swamp / marsh: dark pools, wet rims, algae and sunlit scum films.
		float pool_noise = clump * 0.55 + humid * 0.45;
		float pool = smoothstep(0.44, 0.60, pool_noise);
		float pool_rim = smoothstep(0.36, 0.44, pool_noise) * (1.0 - smoothstep(0.44, 0.52, pool_noise));
		col *= mix(1.0, macro_mod, 0.45);
		col = mix(col, tint_dark.rgb, pool * pattern_strength * 0.82);
		col = mix(col, col * 0.72 + tint_accent.rgb * 0.04, pool_rim * pattern_strength * 0.60);
		rough = mix(roughness_base, 0.30, pool * wetness * pattern_strength);
		spec = mix(specular_base, 0.44, pool * wetness * pattern_strength);
		float algae_n = patch * 0.55 + humid * 0.45;
		float algae = smoothstep(0.50, 0.72, algae_n) * (1.0 - pool * 0.85);
		col = mix(col, col * vec3(0.86, 1.0, 0.76) + tint_accent.rgb * 0.10, algae * moss_strength * 0.55);
		float foot = max(length(fwidth(p)), 0.0005);
		float film_fade = 1.0 - smoothstep(0.22, 0.70, foot * 4.6);
		float film_cluster = smoothstep(0.40, 0.66, patch * 0.55 + speck * 0.45);
		float scum = smoothstep(0.62, 0.78, speck) * film_cluster * film_fade;
		col = mix(col, tint_light.rgb, scum * freckle_strength * 0.38);
		float swirl = nw.b * 0.55 + macro * 0.45;
		col *= mix(0.94, 1.05, swirl);
	}

	// Common multi-biome passes driven by the FastNoiseLite look-up textures.
	float earthiness_all = smoothstep(0.26, 0.68, earthy_raw * 0.86 + warp * 0.34 - 0.04);
	// Rocky patches: ridged noise fields plus cliff slopes reveal warm stone.
	float rock_patch = smoothstep(0.60, 0.84, rock_field) * (0.28 + 0.45 * pattern_strength);
	float rock_slope = smoothstep(0.08, 0.38, slope) * 0.62;
	float rock_mix = clamp(max(rock_patch, rock_slope) * (1.0 - earthiness_all * 0.85), 0.0, 0.65);
	vec3 rock_col = terrain_rock.rgb * mix(0.80, 1.12, grain) * mix(0.92, 1.05, macro);
	rock_col = mix(rock_col, rock_col * vec3(0.80, 0.95, 0.74), smoothstep(0.55, 0.80, humid) * (1.0 - rock_patch));
	col = mix(col, rock_col, rock_mix);
	// Humid / marsh tint: moisture pockets pull lush, cooler and slightly darker.
	float humid_mask = smoothstep(0.50, 0.82, humid) * smoothstep(0.35, 0.65, patch) * (1.0 - earthiness_all) * (1.0 - rock_mix);
	float humid_scale = pattern_id == 2 ? 0.25 : 1.0;
	vec3 humid_col = mix(terrain_lush.rgb, terrain_submerged.rgb, 0.28) * 0.80;
	col = mix(col, humid_col * lum, humid_mask * humid_scale * (0.16 + 0.14 * pattern_strength));
	// Dry / desert tint: sun-bleached patches pull neutral warm dry palette.
	float dry_mask = smoothstep(0.58, 0.86, patch * 0.55 + macro * 0.45) * (1.0 - earthiness_all) * (1.0 - rock_mix);
	float dry_tint = 0.14 + (pattern_id == 2 ? 0.10 : 0.0);
	col = mix(col, terrain_dry.rgb * 0.88 * lum, dry_mask * dry_tint);
	// Subtle macro variation unifies vertex-colour boundaries across biomes.
	col *= mix(1.0, mix(0.95, 1.05, macro) * mix(0.97, 1.03, grain), macro_strength);

	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = spec;
}
