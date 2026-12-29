class_name AnimatedResourceBatcher
extends RefCounted
## Presentation-only cross-entity MultiMesh batching for animated resource
## models (fish shoals, sheep, deer, boar, carcasses).
##
## These models are built from 40-95 separate MeshInstance3D primitives each.
## Every gameplay entity keeps its VisualRoot, selection ring and collider; all
## animation pivot nodes (FishN/Tail/PectoralFin*, Ewe/EweBody/NeckPivot/Leg*,
## body/head/tail/leg_*) keep their exact names, hierarchy and local
## transforms so [SheepAnimator], [WildAnimalAnimator] and [FishShoalAnimator]
## keep driving full 3D limb/pose animation unchanged. Geometry inside each
## static domain (model root and every pivot domain) is merged per material
## class and rendered through [UnitMultiMeshBatch], which composes the animated
## pivot global transforms every frame.

const META_APPLIED: StringName = &"animated_resource_batch_applied"
const FISH_PIVOTS: Array[String] = ["Tail", "PectoralFinL", "PectoralFinR"]
const SHEEP_PIVOTS: Array[String] = [
	"Ewe", "EweBody", "NeckPivot", "TailPivot",
	"LegFL", "LegFR", "LegBL", "LegBR", "EarL", "EarR",
	"Lamb", "LambBody", "LambNeckPivot",
	"LambLegFL", "LambLegFR", "LambLegBL", "LambLegBR", "LambEarL", "LambEarR",
]
const WILD_PIVOTS: Array[String] = [
	"body", "bodypivot", "head", "headpivot", "neckpivot",
	"tail", "tailpivot",
	"leg_fl", "legfl", "quadlegfl", "leg_fr", "legfr", "quadlegfr",
	"leg_rl", "legbl", "leg_bl", "quadlegrl", "leg_rr", "legbr", "leg_br", "quadlegrr",
]
const FISH_COUNT_LIMIT: int = 8
const RIPPLES_SPLASHES_LIMIT: int = 6


static func batch_model(model_root: Node3D, kind: StringName) -> Dictionary:
	if model_root == null or not is_instance_valid(model_root):
		return {"applied": false, "domains": 0}
	if model_root.has_meta(META_APPLIED):
		return {"applied": false, "domains": 0}
	if not UnitMultiMeshBatch.enabled or not StaticModelBatcher.enabled:
		return {"applied": false, "domains": 0}
	if not UnitModelBatcher.multimesh_enabled:
		return {"applied": false, "domains": 0}
	if kind == &"sheep":
		# The per-owner neck ribbon stays live under NeckPivot (visibility toggle
		# and live team color changes) and is never merged into MultiMesh domains.
		var ribbon: Node3D = SheepModelBuilder.get_owner_ribbon(model_root)
		if ribbon != null:
			ribbon.set_meta(StaticModelBatcher.MODEL_EXCLUDE_META, true)
	var pivots: Array[Node3D] = _collect_pivots(model_root, kind)
	var domain_key: String = "res|%s|%s" % [String(kind), String(model_root.name)]
	var domain_batches: Array = []
	for pivot: Node3D in pivots:
		pivot.set_meta(StaticModelBatcher.MODEL_EXCLUDE_META, true)
	var collapse_team: bool = kind != &"sheep"
	var root_stats: Dictionary = StaticModelBatcher.merge_model(
		model_root, "resdom|%s|root" % domain_key, true, collapse_team
	)
	var root_batch: Node3D = root_stats.get("batched_root") as Node3D
	if root_batch != null:
		domain_batches.append({"path": ".", "root": model_root, "batch_root": root_batch})
	for pivot: Node3D in pivots:
		var pivot_name: String = _relative_path(pivot, model_root)
		var pivot_stats: Dictionary = StaticModelBatcher.merge_model(
			pivot, "resdom|%s|%s" % [domain_key, pivot_name], true, collapse_team
		)
		var pivot_batch: Node3D = pivot_stats.get("batched_root") as Node3D
		if pivot_batch != null:
			domain_batches.append({"path": pivot_name, "root": pivot, "batch_root": pivot_batch})
	for pivot: Node3D in pivots:
		if is_instance_valid(pivot):
			pivot.remove_meta(StaticModelBatcher.MODEL_EXCLUDE_META)
	var registered: bool = false
	if not domain_batches.is_empty():
		var cast_shadow: bool = kind != &"fish"
		var reg: Dictionary = UnitMultiMeshBatch.register_unit(
			model_root, domain_key, domain_batches, cast_shadow
		)
		registered = bool(reg.get("registered", false))
	model_root.set_meta(META_APPLIED, true)
	return {"applied": registered, "domains": domain_batches.size()}


static func _collect_pivots(model_root: Node3D, kind: StringName) -> Array[Node3D]:
	var pivots: Array[Node3D] = []
	match kind:
		&"fish":
			for index: int in range(FISH_COUNT_LIMIT):
				var fish: Node3D = model_root.find_child("Fish%d" % index, true, false) as Node3D
				if fish == null:
					continue
				pivots.append(fish)
				for pivot_name: String in FISH_PIVOTS:
					var child: Node3D = fish.find_child(pivot_name, true, false) as Node3D
					if child != null:
						pivots.append(child)
			for prefix: String in ["Ripple", "Splash"]:
				for index: int in range(RIPPLES_SPLASHES_LIMIT):
					var node: Node3D = model_root.find_child("%s%d" % [prefix, index], true, false) as Node3D
					if node != null:
						pivots.append(node)
		&"sheep":
			_collect_named_pivots(model_root, SHEEP_PIVOTS, false, pivots)
		&"deer", &"boar":
			_collect_named_pivots(model_root, WILD_PIVOTS, true, pivots)
		_:
			pass
	return pivots


static func _collect_named_pivots(
	model_root: Node3D, names: Array[String], case_insensitive: bool, out: Array[Node3D]
) -> void:
	var wanted: Dictionary = {}
	for pivot_name: String in names:
		wanted[pivot_name if case_insensitive else pivot_name] = true
	for node: Node in _walk(model_root):
		if not (node is Node3D) or node == model_root:
			continue
		var node_name: String = String(node.name)
		var key: String = node_name.to_lower() if case_insensitive else node_name
		if wanted.has(key):
			out.append(node as Node3D)


static func _walk(node: Node) -> Array[Node]:
	var out: Array[Node] = [node]
	for child: Node in node.get_children():
		out.append_array(_walk(child))
	return out


static func _relative_path(node: Node, root: Node) -> String:
	var parts: Array[String] = []
	var current: Node = node
	var guard: int = 0
	while current != null and current != root and guard < 32:
		parts.append(String(current.name))
		current = current.get_parent()
		guard += 1
	parts.reverse()
	return "/".join(parts)
