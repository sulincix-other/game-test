class_name LocalSkirmishState
extends RefCounted
## One-shot hand-off for a local single-player / AI-vs-AI lobby match.
##
## Mirrors the [MatchSetupState] pattern without mutating it: the local lobby
## resolves a full plan (roster, nations, map, options, AI profile and the
## spectator flag) and stores it here. [SkirmishMatch] consumes the plan once
## during setup; a rematch re-arms the exact same plan so the reload is stable.
## Legacy nation-select / Game Setup / CLI `--skirmish` flows keep using
## [MatchSetupState] untouched when no local plan is pending.

static var _pending_plan: Dictionary = {}


## Stores a deep copy of [param plan] for the next match scene load.
static func prepare(plan: Dictionary) -> void:
	if plan.is_empty():
		clear()
		return
	_pending_plan = plan.duplicate(true)


## True when a local lobby plan is waiting for the match scene.
static func has_pending() -> bool:
	return not _pending_plan.is_empty()


## Returns the pending plan and clears it. Empty when nothing was prepared.
static func consume() -> Dictionary:
	if _pending_plan.is_empty():
		return {}
	var plan: Dictionary = _pending_plan.duplicate(true)
	_pending_plan = {}
	return plan


## Drops any pending local plan (main-menu CLI launch, back navigation).
static func clear() -> void:
	_pending_plan = {}


## Copy of the pending plan without consuming it (tests/diagnostics).
static func peek() -> Dictionary:
	return _pending_plan.duplicate(true)
