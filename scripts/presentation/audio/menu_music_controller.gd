class_name MenuMusicController
extends Node
## Drop-in host for the main-menu theme (sampled CC0 OGG loop with synthesized fallback).
##
## Add one as a child of any menu scene (main menu, nation select, server
## browser) and it creates a [MusicDirector], starts the looping menu theme on
## the `Music` bus and advances it while in the tree. Detaching/freeing the
## menu frees every player (no leaked voices). Headless-safe and presentation
## only: menus never depend on it for navigation logic.
##
## Wiring (3 lines, inside the menu's `_ready()`):
##     var menu_music := MenuMusicController.new()
##     menu_music.name = "MenuMusicController"
##     add_child(menu_music)

const NODE_NAME: StringName = &"MenuMusicController"

var _director: MusicDirector = null


func _ready() -> void:
	_ensure_director()
	_director.set_auto_process(true)
	if _director.get_mode() != MusicDirector.Mode.MENU:
		_director.start_menu_music()


func _exit_tree() -> void:
	_stop_director()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_stop_director()


## Child [MusicDirector] owned by this controller (null before _ready).
func get_music_director() -> MusicDirector:
	return _director


## True while the menu theme loop is active.
func is_playing_menu_music() -> bool:
	return _director != null and is_instance_valid(_director) and _director.get_mode() == MusicDirector.Mode.MENU


## Stops the menu theme immediately (keeps the director node for reuse).
func stop_menu_music() -> void:
	if _director != null and is_instance_valid(_director):
		_director.detach()


func _ensure_director() -> void:
	if _director != null and is_instance_valid(_director):
		if _director.get_parent() == null:
			add_child(_director)
		return
	_director = MusicDirector.new()
	_director.name = "MusicDirector"
	add_child(_director)


func _stop_director() -> void:
	if _director != null and is_instance_valid(_director):
		_director.set_auto_process(false)
		_director.detach()
