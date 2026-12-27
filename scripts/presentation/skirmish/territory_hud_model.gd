class_name TerritoryHudModel
extends RefCounted
## Pure presentation model for the in-match territory HUD widget and minimap
## objective markers. Reads a plain snapshot dictionary (collected from the
## world via duck-typed getters) and returns deterministic view data with no
## scene-tree or rendering dependencies.

const NEUTRAL_TEAM: int = 0

## Collects a defensive snapshot of the world's territory state. Worlds without
## territory APIs (or with territory disabled) return {"enabled": false}.
static func collect_snapshot(world: Object, local_player_id: int) -> Dictionary:
	if world == null or not is_instance_valid(world):
		return {"enabled": false}
	var enabled: bool = false
	if world.has_method("is_territory_enabled"):
		enabled = bool(world.call("is_territory_enabled"))
	elif world.has_method("get_territory_options"):
		var raw_options: Variant = world.call("get_territory_options")
		if raw_options is Dictionary:
			enabled = bool((raw_options as Dictionary).get("territory_enabled", false))
	if not enabled:
		return {"enabled": false}
	var options: Dictionary = {}
	if world.has_method("get_territory_options"):
		var raw_opts: Variant = world.call("get_territory_options")
		if raw_opts is Dictionary:
			options = raw_opts as Dictionary
	var elapsed: float = 0.0
	if world.has_method("get_match_elapsed_seconds"):
		elapsed = maxf(float(world.call("get_match_elapsed_seconds")), 0.0)
	var limit: float = maxf(float(options.get("match_time_limit_seconds", 0.0)), 0.0)
	var remaining: float = maxf(limit - elapsed, 0.0)
	if world.has_method("get_match_time_remaining"):
		remaining = maxf(float(world.call("get_match_time_remaining")), 0.0)
	var sudden_death: bool = false
	if world.has_method("is_sudden_death"):
		sudden_death = bool(world.call("is_sudden_death"))
	var active_ids: Array[int] = []
	if world.has_method("get_active_player_ids"):
		var raw_ids: Variant = world.call("get_active_player_ids")
		if raw_ids is Array:
			for value: Variant in raw_ids as Array:
				active_ids.append(int(value))
	active_ids.sort()
	var teams: Array[int] = []
	var team_labels: Dictionary = {}
	var local_team: int = 0
	for player_id: int in active_ids:
		var team_id: int = player_id
		if world.has_method("get_player_team"):
			team_id = int(world.call("get_player_team", player_id))
		if team_id <= 0:
			continue
		if not teams.has(team_id):
			teams.append(team_id)
		if player_id == local_player_id:
			local_team = team_id
	teams.sort()
	var team_scores: Dictionary = {}
	var raw_result: Variant = world.call("get_match_result") if world.has_method("get_match_result") else null
	if raw_result is Dictionary:
		var raw_scores: Variant = (raw_result as Dictionary).get("team_scores", {})
		if raw_scores is Dictionary:
			for key: Variant in (raw_scores as Dictionary).keys():
				team_scores[int(key)] = float((raw_scores as Dictionary)[key])
	if world.has_method("get_team_score"):
		for team_id: int in teams:
			team_scores[team_id] = float(world.call("get_team_score", team_id))
	var sites: Array[Dictionary] = []
	if world.has_method("get_capture_sites"):
		var raw_sites: Variant = world.call("get_capture_sites")
		if raw_sites is Array:
			for raw_site: Variant in raw_sites as Array:
				if raw_site is Dictionary:
					sites.append(snapshot_site(raw_site as Dictionary))
	return {
		"enabled": true,
		"elapsed_seconds": elapsed,
		"time_remaining": remaining,
		"time_limit_seconds": limit,
		"sudden_death": sudden_death,
		"score_target": float(options.get("score_target", 0.0)),
		"local_team": local_team,
		"teams": teams,
		"team_labels": team_labels,
		"team_scores": team_scores,
		"sites": sites,
	}


