extends "res://tests/framework/test_case.gd"
## Headless unit tests for FogGrid (pure per-viewer XZ fog-of-war grid).

const BOUNDS_20: Rect2 = Rect2(0.0, 0.0, 20.0, 20.0)


func _make_grid(start_explored: bool = false) -> FogGrid:
	var grid := FogGrid.new()
	grid.configure(BOUNDS_20, 2.0, start_explored)
	return grid


func test_configure_dimensions_and_initial_state() -> void:
	var grid: FogGrid = _make_grid()
	assert_eq(grid.get_cols(), 10, "20m / 2m = 10 cols")
	assert_eq(grid.get_rows(), 10, "20m / 2m = 10 rows")
	assert_eq(grid.get_cell_size(), 2.0)
	assert_eq(grid.get_bounds(), BOUNDS_20)
	assert_eq(grid.get_states().size(), 100)
	assert_eq(grid.get_visible_cell_count(), 0)
	assert_eq(grid.get_explored_cell_count(), 0)
	assert_greater(float(grid.get_revision()), 0.0, "configure bumps revision")
	for cz: int in range(10):
		for cx: int in range(10):
			assert_eq(grid.get_cell_state(cx, cz), FogGrid.STATE_UNEXPLORED)
	# Start-explored marks everything EXPLORED without marking anything VISIBLE.
	var explored: FogGrid = _make_grid(true)
	assert_eq(explored.get_visible_cell_count(), 0)
	assert_eq(explored.get_explored_cell_count(), 100)
	assert_eq(explored.get_cell_state(4, 4), FogGrid.STATE_EXPLORED)
	assert_true(explored.is_explored_at(Vector3(10, 0, 10)))
	assert_false(explored.is_visible_at(Vector3(10, 0, 10)))


func test_deterministic_floor_cell_math_and_bounds() -> void:
	var grid: FogGrid = _make_grid()
	grid.begin_visibility_pass()
	grid.reveal_circle(Vector3(0.5, 0.0, 0.5), 0.6)
	assert_true(grid.commit_visibility_pass(), "first commit changes state")
	assert_eq(grid.get_cell_state(0, 0), FogGrid.STATE_VISIBLE, "origin cell visible")
	assert_eq(grid.get_cell_state(1, 0), FogGrid.STATE_UNEXPLORED, "neighbour hidden")
	# Half-open bounds: position at the far corner belongs to the last cell.
	grid.begin_visibility_pass()
	grid.reveal_circle(Vector3(19.9, 0.0, 19.9), 0.5)
	grid.commit_visibility_pass()
	assert_eq(grid.get_cell_state(9, 9), FogGrid.STATE_VISIBLE, "far corner maps to last cell")
	# Floor boundary: x = 4.0 belongs to cell 2, x = 3.999 to cell 1.
	grid.begin_visibility_pass()
	grid.reveal_circle(Vector3(4.0, 5.0, 6.0), 0.01)
	grid.commit_visibility_pass()
	assert_eq(grid.get_cell_state(2, 3), FogGrid.STATE_VISIBLE, "x=4,z=6 floors into cell (2,3)")
	assert_eq(grid.get_state_at(Vector3(4.0, 0.0, 6.0)), FogGrid.STATE_VISIBLE)
	# Outside bounds and non-finite positions report UNEXPLORED.
	assert_eq(grid.get_state_at(Vector3(-0.01, 0.0, 1.0)), FogGrid.STATE_UNEXPLORED)
	assert_eq(grid.get_state_at(Vector3(20.0, 0.0, 1.0)), FogGrid.STATE_UNEXPLORED)
	assert_eq(grid.get_state_at(Vector3(1.0, 0.0, 20.0)), FogGrid.STATE_UNEXPLORED)
	assert_eq(grid.get_state_at(Vector3(NAN, 0.0, 1.0)), FogGrid.STATE_UNEXPLORED)
	assert_eq(grid.get_cell_state(-1, 0), FogGrid.STATE_UNEXPLORED)
	assert_eq(grid.get_cell_state(10, 0), FogGrid.STATE_UNEXPLORED)
	assert_eq(grid.get_cell_state(0, 10), FogGrid.STATE_UNEXPLORED)
	assert_false(grid.is_explored_at(Vector3(INF, 0.0, 0.0)))


func test_reveal_circle_marks_expected_cells() -> void:
	var grid: FogGrid = _make_grid()
	grid.begin_visibility_pass()
	grid.reveal_circle(Vector3(10.0, 0.0, 10.0), 3.0)
	assert_true(grid.commit_visibility_pass())
	# Cell (5,5) = [10,12)x[10,12): contains circle centre -> visible.
	assert_true(grid.is_visible_at(Vector3(11.0, 0.0, 11.0)))
	# Cell (4,5) = [8,10): touches radius along the edge -> visible (distance 0 to rect).
	assert_eq(grid.get_cell_state(4, 5), FogGrid.STATE_VISIBLE)
	# Cell (3,5) = [6,8): nearest point x=8 is 2m from centre -> visible.
	assert_eq(grid.get_cell_state(3, 5), FogGrid.STATE_VISIBLE)
	# Cell (2,5) = [4,6): nearest point x=6 is 4m away -> not revealed.
	assert_eq(grid.get_cell_state(2, 5), FogGrid.STATE_UNEXPLORED)
	# Diagonal cell (3,3) = [6,8)x[6,8): nearest corner (8,8) is 2.83m -> visible.
	assert_eq(grid.get_cell_state(3, 3), FogGrid.STATE_VISIBLE)
	# Diagonal cell (2,2): nearest corner (6,6) is 5.66m -> hidden.
	assert_eq(grid.get_cell_state(2, 2), FogGrid.STATE_UNEXPLORED)
	assert_greater(float(grid.get_visible_cell_count()), 0.0)
	assert_eq(grid.get_explored_cell_count(), grid.get_visible_cell_count())
	# Invalid radius / centre are ignored.
	var before: int = grid.get_visible_cell_count()
	grid.begin_visibility_pass()
	grid.reveal_circle(Vector3(10.0, 0.0, 10.0), 0.0)
	grid.reveal_circle(Vector3(10.0, 0.0, 10.0), -2.0)
	grid.reveal_circle(Vector3(10.0, 0.0, 10.0), NAN)
	grid.reveal_circle(Vector3(NAN, 0.0, 10.0), 5.0)
	assert_eq(grid.get_visible_cell_count(), before, "invalid reveals do not mark")
	grid.reveal_circle(Vector3(1.0, 0.0, 1.0), 50.0)
	grid.commit_visibility_pass()
	assert_eq(grid.get_visible_cell_count(), 100, "huge radius clamped to whole grid")


