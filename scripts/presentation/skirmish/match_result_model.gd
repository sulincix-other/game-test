class_name MatchResultModel
extends RefCounted
## Pure presentation model for the rich match result overlay. Maps the
## authoritative world result dictionary (winner, reason, score, elapsed) plus
## tracked presentation stats into display strings. No scene-tree access.

const OUTCOME_VICTORY: StringName = &"victory"
const OUTCOME_DEFEAT: StringName = &"defeat"
const OUTCOME_DRAW: StringName = &"draw"
const OUTCOME_SPECTATOR: StringName = &"spectator"

const REASON_TOWN_CENTER: StringName = &"town_center"
const REASON_TERRITORY_SCORE: StringName = &"territory_score"
const REASON_TIME_LIMIT: StringName = &"time_limit"
const REASON_SUDDEN_DEATH: StringName = &"sudden_death"
const REASON_ELIMINATION: StringName = &"elimination"
const REASON_RESIGN: StringName = &"resign"
const REASON_DISCONNECT: StringName = &"disconnect"
const REASON_DEFAULT: StringName = &"default"

const REASON_ALIASES: Dictionary = {
	&"town_center_destroyed": &"town_center",
	&"town_center": &"town_center",
	&"conquest": &"town_center",
	&"score_target": &"territory_score",
	&"territory_score": &"territory_score",
	&"time_limit": &"time_limit",
	&"sudden_death": &"sudden_death",
	&"elimination": &"elimination",
	&"resign": &"resign",
	&"forfeit": &"resign",
	&"surrender": &"resign",
	&"disconnect": &"disconnect",
}

const UNAVAILABLE: String = "—"
const RESULT_PROMPT_TEXT: String = "Enter — Rematch  ·  Esc — Menu"
const REMATCH_LABEL: String = "Rematch"
const MENU_LABEL: String = "Return to Menu"


## Canonical reason group for a raw world reason token.
static func canonical_reason(reason: Variant) -> StringName:
	var key: StringName = StringName(str(reason)) if reason != null else &""
	if REASON_ALIASES.has(key):
		return REASON_ALIASES[key] as StringName
	return REASON_DEFAULT


## Team-aware outcome from authoritative winner ids. A zero winner is a draw.
static func resolve_outcome(
	winner_player_id: int,
	local_player_id: int,
	winner_team_id: int = 0,
	local_team: int = 0
) -> StringName:
	if winner_player_id <= 0 and winner_team_id <= 0:
		return OUTCOME_DRAW
	if winner_player_id > 0 and winner_player_id == local_player_id:
		return OUTCOME_VICTORY
	if local_team > 0 and winner_team_id == local_team:
		return OUTCOME_VICTORY
	return OUTCOME_DEFEAT


static func title_for(outcome: StringName) -> String:
	match outcome:
		OUTCOME_VICTORY:
			return "VICTORY"
		OUTCOME_DEFEAT:
			return "DEFEAT"
	return "DRAW"


## AccessibilityPalette token ("win" / "loss" / "draw") for an outcome.
static func palette_outcome(outcome: StringName) -> StringName:
	match outcome:
		OUTCOME_VICTORY:
			return &"win"
		OUTCOME_DEFEAT:
			return &"loss"
	return &"draw"


## Human-readable reason line; outcome lets surrender/disconnect read correctly.
static func reason_text(reason: Variant, outcome: StringName = &"") -> String:
	match canonical_reason(reason):
		REASON_TOWN_CENTER:
			match outcome:
				OUTCOME_VICTORY:
					return "Enemy Town Center destroyed"
				OUTCOME_DEFEAT:
					return "Your Town Center was destroyed"
				OUTCOME_DRAW:
					return "Both Town Centers fell"
			return "Town Center destroyed"
		REASON_TERRITORY_SCORE:
			return "Territory score target reached"
		REASON_TIME_LIMIT:
			return "Time limit reached"
		REASON_SUDDEN_DEATH:
			return "Sudden death tiebreak"
		REASON_ELIMINATION:
			match outcome:
				OUTCOME_VICTORY:
					return "Enemy eliminated"
				OUTCOME_DEFEAT:
					return "Your forces were eliminated"
			return "Elimination"
		REASON_RESIGN:
			match outcome:
				OUTCOME_VICTORY:
					return "Opponent surrendered"
				OUTCOME_DEFEAT:
					return "You surrendered"
			return "Surrender"
		REASON_DISCONNECT:
			match outcome:
				OUTCOME_VICTORY:
					return "Opponent disconnected"
				OUTCOME_DEFEAT:
					return "You disconnected"
			return "Player disconnected"
	return "Match complete"