## Normalizes one world capture-site snapshot into the model's flat shape.
static func snapshot_site(site: Dictionary) -> Dictionary:
	var definition: Variant = site.get("definition")
	var display_name: String = ""
	if definition != null and is_instance_valid(definition):
		display_name = str(definition.get("display_name"))
	if display_name.strip_edges().is_empty():
		display_name = _humanize_site_id(str(site.get("site_id", "")))
	var score_per_second: float = 0.0
	var income: Dictionary = {"wood": 0, "gold": 0, "food": 0}
	var income_interval: float = 0.0
	if definition != null and is_instance_valid(definition):
		score_per_second = maxf(float(definition.get("score_per_second")), 0.0)
		income = {
			"wood": maxi(int(definition.get("wood_per_interval")), 0),
			"gold": maxi(int(definition.get("gold_per_interval")), 0),
			"food": maxi(int(definition.get("food_per_interval")), 0),
		}
		income_interval = maxf(float(definition.get("income_interval")), 0.0)
	return {
		"site_id": StringName(str(site.get("site_id", ""))),
		"display_name": display_name,
		"owner_team": int(site.get("owner_team", 0)),
		"capturing_team": int(site.get("capturing_team", 0)),
		"progress": clampf(float(site.get("progress", 0.0)), 0.0, 1.0),
		"contested": bool(site.get("contested", false)),
		"score_per_second": score_per_second,
		"income": income,
		"income_interval": income_interval,
	}


static func _humanize_site_id(raw_id: String) -> String:
	var tail: String = raw_id.get_slice(".", raw_id.get_slice_count(".") - 1)
	tail = tail.replace("_", " ").strip_edges()
	if tail.is_empty():
		return "Site"
	return tail.capitalize()


## Builds the complete HUD view from a snapshot (see collect_snapshot).
static func build_view(snapshot: Dictionary) -> Dictionary:
	if not bool(snapshot.get("enabled", false)):
		return _hidden_view()
	var elapsed: float = maxf(float(snapshot.get("elapsed_seconds", 0.0)), 0.0)
	var remaining: float = maxf(float(snapshot.get("time_remaining", 0.0)), 0.0)
	var sudden_death: bool = bool(snapshot.get("sudden_death", false))
	var local_team: int = int(snapshot.get("local_team", 0))
	var team_scores: Dictionary = snapshot.get("team_scores", {}) as Dictionary
	var teams: Array[int] = _ordered_teams(snapshot)
	var labels: Dictionary = build_team_labels(teams, local_team)
	var score_rows: Array[Dictionary] = []
	var score_parts: Array[String] = []
	for team_id: int in teams:
		var score: float = maxf(float(_lookup(team_scores, team_id, 0.0)), 0.0)
		var label: String = String(labels.get(team_id, "Team %d" % team_id))
		var score_text: String = str(int(floor(score + 0.0001)))
		score_rows.append({
			"team_id": team_id,
			"label": label,
			"score": score,
			"score_text": score_text,
			"is_local": team_id == local_team,
		})
		score_parts.append("%s %s" % [label, score_text])
	if score_rows.size() > 0:
		var top_score: float = 0.0
		for row: Dictionary in score_rows:
			top_score = maxf(top_score, float(row.get("score", 0.0)))
		var leaders: int = 0
		for row: Dictionary in score_rows:
			if absf(float(row.get("score", 0.0)) - top_score) <= 0.0001 and top_score > 0.0001:
				leaders += 1
		for row: Dictionary in score_rows:
			row["is_leader"] = (
				leaders == 1
				and absf(float(row.get("score", 0.0)) - top_score) <= 0.0001
				and top_score > 0.0001
			)
	var raw_sites: Array = snapshot.get("sites", []) as Array
	var site_rows: Array[Dictionary] = []
	var local_sites: int = 0
	var enemy_sites: int = 0
	for index: int in range(raw_sites.size()):
		var raw: Variant = raw_sites[index]
		if not (raw is Dictionary):
			continue
		var row: Dictionary = _build_site_row(raw as Dictionary, index, local_team, labels)
		if int(row.get("owner_team", 0)) == local_team and local_team > 0:
			local_sites += 1
		elif int(row.get("owner_team", 0)) > 0:
			enemy_sites += 1
		site_rows.append(row)
	var target: float = maxf(float(snapshot.get("score_target", 0.0)), 0.0)
	return {
		"visible": true,
		"enabled": true,
		"elapsed_seconds": elapsed,
		"remaining_seconds": remaining,
		"elapsed_text": format_clock(elapsed),
		"remaining_text": format_clock(remaining),
		"clock_primary_text": "SUDDEN DEATH" if sudden_death else format_clock(remaining),
		"clock_secondary_text": (
			"Tiebreak  ·  %s elapsed" % format_clock(elapsed)
			if sudden_death else "Elapsed %s" % format_clock(elapsed)
		),
		"sudden_death": sudden_death,
		"local_team": local_team,
		"teams": teams,
		"score_rows": score_rows,
		"score_line": "  ·  ".join(score_parts) if score_parts.size() > 1 else (
			score_parts[0] if score_parts.size() == 1 else ""
		),
		"score_target_text": "Score target %d" % int(floor(target + 0.0001)) if target > 0.0 else "",
		"sites": site_rows,
		"site_count": site_rows.size(),
		"local_sites": local_sites,
		"enemy_sites": enemy_sites,
		"row_texts": _row_texts(site_rows),
	}


