# 章・場面の接続と、開始から結末までにたどれる経路を扱う。
extends RefCounted

const Flow := preload("scenario_event.gd")


# 章と場面のIDを対で扱い、章をまたいで同名の場面を区別する。
static func analyze(events: Dictionary, intro: Variant) -> Dictionary:
	var nodes := {}
	var edges := {}
	for event_id: String in events:
		var event: Dictionary = events[event_id]
		for scene: Dictionary in event.nodes:
			var at := [event_id, scene.id]
			nodes[at] = {"title": scene.get("title", scene.id), "kind": scene.kind, "exit": ""}
			edges[at] = _chapter_edges(at, scene, event, events, nodes[at])

	var next_scenes := {}
	var previous_scenes := {}
	var exits := []
	var unresolved_exits := []
	for at: Array in nodes:
		next_scenes[at] = []
		for edge: Dictionary in edges[at]:
			var target: Array = edge.target
			edge.resolved = nodes.has(target)
			if not edge.resolved:
				if nodes[at].kind == "end":
					nodes[at].exit = "unresolved"
				continue
			next_scenes[at].append(target)
			if not previous_scenes.has(target):
				previous_scenes[target] = []
			previous_scenes[target].append(at)
		if nodes[at].exit == "unresolved":
			unresolved_exits.append(at)
		elif not nodes[at].exit.is_empty():
			exits.append(at)

	var roots := []
	var chapters: Array = intro.values() if intro is Dictionary and not intro.is_empty() else events.keys()
	for chapter: Variant in chapters:
		if events.has(chapter):
			var start := [chapter, events[chapter].start]
			if nodes.has(start):
				roots.append(start)
	var reachable := _walk(roots, next_scenes)
	var can_finish := _walk(exits, previous_scenes)
	# 未解決の次章は個別の参照検査が扱う。終了とは区別して重複指摘だけを避ける。
	var diagnostic_exits := can_finish
	if not unresolved_exits.is_empty():
		diagnostic_exits = _walk(can_finish.keys() + unresolved_exits, previous_scenes)
	var entries := roots.duplicate()
	for at: Array in reachable:
		if diagnostic_exits.has(at):
			entries.append_array(next_scenes[at])

	# 開始点か、終了できる流れから外れた最初の場面だけを案内する。
	var blocked := []
	var reported := {}
	for at: Array in entries:
		if not diagnostic_exits.has(at) and not reported.has(at):
			reported[at] = true
			blocked.append(at)
	return {"nodes": nodes, "edges": edges, "roots": roots, "reachable": reachable,
		"can_finish": can_finish, "blocked_entries": blocked}


# 結末だけは他の章への接続を持つ。保存済みの空文字は個別の終了になる。
static func _chapter_edges(at: Array, scene: Dictionary, event: Dictionary, events: Dictionary, node: Dictionary) -> Array[Dictionary]:
	if scene.kind != "end":
		var edges := _local_edges(scene)
		for edge: Dictionary in edges:
			edge.target = [at[0], edge.target]
		return edges
	var explicit := scene.has("next_event")
	var chapter: String = scene.get("next_event", event.get("next_event", ""))
	if chapter.is_empty():
		node.exit = "explicit_end" if explicit else "end"
		return []
	var next_event: Dictionary = events.get(chapter, {})
	return [{"field": "next_event" if explicit else "chapter_next_event",
		"target": [chapter, next_event.get("start", "")]}]


# 同じ章の行き先だけを調べる検査も、分岐と選択肢の扱いを共有する。
static func local_targets(scene: Dictionary) -> Array:
	return _local_edges(scene).map(func(edge: Dictionary) -> Variant: return edge.target)


# 接続する欄と、選択肢の元の行番号を残す。空欄の行は本編に表示されない。
static func _local_edges(scene: Dictionary) -> Array[Dictionary]:
	match scene.get("kind"):
		"shot", "dialogue", "lua_effect":
			return [{"field": "next", "target": scene.get("next")}]
		"branch":
			return [{"field": "yes", "target": scene.get("yes")}, {"field": "no", "target": scene.get("no")}]
		"battle":
			var outcomes: Array[Dictionary] = [
				{"field": "win", "target": scene.get("win")}, {"field": "lose", "target": scene.get("lose")}]
			for field: String in ["retreat", "timeout"]:
				if scene.has(field):
					outcomes.append({"field": field, "target": scene[field]})
			return outcomes
		"choice":
			var options: Variant = scene.get("options")
			var choices: Array[Dictionary] = []
			if options is Array:
				for index: int in options.size():
					var row: Variant = options[index]
					if row is Dictionary and not Flow.is_blank_label(row.get("label")):
						choices.append({"field": "choice", "target": row.get("next"),
							"choice_index": index, "label": row.get("label")})
			return choices
	return []


# 前向きは開始から入れる場面、逆向きは結末へ進める場面を集める。
static func _walk(start: Array, links: Dictionary) -> Dictionary:
	var pending := start.duplicate()
	var visited := {}
	for at: Array in pending:
		visited[at] = true
	var index := 0
	while index < pending.size():
		var at: Array = pending[index]
		index += 1
		for next: Array in links.get(at, []):
			if not visited.has(next):
				visited[next] = true
				pending.append(next)
	return visited