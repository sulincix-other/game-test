class_name ContentResource
extends BaseResource
## Shared base for gameplay content definitions: units, buildings, heroes,
## worker specializations, abilities and relics. Adds the soft content kind
## tag and enabled flag used by registries and UI providers.

## Content family used by providers (`unit`, `building`, `hero`, `ability`,
## `relic`, `specialization`, ...). Subclasses override [method get_content_kind].
@export var enabled: bool = true


func get_content_kind() -> StringName:
	return &"content"


## Optional model key; returns the `model_key` property when present.
func get_model_key() -> StringName:
	var value: Variant = get("model_key")
	return value as StringName if value is StringName else &""