static func _hidden_view() -> Dictionary:
	return {
		"visible": false,
		"enabled": false,
		"elapsed_seconds": 0.0,
		"remaining_seconds": 0.0,
		"elapsed_text": "00:00",
		"remaining_text": "00:00",
		"clock_primary_text": "00:00",
		"clock_secondary_text": "Elapsed 00:00",
		"sudden_death": false,
		"local_team": 0,
		"teams": [] as Array[int],
		"score_rows": [] as Array[Dictionary],
		"score_line": "",
		"score_target_text": "",
		"sites": [] as Array[Dictionary],
		"site_count": 0,
		"local_sites": 0,
		"enemy_sites": 0,
		"row_texts": [] as Array[String],
	}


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


static func _lookup(table: Dictionary, key: int, fallback: Variant) -> Variant:
	if table.has(key):
		return table[key]
	if table.has(str(key)):
		return table[str(key)]
	return fallback


## Team labels: "You" for the local team, "Enemy" when exactly one opposing
## team exists (1v1 / 2v2), otherwise "Team N".
static func build_team_labels(teams: Array[int], local_team: int) -> Dictionary:
	var labels: Dictionary = {}
	var others: int = 0
	for team_id: int in teams:
		if team_id != local_team:
			others += 1
	for team_id: int in teams:
		if team_id == local_team:
			labels[team_id] = "You"
		elif others <= 1:
			labels[team_id] = "Enemy"
		else:
			labels[team_id] = "Team %d" % team_id
	return labels


