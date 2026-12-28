class_name TouchCommandController
extends Node
## Shared contract for world input controllers driven by [SkirmishTouchControls].
##
## Both the local [SkirmishInputController] and the networked
## [NetworkMatchInput] extend this base so the touch gesture layer can query
## command availability, drop an in-progress pointer press and route a
## contextual (long-press / two-finger tap) command through the owner's
## existing input path. Subclasses override every method.

## True while world commands are currently accepted (live match, not paused,
## not blocked by a menu/HUD modal and transport connected).
func are_commands_enabled() -> bool:
	return false


## Drops an in-progress primary-pointer press / box-select / drag without
## issuing a selection or order. Called when a second finger turns the primary
## touch into a multi-touch gesture or after a long-press command fires.
func cancel_pointer_press() -> void:
	pass


## Routes a screen-space contextual command (same semantics as right-click).
func handle_command(_screen_position: Vector2, _queued: bool = false) -> void:
	pass


## Local player/seat id for ownership queries (0 when not configured).
func get_local_owner_id() -> int:
	return 0
