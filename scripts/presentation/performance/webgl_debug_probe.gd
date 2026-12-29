class_name WebglDebugProbe
extends RefCounted
## Debug-safe, read-only WebGL startup/loading probe.
##
## On Web builds only, mirrors coarse boot/loading milestones into a read-only
## `window.__zurnaProbe` JS object so the external WebGL benchmark harness can
## read applied quality/render-scale and loading-stage timings without touching
## gameplay state or requiring gameplay code to depend on it. Evaluation is a
## no-op on native/headless platforms and failures are silently ignored.

const GLOBAL_OBJECT: String = "__zurnaProbe"


## True only on rendered Web builds (not headless / native).
static func is_enabled() -> bool:
	if not OS.has_feature("web"):
		return false
	return not GraphicsSettingsApplier.is_headless()


## Merges [param payload] into window.__zurnaProbe and stamps JS performance.now().
static func record(payload: Dictionary) -> void:
	if not is_enabled() or payload.is_empty():
		return
	_write_script(payload, "")


## Stores JS performance.now() under [param marker_name] and merges [param payload].
static func mark(marker_name: String, payload: Dictionary = {}) -> void:
	if not is_enabled() or marker_name.is_empty():
		return
	_write_script(payload, marker_name)


## Appends a timestamped entry to window.__zurnaProbe[history_key].
static func push(history_key: String, payload: Dictionary = {}) -> void:
	if not is_enabled() or history_key.is_empty():
		return
	var encoded: String = JSON.stringify(payload)
	var js_payload: String = JSON.stringify(encoded)
	var js_key: String = JSON.stringify(history_key)
	var script: String = (
		"(function(){var p=window.%s||{};var now=(typeof performance!=='undefined')?performance.now():0;"
		+"var d=JSON.parse(%s);d.atMs=now;var k=%s;"
		+"if(!Array.isArray(p[k])){p[k]=[];}p[k].push(d);"
		+"p.updatedAtMs=now;window.%s=p;})();"
	) % [GLOBAL_OBJECT, js_payload, js_key, GLOBAL_OBJECT]
	JavaScriptBridge.eval(script, true)


static func _write_script(payload: Dictionary, marker_name: String) -> void:
	var encoded: String = JSON.stringify(payload)
	var js_payload: String = JSON.stringify(encoded)
	var js_marker: String = JSON.stringify(marker_name)
	var script: String = (
		"(function(){var p=window.%s||{};var now=(typeof performance!=='undefined')?performance.now():0;"
		+"var d=JSON.parse(%s);for(var k in d){p[k]=d[k];}"
		+"var m=%s;if(m){p[m]=now;}"
		+"p.updatedAtMs=now;window.%s=p;})();"
	) % [GLOBAL_OBJECT, js_payload, js_marker, GLOBAL_OBJECT]
	JavaScriptBridge.eval(script, true)