static func _build_site_row(
	site: Dictionary, index: int, local_team: int, labels: Dictionary
) -> Dictionary:
	var owner_team: int = int(site.get("owner_team", 0))
	var capturing_team: int = int(site.get("capturing_team", 0))
	var progress: float = clampf(float(site.get("progress", 0.0)), 0.0, 1.0)
	var contested: bool = bool(site.get("contested", false))
	var percent: int = int(clampf(roundf(progress * 100.0), 0.0, 100.0))
	var owner_label: String = team_label(owner_team, local_team, labels) if owner_team > 0 else "Neutral"
	var owner_text: String = (
		"You" if owner_team == local_team and local_team > 0
		else ("Enemy" if owner_label == "Enemy" else owner_label)
	)
	var status_text: String = ""
	if contested:
		status_text = "Contested" if percent <= 0 else "Contested  ·  %d%%" % percent
	elif capturing_team > 0 and progress > 0.0:
		status_text = "%s capturing %d%%" % [team_label(capturing_team, local_team, labels), percent]
	elif owner_team > 0:
		status_text = "%s holds" % owner_text
	else:
		status_text = "Neutral"
	var display_name: String = str(site.get("display_name", "")).strip_edges()
	if display_name.is_empty():
		display_name = "Site"
	var score_rate: float = maxf(float(site.get("score_per_second", 0.0)), 0.0)
	var raw_income: Variant = site.get("income", {})
	var income: Dictionary = raw_income as Dictionary if raw_income is Dictionary else {}
	var interval: float = maxf(float(site.get("income_interval", 0.0)), 0.0)
	return {
		"site_id": StringName(str(site.get("site_id", &""))),
		"letter": letter_for_index(index),
		"display_name": display_name,
		"owner_team": owner_team,
		"owner_label": owner_label,
		"owner_text": owner_text,
		"capturing_team": capturing_team,
		"progress": progress,
		"progress_percent": percent,
		"progress_text": "%d%%" % percent,
		"contested": contested,
		"status_text": status_text,
		"score_rate_text": format_score_rate(score_rate),
		"income_text": format_income(income, interval),
		"rate_text": format_rate(score_rate, income, interval),
	}


static func _row_texts(site_rows: Array[Dictionary]) -> Array[String]:
	var texts: Array[String] = []
	for row: Dictionary in site_rows:
		var rate: String = str(row.get("rate_text", ""))
		var suffix: String = ("  ·  %s" % rate) if not rate.is_empty() else ""
		texts.append("%s  %s — %s%s" % [
			str(row.get("letter", "?")), str(row.get("display_name", "Site")),
			str(row.get("status_text", "")), suffix,
		])
	return texts


## Team label for a team id ("You" / "Enemy" / "Team N" / "Neutral").
static func team_label(team_id: int, local_team: int, labels: Dictionary = {}) -> String:
	if team_id <= 0:
		return "Neutral"
	if team_id == local_team:
		return "You"
	var raw: Variant = labels.get(team_id, labels.get(str(team_id), null))
	if raw != null and not str(raw).is_empty():
		return str(raw)
	return "Enemy" if local_team > 0 else "Team %d" % team_id


## mm:ss clock text (minutes may exceed 59 for long time limits).
static func format_clock(seconds: float) -> String:
	var total: int = int(floor(maxf(seconds, 0.0) + 0.0001))
	var minutes: int = total / 60
	var secs: int = total % 60
	return "%02d:%02d" % [minutes, secs]


## A, B, C, ... for site row index (wraps after Z to AA-style letters).
static func letter_for_index(index: int) -> String:
	if index < 0 or index >= 26:
		return "?"
	return String.chr(65 + index)


## "+1.5/s" or "" when the site grants no score.
static func format_score_rate(score_per_second: float) -> String:
	if score_per_second <= 0.0:
		return ""
	return "+%s/s" % format_number(score_per_second)


## Income summary such as "+15 gold / 10s" or "" when no income is configured.
static func format_income(income: Dictionary, interval: float) -> String:
	if interval <= 0.0:
		return ""
	var parts: Array[String] = []
	for kind: StringName in [&"wood", &"gold", &"food"]:
		var amount: int = maxi(int(income.get(kind, income.get(String(kind), 0))), 0)
		if amount > 0:
			parts.append("+%d %s / %ss" % [amount, String(kind), format_number(interval)])
	return "  ·  ".join(parts)


## Combined rate summary: score per second plus any income trickle.
static func format_rate(score_per_second: float, income: Dictionary, interval: float) -> String:
	var parts: Array[String] = []
	var score_text: String = format_score_rate(score_per_second)
	if not score_text.is_empty():
		parts.append(score_text)
	var income_text: String = format_income(income, interval)
	if not income_text.is_empty():
		parts.append(income_text)
	return "  ·  ".join(parts)


## Compact numeric text: whole numbers lose the ".0", otherwise one decimal.
static func format_number(value: float) -> String:
	if absf(value - roundf(value)) < 0.05:
		return str(int(roundf(value)))
	return "%.1f" % value
