extends "res://tests/framework/test_case.gd"
## Low-end hardware detection, graphics preset policy, manual-choice persistence,
## Low light/shadow budget and adaptive battle quality governor guardrails.

const TEST_CFG: String = "/tmp/opencode/test_graphics_settings_low_end.cfg"


func before_each() -> void:
	GameSettings.set_save_path_override(TEST_CFG)
	GameSettings.reset_defaults(TEST_CFG)


func after_each() -> void:
	GameSettings.set_save_path_override("")
	if FileAccess.file_exists(TEST_CFG):
		DirAccess.remove_absolute(TEST_CFG)


func test_software_and_weak_adapter_detection() -> void:
	assert_true(HardwareCapabilityDetector.is_software_adapter_name("llvmpipe (LLVM 22.1.8, 256 bits)"))
	assert_true(HardwareCapabilityDetector.is_software_adapter_name("Google SwiftShader"))
	assert_true(HardwareCapabilityDetector.is_software_adapter_name("Mesa OffScreen"))
	assert_true(HardwareCapabilityDetector.is_software_adapter_name("Microsoft Basic Render Driver"))
	assert_false(HardwareCapabilityDetector.is_software_adapter_name("AMD Radeon RX 7900 XT"))
	assert_true(HardwareCapabilityDetector.is_weak_adapter_name("Intel(R) HD Graphics 4000"))
	assert_false(HardwareCapabilityDetector.is_weak_adapter_name("Intel(R) Iris(R) Xe Graphics"))


func test_classify_capabilities_low_end_reasons() -> void:
	var strong_desktop: Dictionary = HardwareCapabilityDetector.classify_capabilities({
		"adapter_name": "AMD Radeon RX 7900 XT",
		"adapter_type": RenderingDevice.DEVICE_TYPE_DISCRETE_GPU,
		"cpu_count": 16,
		"physical_memory_bytes": 32 * 1024 * 1024 * 1024,
	})
	assert_false(bool(strong_desktop["low_end"]), "strong desktop keeps default preset")
	assert_eq((strong_desktop["reasons"] as Array).size(), 0, "no low-end reasons")
	var software: Dictionary = HardwareCapabilityDetector.classify_capabilities({
		"adapter_name": "llvmpipe (LLVM 22.1.8)",
		"cpu_count": 16,
		"physical_memory_bytes": 32 * 1024 * 1024 * 1024,
	})
	assert_true(bool(software["low_end"]), "software renderer is low-end")
	assert_true((software["reasons"] as Array).has("software_renderer"))
	var low_cpu: Dictionary = HardwareCapabilityDetector.classify_capabilities({
		"adapter_name": "AMD Radeon",
		"cpu_count": HardwareCapabilityDetector.LOW_END_CPU_CORES_MAX,
		"physical_memory_bytes": 32 * 1024 * 1024 * 1024,
	})
	assert_true(bool(low_cpu["low_end"]), "2 cores is low-end")
	assert_true((low_cpu["reasons"] as Array).has("cpu"))
	var low_ram: Dictionary = HardwareCapabilityDetector.classify_capabilities({
		"adapter_name": "AMD Radeon",
		"cpu_count": 8,
		"physical_memory_bytes": HardwareCapabilityDetector.LOW_END_PHYSICAL_MEMORY_BYTES - 1,
	})
	assert_true(bool(low_ram["low_end"]), "below 4 GiB is low-end")
	assert_true((low_ram["reasons"] as Array).has("ram"))
	var virtual_gpu: Dictionary = HardwareCapabilityDetector.classify_capabilities({
		"adapter_name": "Generic Display",
		"adapter_type": RenderingDevice.DEVICE_TYPE_VIRTUAL_GPU,
		"cpu_count": 8,
		"physical_memory_bytes": 32 * 1024 * 1024 * 1024,
	})
	assert_true(bool(virtual_gpu["low_end"]), "virtual GPU is low-end")
	var headless: Dictionary = HardwareCapabilityDetector.classify_capabilities({
		"headless": true,
		"adapter_name": "llvmpipe",
		"cpu_count": 1,
		"physical_memory_bytes": 1024,
	})
	assert_false(bool(headless["low_end"]), "headless server keeps desktop default")
	assert_eq((headless["reasons"] as Array).size(), 0, "headless clears reasons")