## One-line result summary used under the title.
static func message_for(
	outcome: StringName,
	reason: Variant,
	map_name: String = "Test Valley"
) -> String:
	var place: String = map_name.strip_edges()
	if place.is_empty():
		place = "the valley"
	match canonical_reason(reason):
		REASON_TOWN_CENTER:
			match outcome:
				OUTCOME_VICTORY:
					return "The enemy Town Center has fallen. %s is yours." % place
				OUTCOME_DEFEAT:
					return "Your Town Center has fallen. The enemy holds %s." % place
			return "Both settlements have fallen."
		REASON_TERRITORY_SCORE:
			match outcome:
				OUTCOME_VICTORY:
					return "You held the territory and reached the score target on %s." % place
				OUTCOME_DEFEAT:
					return "The enemy held the territory and reached the score target on %s." % place
			return "The match ended before a territory score target was reached."
		REASON_TIME_LIMIT:
			match outcome:
				OUTCOME_VICTORY:
					return "Time ran out with you ahead on territory score."
				OUTCOME_DEFEAT:
					return "Time ran out with the enemy ahead on territory score."
			return "Time ran out with the scores level."
		REASON_SUDDEN_DEATH:
			match outcome:
				OUTCOME_VICTORY:
					return "You broke the deadlock in sudden death."
				OUTCOME_DEFEAT:
					return "The enemy broke the deadlock in sudden death."
			return "Sudden death ended level."
		REASON_ELIMINATION:
			match outcome:
				OUTCOME_VICTORY:
					return "The enemy has been eliminated."
				OUTCOME_DEFEAT:
					return "Your forces have been eliminated."
			return "Both sides were eliminated."
		REASON_RESIGN:
			match outcome:
				OUTCOME_VICTORY:
					return "The enemy surrendered. %s is yours." % place
				OUTCOME_DEFEAT:
					return "You surrendered the match."
			return "The match ended by surrender."
		REASON_DISCONNECT:
			match outcome:
				OUTCOME_VICTORY:
					return "The enemy disconnected. %s is yours." % place
				OUTCOME_DEFEAT:
					return "You disconnected from the match."
			return "A player disconnected."
	match outcome:
		OUTCOME_VICTORY:
			return "The match is yours."
		OUTCOME_DEFEAT:
			return "The enemy won the match."
	return "The match ended in a draw."


## Winner line: "Winner: You (Team 1)" / "Winner: <name> (Team N)" / draw.
static func winner_text_for(snapshot: Dictionary, outcome: StringName) -> String:
	if outcome == OUTCOME_DRAW:
		return "Draw — no winner"
	var winner_team: int = int(snapshot.get("winner_team_id", 0))
	var local_team: int = int(snapshot.get("local_team", 0))
	var winner_name: String = str(snapshot.get("winner_name", "")).strip_edges()
	if winner_name.is_empty():
		if outcome == OUTCOME_VICTORY:
			winner_name = "You"
		elif winner_team > 0 and winner_team != local_team:
			winner_name = "Enemy"
		elif winner_team > 0:
			winner_name = "Team %d" % winner_team
		else:
			winner_name = "Player %d" % int(snapshot.get("winner_player_id", 0))
	var team_part: String = " (Team %d)" % winner_team if winner_team > 0 else ""
	return "Winner: %s%s" % [winner_name, team_part]


## Map / seed / nation / hero metadata line (empty when nothing is known).
static func meta_text_for(snapshot: Dictionary) -> String:
	var parts: Array[String] = []
	var map_name: String = str(snapshot.get("map_name", "")).strip_edges()
	if not map_name.is_empty():
		var seed_value: int = int(snapshot.get("seed", 0))
		parts.append("%s #%d" % [map_name, seed_value] if seed_value > 0 else map_name)
	var nation: String = str(snapshot.get("nation", "")).strip_edges()
	if not nation.is_empty():
		parts.append(nation)
	var hero: String = str(snapshot.get("hero", "")).strip_edges()
	if not hero.is_empty():
		parts.append("Hero: %s" % hero)
	return "  ·  ".join(parts)


