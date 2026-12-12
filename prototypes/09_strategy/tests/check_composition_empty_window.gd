# #1179：子の範囲外だけを読む入れ子の帯を、保存は止めずに作品検査の注意として示す。
extends SceneTree

const Composition := preload("res://scripts/strategy/cutscene_composition.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	# 1.5秒の子を、親の帯が2.0秒から繰り返しなしで読む。
	var child := _child(1.5)
	var band := {"id": "part", "kind": "composition", "start": 0.0, "end": 2.0, "shot": child, "source_in": 2.0}
	var shot := {"duration": 4.0, "tracks": [band]}
	var project := _project([_event("e1", "導入", [_node("main", shot)])])
	check(Cuts.validate(shot).is_empty() and Composition.issues(project).is_empty(),
		"一度も映らない帯でも保存の検査は止めない")
	var found := Composition.empty_windows(project)
	check(found.size() == 1 and found[0].track_path == ["part"] and found[0].field == "source_in"
		and found[0].event == "e1" and found[0].node == "main", "子の長さ以降から読む帯を1件示す")
	var rows := _rows(Inspector.inspect(project))
	check(rows.size() == 1 and Inspector.severity_of(rows[0]) == "warning"
		and rows[0].route == "event" and rows[0].track_path == ["part"] and rows[0].time == 0.0,
		"作品検査では注意として出し、帯を開ける")

	band.source_in = 0.5
	check(Composition.empty_windows(project).is_empty(), "一部でも映る帯は示さない")
	band.loop = true
	check(Composition.empty_windows(project).is_empty(), "繰り返す帯は示さない")
	band.erase("loop")

	# 分割した帯は、右半分だけが子の範囲外になる。
	band.source_in = 0.0
	band.end = 2.0
	var right := {"id": "part_2", "kind": "composition", "start": 2.0, "end": 4.0, "shot": child,
		"source_clock": [0.0, 0.0]}
	shot.tracks.append(right)
	found = Composition.empty_windows(project)
	check(found.size() == 1 and found[0].track_path == ["part_2"], "分割した右半分だけを示す")
	shot.tracks.pop_back()

	# 埋め込みの中の帯は、使用箇所を親から順にたどって示す。
	var inner := {"id": "inner", "kind": "composition", "start": 0.0, "end": 1.0, "shot": _child(1.0), "source_in": 1.0}
	var outer := {"id": "outer", "kind": "composition", "start": 0.0, "end": 3.0,
		"shot": {"duration": 3.0, "tracks": [inner]}}
	shot.tracks = [outer]
	found = Composition.empty_windows(project)
	check(found.size() == 1 and found[0].track_path == ["outer", "inner"], "埋め込みの内側の帯を示す")

	# 三層の参照では、原因の帯を持つ中間の場面だけを1件にする。
	var leaf := _child(1.5)
	var leaf_band := {"id": "leaf", "kind": "composition", "start": 0.0, "end": 2.0,
		"shot_ref": {"event": "e3", "node": "leaf"}, "source_in": 2.0}
	var middle := {"duration": 4.0, "tracks": [leaf_band]}
	var top := {"duration": 4.0, "tracks": [{"id": "mid", "kind": "composition", "start": 0.0, "end": 4.0,
		"shot_ref": {"event": "e2", "node": "middle"}}]}
	project = _project([_event("e1", "導入", [_node("main", top)]),
		_event("e2", "中", [_node("middle", middle)]), _event("e3", "奥", [_node("leaf", leaf)])])
	found = Composition.empty_windows(project)
	check(found.size() == 1 and found[0].event == "e2" and found[0].node == "middle"
		and found[0].track_path == ["leaf"], "三層では中間の場面の帯だけを示す")

	# 子の長さを戻すと注意が消え、親の設定は書き換えない。
	leaf.duration = 3.0
	check(Composition.empty_windows(project).is_empty() and leaf_band.source_in == 2.0,
		"子を長くすると注意が消え、読み始めはそのまま")
	print("一度も映らない入れ子の帯　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _rows(issues: Array[Dictionary]) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for issue: Dictionary in issues:
		if String(issue.get("message", "")).contains("一度も映りません"):
			rows.append(issue)
	return rows


func _child(length: float) -> Dictionary:
	return {"duration": length, "tracks": [{"id": "b", "kind": "background", "source": "set.png",
		"start": 0.0, "end": length}]}


func _project(events: Array) -> Dictionary:
	return {"events": events}


func _event(id: String, title: String, nodes: Array) -> Dictionary:
	return {"id": id, "name": title, "nodes": nodes}


func _node(id: String, shot: Dictionary) -> Dictionary:
	return {"id": id, "title": id, "kind": "shot", "shot": shot}


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗：", label)
