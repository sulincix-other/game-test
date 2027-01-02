extends RefCounted
## Coarse block-graph route helper for [RoutePlanner].
## Route over fully passable factor-x-factor blocks joined to both ends by
## short exact searches, or {} when the ends are close or blocks do not connect.

const COARSE_FACTOR: int = 4
const COARSE_MIN_DISTANCE: int = 64
const COARSE_NAVAL_EXPANSION_LIMIT: int = 512
const COARSE_LAND_EXPANSION_LIMIT: int = 128
const COARSE_LAND_FINE_FACTOR_LIMIT: int = 32
const COARSE_LEAD_EXPANSIONS: int = 128
const UNREACHABLE_PARTIAL_EXPANSIONS: int = 512


static func route(
	planner: Variant, start_cell: Vector2i, goal_cell: Vector2i,
	factor: int = COARSE_FACTOR
) -> Dictionary:
	if (
		maxi(absi(start_cell.x - goal_cell.x), absi(start_cell.y - goal_cell.y))
		< COARSE_MIN_DISTANCE
	):
		return {}
	var coarse: RoutePlanner = _coarse_for_factor(planner, factor)
	coarse.ensure_grid(
		int(planner._version),
		Rect2(
			planner._origin as Vector2,
			Vector2(float(planner._cols), float(planner._rows)) * float(planner._cell_size)
		),
		float(planner._cell_size) * float(factor), float(planner._inset)
	)
	# Snap to a passable block within one coarse ring only: this handles
	# endpoints hugging a tree/building edge while avoiding expensive lead-in/
	# out A* searches toward distant fully-clear blocks in obstacle-dense land.
	var first: Vector2i = coarse.nearest_passable_cell(
		Vector2i(start_cell.x / factor, start_cell.y / factor), 1
	)
	var last: Vector2i = coarse.nearest_passable_cell(
		Vector2i(goal_cell.x / factor, goal_cell.y / factor), 1
	)
	if first.x < 0 or last.x < 0:
		return {}
	# Bound coarse exploration: a narrow passage (e.g. a bridge) can leave the
	# coarse block graph disconnected; give up early and let exact A* resolve it.
	var coarse_limit: int = (
		COARSE_NAVAL_EXPANSION_LIMIT if planner._domain == &"naval"
		else (
			COARSE_LAND_EXPANSION_LIMIT if factor == COARSE_FACTOR
			else COARSE_LAND_FINE_FACTOR_LIMIT
		)
	)
	var middle: Dictionary = coarse._astar(
		first, last, last, mini(int(planner.max_expansions), coarse_limit)
	)
	if bool(middle["partial"]):
		return {}
	var blocks: Array[Vector2i] = middle["cells"] as Array[Vector2i]
	var entry: Vector2i = blocks[0] * factor + Vector2i.ONE
	var exit: Vector2i = blocks[blocks.size() - 1] * factor + Vector2i.ONE
	var lead_limit: int = mini(UNREACHABLE_PARTIAL_EXPANSIONS, COARSE_LEAD_EXPANSIONS)
	var lead_in: Dictionary = planner._astar(start_cell, entry, entry, lead_limit)
	var lead_in_expansions: int = int(planner.last_expansions)
	var lead_out: Dictionary = planner._astar(exit, goal_cell, goal_cell, lead_limit)
	planner.last_expansions = (
		int(planner.last_expansions) + lead_in_expansions + int(coarse.last_expansions)
	)
	if bool(lead_in["partial"]) or bool(lead_out["partial"]):
		return {}
	var cells: Array[Vector2i] = lead_in["cells"] as Array[Vector2i]
	for index: int in range(1, blocks.size() - 1):
		cells.append(blocks[index] * factor + Vector2i.ONE)
	cells.append_array(lead_out["cells"] as Array[Vector2i])
	return {"cells": cells, "partial": false}


static func _coarse_for_factor(planner: Variant, factor: int) -> RoutePlanner:
	var coarse: RoutePlanner = (
		planner._coarse as RoutePlanner if factor == COARSE_FACTOR
		else planner._coarse_alt as RoutePlanner
	)
	if coarse == null:
		coarse = RoutePlanner.new()
		if factor == COARSE_FACTOR:
			coarse.configure(
				float(planner._radius), planner._domain as StringName,
				Callable(planner, "_is_block_blocked")
			)
			planner._coarse = coarse
		else:
			coarse.configure(
				float(planner._radius), planner._domain as StringName,
				Callable(planner, "_is_block_blocked_alt")
			)
			planner._coarse_alt = coarse
		coarse._coarse_parent = planner as RoutePlanner
		coarse._coarse_factor = factor
		# Match the parent's greedy land heuristic so coarse block search stays
		# short and cheap on long obstacle-dense routes; naval keeps octile 1.4
		# for near-shortest ocean crossings.
		coarse.set_heuristic_weight(4.0 if planner._domain == &"land" else 1.4)
		coarse._trust_cells = true
	return coarse