func test_recommended_quality_policy() -> void:
	assert_eq(GameSettings.compute_recommended_graphics_quality(true, false), GameSettings.GRAPHICS_QUALITY_LOW)
	assert_eq(GameSettings.compute_recommended_graphics_quality(false, true), GameSettings.GRAPHICS_QUALITY_LOW)
	assert_eq(GameSettings.compute_recommended_graphics_quality(false, false), GameSettings.GRAPHICS_QUALITY_MEDIUM)
	assert_eq(
		GameSettings.compute_recommended_graphics_quality(false, false, true),
		GameSettings.GRAPHICS_QUALITY_LOW, "detected low-end hardware defaults Low"
	)
	assert_eq(GameSettings.get_recommended_graphics_quality(), GameSettings.compute_recommended_graphics_quality(
		OS.has_feature("web"),
		OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios"),
		HardwareCapabilityDetector.detect_low_end_hardware()
	))


func test_manual_choice_persists_and_missing_key_uses_recommended() -> void:
	if FileAccess.file_exists(TEST_CFG):
		DirAccess.remove_absolute(TEST_CFG)
	assert_true(GameSettings.load_settings(TEST_CFG), "missing cfg loads defaults")
	assert_eq(GameSettings.get_graphics_quality(), GameSettings.get_recommended_graphics_quality(),
		"no saved choice uses recommended preset")
	assert_true(GameSettings.set_value(&"graphics_quality", GameSettings.GRAPHICS_QUALITY_HIGH))
	assert_true(GameSettings.save_settings(TEST_CFG))
	assert_true(GameSettings.load_settings(TEST_CFG))
	assert_eq(GameSettings.get_graphics_quality(), GameSettings.GRAPHICS_QUALITY_HIGH,
		"explicit manual High survives reload even when auto policy would pick Low")
	# Legacy config with other keys but no graphics_quality still gets recommended.
	var legacy := ConfigFile.new()
	legacy.set_value(GameSettings.SECTION, "master_volume", 40)
	assert_eq(legacy.save(TEST_CFG), OK)
	assert_true(GameSettings.load_settings(TEST_CFG))
	assert_eq(GameSettings.get_graphics_quality(), GameSettings.get_recommended_graphics_quality(),
		"config without graphics_quality key falls back to recommendation")