static func format_resources_gathered(raw: Variant) -> String:
	if not (raw is Dictionary):
		return UNAVAILABLE
	var values: Dictionary = raw as Dictionary
	var has_any: bool = false
	for key: String in ["wood", "stone", "gold", "food"]:
		if values.has(key) or values.has(StringName(key)):
			has_any = true
			break
	if not has_any:
		return UNAVAILABLE
	return "Wood %d  ·  Stone %d  ·  Gold %d  ·  Food %d" % [
		int(values.get("wood", values.get(StringName("wood"), 0))),
		int(values.get("stone", values.get(StringName("stone"), 0))),
		int(values.get("gold", values.get(StringName("gold"), 0))),
		int(values.get("food", values.get(StringName("food"), 0))),
	]


static func _stat_row(key: String, label: String, value: String, available: bool = true) -> Dictionary:
	return {"key": key, "label": label, "value": value, "available": available}


static func _optional_count(stats: Dictionary, key: String) -> Dictionary:
	if not stats.has(key):
		return {"text": UNAVAILABLE, "available": false}
	var raw: Variant = stats.get(key)
	if raw == null or bool(raw is bool) or not (raw is int or raw is float):
		return {"text": UNAVAILABLE, "available": false}
	return {"text": str(maxi(int(raw), 0)), "available": true}


