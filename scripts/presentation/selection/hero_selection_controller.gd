class_name HeroSelectionController
extends Node
## Tracks the single locally selected hero and keeps its highlight in sync.
##
## Selection is a client-side presentation concern. This controller only toggles
## the hero's visual selection flag and reacts to authoritative events (death,
## removal from the tree); it never changes gameplay state.

signal selection_changed(selected_hero: HeroEntity)

var _selected_hero: HeroEntity = null
var _selected_state: HeroState = null
var _died_callable: Callable = Callable()
var _tree_exited_callable: Callable = Callable()


## Selects `hero`, deselecting any previous hero. Null or freed heroes clear the selection.
func select_hero(hero: HeroEntity) -> void:
	if hero == null or not is_instance_valid(hero):
		clear_selection()
		return
	if hero == _selected_hero:
		hero.set_selected(true)
		return
	var previous: HeroEntity = _selected_hero
	_disconnect_current()
	if previous != null and is_instance_valid(previous):
		previous.set_selected(false)

	_selected_hero = hero
	hero.set_selected(true)

	var state: HeroState = hero.get_hero_state()
	_selected_state = state
	if state != null and is_instance_valid(state):
		_died_callable = Callable(self, "_on_selected_hero_died")
		if not state.died.is_connected(_died_callable):
			state.died.connect(_died_callable)
	_tree_exited_callable = Callable(self, "_on_selected_hero_tree_exited")
	if not hero.tree_exited.is_connected(_tree_exited_callable):
		hero.tree_exited.connect(_tree_exited_callable)

	selection_changed.emit(hero)


## Clears the current selection, restoring its visual state. No-op when nothing is selected.
func clear_selection() -> void:
	if _selected_hero == null:
		_disconnect_current()
		return
	var previous: HeroEntity = _selected_hero
	_disconnect_current()
	_selected_hero = null
	if is_instance_valid(previous):
		previous.set_selected(false)
	selection_changed.emit(null)


## Returns the currently selected hero, or null if none is selected or it was freed.
func get_selected_hero() -> HeroEntity:
	if _selected_hero == null:
		return null
	if not is_instance_valid(_selected_hero):
		_selected_hero = null
		_selected_state = null
		_died_callable = Callable()
		_tree_exited_callable = Callable()
		return null
	return _selected_hero


func _disconnect_current() -> void:
	if _selected_state != null and is_instance_valid(_selected_state) and _died_callable.is_valid():
		if _selected_state.died.is_connected(_died_callable):
			_selected_state.died.disconnect(_died_callable)
	if _selected_hero != null and is_instance_valid(_selected_hero) and _tree_exited_callable.is_valid():
		if _selected_hero.tree_exited.is_connected(_tree_exited_callable):
			_selected_hero.tree_exited.disconnect(_tree_exited_callable)
	_selected_state = null
	_died_callable = Callable()
	_tree_exited_callable = Callable()


func _on_selected_hero_died() -> void:
	clear_selection()


func _on_selected_hero_tree_exited() -> void:
	# The hero is leaving the scene tree (freed or removed); drop references
	# without calling back into it.
	if _selected_hero == null:
		return
	_selected_hero = null
	_selected_state = null
	_died_callable = Callable()
	_tree_exited_callable = Callable()
	selection_changed.emit(null)