func test_low_preset_budget_and_restore() -> void:
	assert_almost_eq(GraphicsSettingsApplier.get_render_scale(GraphicsSettingsApplier.QUALITY_LOW), 0.6, 0.0001)
	assert_eq(GraphicsSettingsApplier.get_msaa_3d(GraphicsSettingsApplier.QUALITY_LOW), Viewport.MSAA_DISABLED)
	assert_true(GraphicsSettingsApplier.are_shadows_enabled(GraphicsSettingsApplier.QUALITY_LOW), "Low keeps sun shadows for matching lighting")
	assert_eq(GraphicsSettingsApplier.get_shadow_atlas_size(GraphicsSettingsApplier.QUALITY_LOW), 1024)
	assert_eq(GraphicsSettingsApplier.get_msaa_3d(GraphicsSettingsApplier.QUALITY_HIGH), Viewport.MSAA_2X)
	assert_true(GraphicsSettingsApplier.are_shadows_enabled(GraphicsSettingsApplier.QUALITY_MEDIUM))
	assert_true(GraphicsSettingsApplier.are_point_light_shadows_enabled(GraphicsSettingsApplier.QUALITY_MEDIUM))
	assert_false(GraphicsSettingsApplier.are_point_light_shadows_enabled(GraphicsSettingsApplier.QUALITY_LOW))

	var env := Environment.new()
	env.glow_enabled = true
	env.fog_enabled = true
	GraphicsSettingsApplier.apply_to_environment(env, GraphicsSettingsApplier.QUALITY_LOW)
	assert_true(env.glow_enabled, "Low keeps authored glow (same lighting look)")
	assert_true(env.fog_enabled, "Low keeps authored fog (same lighting look)")
	GraphicsSettingsApplier.apply_to_environment(env, GraphicsSettingsApplier.QUALITY_HIGH)
	assert_true(env.glow_enabled, "High restores authored glow")
	assert_true(env.fog_enabled, "High restores authored fog")
	env.glow_enabled = false
	GraphicsSettingsApplier.apply_to_environment(env, GraphicsSettingsApplier.QUALITY_LOW)
	assert_true(env.glow_enabled, "Low restores the authored glow flag")

	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 95.0
	GraphicsSettingsApplier.apply_to_directional_light(sun, GraphicsSettingsApplier.QUALITY_LOW, 90.0)
	assert_true(sun.shadow_enabled, "Low keeps sun shadow with short reach")
	assert_almost_eq(sun.directional_shadow_max_distance, GraphicsSettingsApplier.LOW_SHADOW_DISTANCE)
	GraphicsSettingsApplier.apply_to_directional_light(sun, GraphicsSettingsApplier.QUALITY_MEDIUM, 90.0)
	assert_true(sun.shadow_enabled, "Medium restores sun shadow")
	assert_almost_eq(sun.directional_shadow_max_distance, GraphicsSettingsApplier.MEDIUM_SHADOW_DISTANCE)

	var fire := OmniLight3D.new()
	fire.shadow_enabled = true
	GraphicsSettingsApplier.apply_to_light(fire, GraphicsSettingsApplier.QUALITY_LOW)
	assert_false(fire.shadow_enabled, "Low disables point light shadows")
	GraphicsSettingsApplier.apply_to_light(fire, GraphicsSettingsApplier.QUALITY_HIGH)
	assert_true(fire.shadow_enabled, "High restores authored point light shadow")
	sun.free()
	fire.free()


func test_apply_to_scene_walks_once_and_handles_lights() -> void:
	var root := Node3D.new()
	add_root_node(root)
	var env_node := WorldEnvironment.new()
	env_node.environment = Environment.new()
	env_node.environment.glow_enabled = true
	root.add_child(env_node)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	root.add_child(sun)
	var omni := OmniLight3D.new()
	omni.shadow_enabled = true
	root.add_child(omni)
	GraphicsSettingsApplier.apply_to_scene(root, GraphicsSettingsApplier.QUALITY_LOW)
	assert_true(env_node.environment.glow_enabled, "Low keeps authored glow")
	assert_true(sun.shadow_enabled, "Low keeps sun shadows")
	assert_false(omni.shadow_enabled, "Low skips point light shadows")
	GraphicsSettingsApplier.apply_to_scene(root, GraphicsSettingsApplier.QUALITY_HIGH)
	assert_true(env_node.environment.glow_enabled)
	assert_true(sun.shadow_enabled)
	assert_true(omni.shadow_enabled)
	GraphicsSettingsApplier.invalidate_scene_cache()


