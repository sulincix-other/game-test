class_name SkirmishCommandExecutor
extends RefCounted
## Executes normalized, authorized skirmish command intents against the
## authoritative [SkirmishWorld] public request_* API. Every rule (ownership,
## team, cost, placement, production, cooldown, age unlock) is validated inside
## the world; this helper only maps action names and typed parameters.


static func execute(world: SkirmishWorld, slot: int, action: StringName, params: Dictionary) -> bool:
	match action:
		&"move":
			return world.request_move(
				slot, params["entity_ids"] as Array[int], params["destination"] as Vector3,
				params.get("formation", &"") as StringName, bool(params.get("queued", false))
			)
		&"stop":
			return world.request_stop(slot, params["entity_ids"] as Array[int])
		&"attack":
			return world.request_attack(
				slot, params["unit_ids"] as Array[int], int(params["target_entity_id"]),
				bool(params.get("queued", false))
			)
		&"attack_move":
			return world.request_attack_move(
				slot, params["unit_ids"] as Array[int], params["destination"] as Vector3,
				params.get("formation", &"") as StringName, bool(params.get("queued", false))
			)
		&"patrol":
			return world.request_patrol(
				slot, params["unit_ids"] as Array[int], params["destination"] as Vector3,
				params.get("formation", &"") as StringName, bool(params.get("queued", false))
			)
		&"cancel_queued_order":
			return world.cancel_queued_order(
				slot, params["unit_ids"] as Array[int], int(params.get("index", -1))
			)
		&"clear_order_queue":
			return world.clear_order_queue(slot, params["unit_ids"] as Array[int])
		&"gather":
			return world.request_gather(slot, params["worker_ids"] as Array[int], int(params["node_entity_id"]))
		&"build":
			var built: Dictionary = world.request_build(
				slot, params["worker_ids"] as Array[int], params["building_id"] as StringName,
				params["position"] as Vector3, float(params.get("yaw", 0.0))
			)
			return bool(built.get("ok", false))
		&"build_wall_line":
			var wall_line: Dictionary = world.request_build_wall_line(
				slot, params["worker_ids"] as Array[int], params["building_id"] as StringName,
				params["positions"] as Array[Vector3], params.get("yaws", []) as Array
			)
			return bool(wall_line.get("ok", false))
		&"train":
			var trained: Dictionary = world.request_train(
				slot, int(params["building_entity_id"]), params["unit_id"] as StringName
			)
			return bool(trained.get("ok", false))
		&"research":
			var researched: Dictionary = world.request_research(slot, params["tech_id"] as StringName)
			return bool(researched.get("ok", false))
		&"advance_age":
			var advanced: Dictionary = world.request_advance_age(slot)
			return bool(advanced.get("ok", false))
		&"upgrade_building":
			var upgraded: Dictionary = world.request_upgrade_building(
				slot, int(params["building_entity_id"]), params.get("target_id", &"") as StringName
			)
			return bool(upgraded.get("ok", false))
		&"cancel_construction":
			var canceled_site: Dictionary = world.request_cancel_construction(
				slot, int(params["building_entity_id"])
			)
			return bool(canceled_site.get("ok", false))
		&"cancel_production":
			var canceled_queue: Dictionary = world.request_cancel_production(
				slot, int(params["building_entity_id"]), int(params.get("index", -1))
			)
			return bool(canceled_queue.get("ok", false))
		&"cancel_research":
			var canceled_research: Dictionary = world.request_cancel_research(
				slot, params["tech_id"] as StringName
			)
			return bool(canceled_research.get("ok", false))
		&"cancel_upgrade":
			var canceled_upgrade: Dictionary = world.request_cancel_upgrade(
				slot, int(params["building_entity_id"])
			)
			return bool(canceled_upgrade.get("ok", false))
		&"repair":
			var repaired: Dictionary = world.request_repair(
				slot, params["worker_ids"] as Array[int], int(params["building_entity_id"])
			)
			return bool(repaired.get("ok", false))
		&"demolish":
			var demolished: Dictionary = world.request_demolish(
				slot, params["worker_ids"] as Array[int], int(params["building_entity_id"])
			)
			return bool(demolished.get("ok", false))
		&"plant_sapling":
			var planted: Dictionary = world.request_plant_sapling(
				slot, params["position"] as Vector3, params["worker_ids"] as Array[int]
			)
			return bool(planted.get("ok", false))
		&"specialize_worker":
			var specialized: Dictionary = world.request_specialize_worker(
				slot, int(params["worker_entity_id"]), params["specialization_id"] as StringName
			)
			return bool(specialized.get("ok", false))
		&"drill_worker":
			var drilled: Dictionary = world.request_drill_worker(
				slot, int(params["worker_entity_id"]), int(params["building_entity_id"]),
				params["unit_id"] as StringName
			)
			return bool(drilled.get("ok", false))
		&"set_rally":
			var rally: Dictionary = world.request_set_rally_point(
				slot, params["building_ids"] as Array[int], params["position"] as Vector3
			)
			return bool(rally.get("ok", false))
		&"clear_rally":
			return _clear_own_rally_points(world, slot, params["building_ids"] as Array[int])
		&"assign_build":
			return world.request_assign_build(
				slot, params["worker_ids"] as Array[int], int(params["building_entity_id"])
			)
		&"work_field":
			return world.request_work_field(
				slot, params["worker_ids"] as Array[int], int(params["building_entity_id"])
			)
		&"move_livestock":
			return world.request_move_livestock(slot, params["sheep_ids"] as Array[int], params["destination"] as Vector3)
		&"stop_livestock":
			return world.request_stop_livestock(slot, params["sheep_ids"] as Array[int])
		&"carry_sheep":
			return world.request_carry_sheep(slot, params["worker_ids"] as Array[int], int(params["sheep_entity_id"]))
		&"embark":
			return world.request_embark_unit(slot, int(params["ship_entity_id"]), int(params["unit_entity_id"]))
		&"land":
			var landing: Dictionary = world.request_ship_landing(
				slot, int(params["ship_entity_id"]), params["target_position"] as Vector3
			)
			return bool(landing.get("ok", false))
		&"convert":
			return world.request_convert_unit(slot, int(params["priest_entity_id"]), int(params["target_entity_id"]))
		&"hero_move":
			return world.request_hero_move_input(
				slot, int(params["hero_entity_id"]), params["move_direction"] as Vector3,
				params["look_direction"] as Vector3, float(params["delta"]), bool(params["sprint"])
			)
		&"hero_attack":
			return world.request_hero_attack(slot, int(params["hero_entity_id"]), int(params["target_entity_id"]))
		&"hero_ranged_attack":
			var shot: Dictionary = world.request_hero_ranged_attack(
				slot, int(params["hero_entity_id"]), params["aim_direction"] as Vector3,
				float(params["aim_distance"])
			)
			return bool(shot.get("ok", false))
		&"hero_skill":
			var skill: Dictionary = world.request_hero_skill(
				slot, params["ability_id"] as StringName, params["target_position"] as Vector3,
				params["aim_direction"] as Vector3
			)
			return bool(skill.get("ok", false))
		&"recall_hero":
			var recalled: Dictionary = world.request_recall_hero(slot)
			return bool(recalled.get("ok", false))
		&"hero_toggle_mount":
			var mount_result: Dictionary = world.request_hero_toggle_mount(slot, int(params.get("hero_entity_id", 0)))
			return bool(mount_result.get("ok", false))
		&"garrison_alarm":
			var garrison_ids: Array[int] = []
			var raw_garrison_ids: Variant = params.get("building_ids", [])
			if raw_garrison_ids is Array:
				for raw_garrison_id: Variant in raw_garrison_ids as Array:
					garrison_ids.append(int(raw_garrison_id))
			var garrison: Dictionary = world.request_garrison_alarm(
				slot, garrison_ids, int(params.get("force", -1))
			)
			return bool(garrison.get("ok", false))
	return false


## Clears rally points only on buildings owned by [param slot] (world helper has
## no ownership gate); returns true when at least one own building was cleared.
static func _clear_own_rally_points(world: SkirmishWorld, slot: int, building_ids: Array[int]) -> bool:
	var cleared: int = 0
	for building_id: int in building_ids:
		var building: BuildingEntity = world.get_building_by_id(building_id)
		if building == null or not is_instance_valid(building) or not building.is_alive():
			continue
		if building.owner_player_id != slot:
			continue
		world.clear_rally_point(building_id)
		cleared += 1
	return cleared > 0