## Builds the ordered stat table rows. Unknown/unavailable values render "—".
static func build_stats(snapshot: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var elapsed: float = maxf(float(snapshot.get("elapsed_seconds", 0.0)), 0.0)
	rows.append(_stat_row("duration", "Duration", TerritoryHudModel.format_clock(elapsed)))
	var score_line: String = str(snapshot.get("_score_line", "")).strip_edges()
	if score_line.is_empty():
		score_line = UNAVAILABLE
	rows.append(_stat_row("territory_score", "Territory score", score_line, score_line != UNAVAILABLE))
	var sites_row: Dictionary = _sites_held_row(snapshot)
	rows.append(_stat_row("sites_held", "Sites held", str(sites_row["text"]), bool(sites_row["available"])))
	var raw_stats: Variant = snapshot.get("tracked_stats", {})
	var stats: Dictionary = raw_stats as Dictionary if raw_stats is Dictionary else {}
	var resources_text: String = format_resources_gathered(stats.get("resources_gathered"))
	rows.append(_stat_row(
		"resources_gathered", "Resources gathered", resources_text, resources_text != UNAVAILABLE
	))
	for entry: Array in [
		["units_trained", "Units trained"], ["units_lost", "Units lost"],
		["buildings_built", "Buildings built"], ["buildings_lost", "Buildings lost"],
		["heroes_recalled", "Heroes recalled"],
	]:
		var count: Dictionary = _optional_count(stats, str(entry[0]))
		rows.append(_stat_row(str(entry[0]), str(entry[1]), str(count["text"]), bool(count["available"])))
	return rows


static func _sites_held_row(snapshot: Dictionary) -> Dictionary:
	if not snapshot.has("sites"):
		return {"text": UNAVAILABLE, "available": false}
	var raw_sites: Variant = snapshot.get("sites")
	if not (raw_sites is Array):
		return {"text": UNAVAILABLE, "available": false}
	var sites: Array = raw_sites as Array
	if sites.is_empty():
		return {"text": UNAVAILABLE, "available": false}
	var local_team: int = int(snapshot.get("local_team", 0))
	var local_held: int = 0
	for raw_site: Variant in sites:
		if raw_site is Dictionary and local_team > 0 and int((raw_site as Dictionary).get("owner_team", 0)) == local_team:
			local_held += 1
	return {"text": "%d / %d" % [local_held, sites.size()], "available": sites.size() > 0}


static func _ordered_teams(snapshot: Dictionary) -> Array[int]:
	var teams: Array[int] = []
	var raw_teams: Variant = snapshot.get("teams", [])
	if raw_teams is Array:
		for value: Variant in raw_teams as Array:
			var id: int = int(value)
			if id > 0 and not teams.has(id):
				teams.append(id)
	var raw_scores: Variant = snapshot.get("team_scores", {})
	if raw_scores is Dictionary:
		for key: Variant in (raw_scores as Dictionary).keys():
			var id: int = int(key)
			if id > 0 and not teams.has(id):
				teams.append(id)
	teams.sort()
	var local_team: int = int(snapshot.get("local_team", 0))
	if local_team > 0 and teams.has(local_team):
		teams.erase(local_team)
		teams.push_front(local_team)
	return teams


static func _score_line_and_rows(snapshot: Dictionary, teams: Array[int], labels: Dictionary) -> Dictionary:
	var raw_scores: Variant = snapshot.get("team_scores", {})
	var scores: Dictionary = raw_scores as Dictionary if raw_scores is Dictionary else {}
	var rows: Array[Dictionary] = []
	var parts: Array[String] = []
	for team_id: int in teams:
		var score: float = float(scores.get(team_id, scores.get(str(team_id), 0.0)))
		score = maxf(score, 0.0)
		var label: String = String(labels.get(team_id, "Team %d" % team_id))
		var text: String = str(int(floor(score + 0.0001)))
		rows.append({"team_id": team_id, "label": label, "score": score, "score_text": text})
		parts.append("%s %s" % [label, text])
	return {"rows": rows, "line": "  ·  ".join(parts)}


## Builds the complete rich result overlay view from an authoritative snapshot.
static func build_view(snapshot: Dictionary) -> Dictionary:
	var winner_player_id: int = int(snapshot.get("winner_player_id", 0))
	var winner_team_id: int = int(snapshot.get("winner_team_id", 0))
	var local_player_id: int = int(snapshot.get("local_player_id", 1))
	var local_team: int = int(snapshot.get("local_team", 0))
	var reason: Variant = snapshot.get("reason", &"")
	var spectator: bool = bool(snapshot.get("spectator", false))
	var outcome: StringName = (
		OUTCOME_SPECTATOR if spectator
		else resolve_outcome(winner_player_id, local_player_id, winner_team_id, local_team)
	)
	var map_name: String = str(snapshot.get("map_name", "Test Valley")).strip_edges()
	if map_name.is_empty():
		map_name = "Test Valley"
	var elapsed: float = maxf(float(snapshot.get("elapsed_seconds", 0.0)), 0.0)
	var teams: Array[int] = _ordered_teams(snapshot)
	var labels: Dictionary = TerritoryHudModel.build_team_labels(teams, local_team)
	var score_data: Dictionary = _score_line_and_rows(snapshot, teams, labels)
	var enriched: Dictionary = snapshot.duplicate(true)
	enriched["_score_line"] = str(score_data["line"])
	enriched["map_name"] = map_name
	var stats: Array[Dictionary] = build_stats(enriched)
	var title: String = title_for(outcome)
	var reason_line: String = reason_text(reason, outcome)
	var message: String = message_for(outcome, reason, map_name)
	var palette: StringName = palette_outcome(outcome)
	if spectator:
		var winner_name: String = str(snapshot.get("winner_name", "")).strip_edges()
		if winner_player_id > 0 or winner_team_id > 0:
			title = "%s WINS" % (winner_name if not winner_name.is_empty() else "AI %d" % winner_player_id)
			var winner_label: String = winner_name if not winner_name.is_empty() else "AI %d" % winner_player_id
			message = "AI vs AI match complete — %s wins %s." % [winner_label, map_name]
			palette = &"win"
		else:
			title = "DRAW"
			message = "The AI vs AI match ended in a draw on %s." % map_name
			palette = &"draw"
		reason_line = reason_text(reason, &"")
	return {
		"visible": true,
		"outcome": outcome,
		"palette_outcome": palette,
		"title": title,
		"reason_key": canonical_reason(reason),
		"reason": reason,
		"reason_text": reason_line,
		"message": message,
		"winner_text": winner_text_for(enriched, outcome),
		"meta_text": meta_text_for(enriched),
		"stats": stats,
		"team_scores": score_data["rows"],
		"score_line": score_data["line"],
		"duration_text": TerritoryHudModel.format_clock(elapsed),
		"elapsed_seconds": elapsed,
		"map_name": map_name,
		"seed": int(snapshot.get("seed", 0)),
		"prompt_text": RESULT_PROMPT_TEXT,
		"rematch_label": REMATCH_LABEL,
		"menu_label": MENU_LABEL,
	}


## Flat {stat_key: value_text} map for callers/tests.
static func stats_to_map(rows: Array[Dictionary]) -> Dictionary:
	var result: Dictionary = {}
	for row: Dictionary in rows:
		result[str(row.get("key", ""))] = str(row.get("value", ""))
	return result
