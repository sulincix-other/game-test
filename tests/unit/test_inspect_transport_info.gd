extends "res://tests/framework/test_case.gd"
## Unit tests for accurate transport inspect text (unarmed non-siege transport,
## cargo progression 5 → 8 → 12) and updated formation/order guide wording.


func test_transport_inspect_page_is_accurate_and_unarmed() -> void:
	var page: Dictionary = InspectContentBuilder.build({"kind": &"unit", "id": &"unit.transport_ship"})
	assert_true(bool(page.get("ok", false)), "transport inspect page builds")
	var text: String = InspectContentBuilder.flatten_page_text(page)
	assert_true(text.contains("Unarmed non-siege troop transport"), "summary describes unarmed non-siege transport")
	assert_true(text.contains("5 → 8 → 12"), "cargo capacity progression 5 → 8 → 12 shown")
	assert_true(text.contains("Unarmed"), "attack row says Unarmed")
	assert_true(text.contains("Non-siege"), "siege row says Non-siege")
	assert_false(text.contains("Warship that fights"), "transport no longer described as a warship")
	assert_false(text.contains("Attack damage"), "no misleading attack damage row for unarmed transport")
	assert_false(text.contains("Attack range"), "no misleading attack range row for unarmed transport")
	assert_true(text.contains("Cargo & embark"), "cargo & embark row present")
	assert_true(text.contains("Reinforced Transports") or text.contains("Armored Transports"), "upgrade names listed")
	assert_false(text.contains("lands itself"), "empty transport landing wording is accurate")
	assert_true(text.contains("empty transport stays afloat"), "empty transport cannot unload")
	assert_true(text.contains("saved health"), "landing preserves passenger health")


func test_guide_wording_describes_formation_controls_and_orders() -> void:
	var page: Dictionary = InspectContentBuilder.build({"kind": &"unit", "id": &"unit.militia"})
	var text: String = InspectContentBuilder.flatten_page_text(page)
	assert_false(text.contains("No formation toggle is exposed"), "outdated no-toggle wording removed")
	assert_true(text.contains("Orders tab"), "formation controls point at HUD Orders tab")
	assert_true(text.contains("Line, Column, Wedge and Loose"), "all four command formations named")
	assert_true(text.contains("Attack-move"), "unit orders include attack-move")
	assert_true(text.contains("Patrol"), "unit orders include patrol")
	assert_true(text.contains("queue orders"), "unit orders explain Shift queueing")
	var transport_guide: String = InspectContentBuilder.flatten_page_text(
		InspectContentBuilder.build({"kind": &"unit", "id": &"unit.transport_ship"})
	)
	assert_true(transport_guide.contains("Patrol"), "transport orders mention patrol/queue")
	assert_true(transport_guide.contains("cannot attack"), "transport orders keep unarmed note")
