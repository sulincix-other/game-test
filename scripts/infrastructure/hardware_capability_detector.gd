class_name HardwareCapabilityDetector
extends RefCounted
## Read-only hardware capability probe for first-run graphics preset selection.
##
## Presentation-only and side-effect free: never touches gameplay state, never
## writes settings, and never forces a preset over an explicit manual choice.
## Detection combines platform features (Web/mobile), software/virtual GPU
## adapter names and Godot's adapter type, CPU core count and physical RAM.
## Pure classification helpers accept explicit inputs so tests stay deterministic
## on any machine.

## Phones/tablets/Web builds already default to Low through platform policy.
## A desktop with two logical cores or fewer cannot feed a 2,000-unit battle.
const LOW_END_CPU_CORES_MAX: int = 2
## Below ~4 GiB physical RAM the OS starts paging during map build + battle.
const LOW_END_PHYSICAL_MEMORY_BYTES: int = 4 * 1024 * 1024 * 1024

## Known CPU/software rasterizers and legacy basic-display drivers. Matched
## case-insensitively against RenderingServer.get_video_adapter_name().
const SOFTWARE_ADAPTER_MARKERS: Array[String] = [
	"llvmpipe",
	"softpipe",
	"swiftshader",
	"software",
	"swrast",
	"mesa offscreen",
	"basic render driver",
	"microsoft basic render",
	"virgl",
	"virtualbox",
	"vmware svga",
]
## Old low-power integrated GPUs that advertise themselves by name while the
## engine reports DEVICE_TYPE_OTHER under OpenGL Compatibility. Modern Iris Xe,
## Arc, Radeon and discrete NVIDIA names do not match these substrings.
const WEAK_ADAPTER_MARKERS: Array[String] = [
	"intel(r) hd graphics",
	"intel hd graphics",
	"gma 950",
	"gma 3150",
	"mali-400",
	"adreno (tm) 3",
]


## True when [param adapter_name] identifies a software or virtual rasterizer.
static func is_software_adapter_name(adapter_name: String) -> bool:
	var lowered: String = adapter_name.strip_edges().to_lower()
	if lowered.is_empty():
		return false
	for marker: String in SOFTWARE_ADAPTER_MARKERS:
		if lowered.contains(marker):
			return true
	return false


## True when [param adapter_name] identifies a known weak/legacy GPU family.
static func is_weak_adapter_name(adapter_name: String) -> bool:
	var lowered: String = adapter_name.strip_edges().to_lower()
	if lowered.is_empty():
		return false
	for marker: String in WEAK_ADAPTER_MARKERS:
		if lowered.contains(marker):
			return true
	return false


## Pure classification of explicit capability inputs. Returns
## {low_end: bool, reasons: Array[String]} where reasons are stable ids:
## "web", "mobile", "software_renderer", "virtual_gpu", "weak_gpu", "cpu", "ram".
static func classify_capabilities(capabilities: Dictionary) -> Dictionary:
	var reasons: Array[String] = []
	if bool(capabilities.get("web", false)):
		reasons.append("web")
	if bool(capabilities.get("mobile", false)):
		reasons.append("mobile")
	if bool(capabilities.get("headless", false)):
		# Dedicated servers render nothing; keep the normal desktop default so
		# headless tests/benchmarks do not flip presets unpredictably.
		reasons.clear()
		return {"low_end": false, "reasons": reasons}
	var adapter_name: String = String(capabilities.get("adapter_name", ""))
	var adapter_type: int = int(capabilities.get("adapter_type", RenderingDevice.DEVICE_TYPE_OTHER))
	if is_software_adapter_name(adapter_name):
		reasons.append("software_renderer")
	elif adapter_type == RenderingDevice.DEVICE_TYPE_CPU:
		reasons.append("software_renderer")
	elif adapter_type == RenderingDevice.DEVICE_TYPE_VIRTUAL_GPU:
		reasons.append("virtual_gpu")
	elif is_weak_adapter_name(adapter_name):
		reasons.append("weak_gpu")
	var cpu_count: int = int(capabilities.get("cpu_count", 0))
	if cpu_count > 0 and cpu_count <= LOW_END_CPU_CORES_MAX:
		reasons.append("cpu")
	var memory_bytes: int = int(capabilities.get("physical_memory_bytes", 0))
	if memory_bytes > 0 and memory_bytes < LOW_END_PHYSICAL_MEMORY_BYTES:
		reasons.append("ram")
	var low_end: bool = not reasons.is_empty()
	return {"low_end": low_end, "reasons": reasons}


## Reads the live engine capabilities. Safe on headless (no display calls).
static func detect_capabilities() -> Dictionary:
	var display_name: String = DisplayServer.get_name()
	var headless: bool = display_name == "headless" or display_name.is_empty()
	var adapter_name: String = ""
	var adapter_type: int = RenderingDevice.DEVICE_TYPE_OTHER
	if not headless:
		adapter_name = RenderingServer.get_video_adapter_name()
		if RenderingServer.has_method("get_video_adapter_type"):
			adapter_type = int(RenderingServer.call("get_video_adapter_type"))
	var memory_info: Dictionary = OS.get_memory_info()
	var physical_bytes: int = 0
	if memory_info.has("physical"):
		physical_bytes = int(memory_info["physical"])
	return {
		"web": OS.has_feature("web"),
		"mobile": (
			OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")
		),
		"headless": headless,
		"adapter_name": adapter_name,
		"adapter_type": adapter_type,
		"cpu_count": OS.get_processor_count(),
		"physical_memory_bytes": physical_bytes,
	}


## Live low-end hardware classification (excludes Web/mobile platform flags,
## which [method GameSettings.compute_recommended_graphics_quality] already
## treats as Low).
static func detect_low_end_hardware() -> bool:
	var classification: Dictionary = classify_capabilities(detect_capabilities())
	return bool(classification.get("low_end", false))


## Live classification reasons (stable ids sorted in detection order).
static func detect_reasons() -> Array[String]:
	var classification: Dictionary = classify_capabilities(detect_capabilities())
	var raw: Variant = classification.get("reasons", [] as Array[String])
	if raw is Array:
		var parsed: Array[String] = []
		for entry: Variant in raw as Array:
			parsed.append(String(entry))
		return parsed
	return [] as Array[String]