func test_commit_transitions_visible_to_explored_and_revision() -> void:
	var grid: FogGrid = _make_grid()
	grid.begin_visibility_pass()
	grid.reveal_circle(Vector3(10.0, 0.0, 10.0), 3.0)
	assert_true(grid.commit_visibility_pass(), "first reveal commits")
	var rev_after_reveal: int = grid.get_revision()
	assert_false(grid.commit_visibility_pass(), "committing unchanged mask is a no-op")
	assert_eq(grid.get_revision(), rev_after_reveal, "revision stable without changes")
	# Same reveal again -> no state change, revision unchanged.
	grid.begin_visibility_pass()
	grid.reveal_circle(Vector3(10.0, 0.0, 10.0), 3.0)
	assert_false(grid.commit_visibility_pass(), "identical second pass changes nothing")
	assert_eq(grid.get_revision(), rev_after_reveal)
	# Move the source away: previous visible cells fall back to EXPLORED.
	grid.begin_visibility_pass()
	grid.reveal_circle(Vector3(2.0, 0.0, 2.0), 2.0)
	assert_true(grid.commit_visibility_pass(), "moved source changes state")
	assert_greater(float(grid.get_revision()), float(rev_after_reveal), "revision bumped")
	assert_eq(grid.get_state_at(Vector3(11.0, 0.0, 11.0)), FogGrid.STATE_EXPLORED, "left area dims to explored")
	assert_false(grid.is_visible_at(Vector3(11.0, 0.0, 11.0)))
	assert_true(grid.is_explored_at(Vector3(11.0, 0.0, 11.0)))
	assert_eq(grid.get_state_at(Vector3(2.0, 0.0, 2.0)), FogGrid.STATE_VISIBLE, "new area visible")
	# Radius 2 at (2,2) covers cells (0..2, 0..2) minus the far diagonal (2,2).
	assert_eq(grid.get_visible_cell_count(), 8, "3x3 block minus far diagonal corner")
	assert_eq(grid.get_explored_cell_count(), grid.get_visible_cell_count() + 16, "previous cells stay explored")


func test_reveal_all_explored_and_defensive_copies() -> void:
	var grid: FogGrid = _make_grid()
	grid.begin_visibility_pass()
	grid.reveal_circle(Vector3(10.0, 0.0, 10.0), 2.0)
	grid.commit_visibility_pass()
	var visible_before: int = grid.get_visible_cell_count()
	var rev_before: int = grid.get_revision()
	grid.reveal_all_explored()
	assert_eq(grid.get_visible_cell_count(), visible_before, "visible cells stay visible")
	assert_eq(grid.get_explored_cell_count(), 100, "every cell discovered")
	assert_eq(grid.get_state_at(Vector3(1.0, 0.0, 1.0)), FogGrid.STATE_EXPLORED)
	assert_greater(float(grid.get_revision()), float(rev_before), "revision bumped")
	var rev_after: int = grid.get_revision()
	grid.reveal_all_explored()
	assert_eq(grid.get_revision(), rev_after, "no change -> no revision bump")
	# get_states returns a copy that cannot corrupt the grid.
	var copy: PackedByteArray = grid.get_states()
	copy[0] = FogGrid.STATE_UNEXPLORED
	assert_true(grid.is_explored_at(Vector3(1.0, 0.0, 1.0)), "internal states untouched by copy")


func test_invalid_bounds_yield_empty_grid() -> void:
	var grid := FogGrid.new()
	grid.configure(Rect2(), 2.0)
	assert_eq(grid.get_cols(), 0)
	assert_eq(grid.get_rows(), 0)
	assert_eq(grid.get_state_at(Vector3.ZERO), FogGrid.STATE_UNEXPLORED)
	assert_false(grid.is_explored_at(Vector3.ZERO))
	grid.begin_visibility_pass()
	grid.reveal_circle(Vector3.ZERO, 5.0)
	assert_false(grid.commit_visibility_pass(), "empty grid never changes")
	grid.reveal_all_explored()
	assert_eq(grid.get_visible_cell_count(), 0)
	assert_eq(grid.get_explored_cell_count(), 0)
	# Invalid cell size falls back to the 2.0 default; negative bounds rejected.
	var negative := FogGrid.new()
	negative.configure(Rect2(0.0, 0.0, -10.0, 4.0), -1.0)
	assert_eq(negative.get_cols(), 0)
	var fallback := FogGrid.new()
	fallback.configure(Rect2(-10.0, -6.0, 20.0, 12.0), 0.0)
	assert_eq(fallback.get_cell_size(), FogGrid.DEFAULT_CELL_SIZE)
	assert_eq(fallback.get_cols(), 10)
	assert_eq(fallback.get_rows(), 6)
	assert_true(fallback.is_configured())