func test_adaptive_quality_governor_escalates_and_recovers_with_hysteresis() -> void:
	var gov := AdaptiveQualityGovernor.new()
	assert_eq(gov.get_level(), 0)
	assert_false(gov.is_active())
	# Ignored huge loading stall cannot trigger a drop.
	gov.sample(1.5)
	assert_eq(gov.get_level(), 0)
	# Sustained 10 FPS escalates after the slow hold to REDUCED.
	for _i: int in range(25):
		gov.sample(0.1)
	assert_eq(gov.get_level(), 1, "slow frames reduce nonessential presentation")
	for _i: int in range(50):
		gov.sample(0.1)
	assert_eq(gov.get_level(), 2, "continued slow frames reach minimal")
	# Occasional fast frames do not instantly restore; sustained fast time does.
	for _i: int in range(10):
		gov.sample(0.01)
	assert_eq(gov.get_level(), 2, "short fast burst keeps hysteresis")
	for _i: int in range(500):
		gov.sample(0.01)
	assert_eq(gov.get_level(), 1, "sustained fast frames step back up")
	for _i: int in range(450):
		gov.sample(0.01)
	assert_eq(gov.get_level(), 0, "sustained fast frames restore full preset")
	gov.reset()
	assert_eq(gov.get_level(), 0)
	assert_eq(gov.get_smoothed_frame_seconds(), 0.0)
	assert_almost_eq(AdaptiveQualityGovernor.effective_render_scale(0.6, 2), 0.45, 0.0001)
	assert_almost_eq(AdaptiveQualityGovernor.effective_render_scale(1.0, 2), 0.75, 0.0001)
	assert_almost_eq(AdaptiveQualityGovernor.effective_render_scale(1.0, 1), 1.0, 0.0001)


func test_settings_overlay_exposes_low_end_copy() -> void:
	assert_true(SettingsOverlay.HELPER_GRAPHICS_QUALITY.contains("60%"),
		"helper reflects Low render scale")
	assert_true(SettingsOverlay.HELPER_GRAPHICS_QUALITY.contains("auto-selected"),
		"helper mentions automatic low-end selection")
	assert_true(SettingsOverlay.HELPER_GRAPHICS_QUALITY.contains("animations stay on"),
		"helper preserves strict 3D/animation promise")


func test_atmosphere_adaptive_visuals_restore_and_manual_quality_resets() -> void:
	GameSettings.set_value(&"graphics_quality", GameSettings.GRAPHICS_QUALITY_MEDIUM)
	GameSettings.apply_to_engine()
	var scene := Node3D.new()
	add_root_node(scene)
	var env := Environment.new()
	env.glow_enabled = true
	env.fog_enabled = true
	var atmosphere := AtmosphereDirector.new()
	atmosphere.name = "WorldEnvironment"
	atmosphere.environment = env
	scene.add_child(atmosphere)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 95.0
	scene.add_child(sun)
	await get_scene_tree().process_frame
	await get_scene_tree().process_frame
	assert_true(env.glow_enabled and env.fog_enabled, "Medium atmosphere keeps glow/fog")
	assert_true(sun.shadow_enabled, "Medium keeps sun shadows")
	var base_distance: float = sun.directional_shadow_max_distance
	# Sustained slow frames escalate presentation adaptation.
	for _i: int in range(80):
		atmosphere._process(0.1)
	assert_true(atmosphere.is_adaptive_quality_active(), "slow frame stream activates adaptation")
	assert_eq(atmosphere.get_adaptive_quality_level(), AdaptiveQualityGovernor.LEVEL_MINIMAL)
	assert_false(sun.shadow_enabled, "minimal adaptive level disables sun shadows")
	assert_false(env.glow_enabled, "minimal adaptive level disables glow")
	assert_false(env.fog_enabled, "minimal adaptive level disables fog")
	# Manual quality change resets adaptation and restores the new preset.
	GameSettings.set_value(&"graphics_quality", GameSettings.GRAPHICS_QUALITY_HIGH)
	GameSettings.apply_to_engine()
	atmosphere._process(0.6)
	assert_false(atmosphere.is_adaptive_quality_active(), "manual quality change resets adaptation")
	assert_eq(atmosphere.get_adaptive_quality_level(), AdaptiveQualityGovernor.LEVEL_FULL)
	assert_true(sun.shadow_enabled, "High restores sun shadows")
	assert_true(env.glow_enabled and env.fog_enabled, "High restores glow/fog")
	assert_true(sun.directional_shadow_max_distance >= base_distance,
		"High restores full shadow reach")
