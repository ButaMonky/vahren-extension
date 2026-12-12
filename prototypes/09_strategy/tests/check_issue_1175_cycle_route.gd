# #1175：入れ子の演出の循環を、起点から通った場面の順と、輪を閉じた帯（どの場面のどの帯が戻るか）で示す。
# 作品の検査の行から、その帯を選んだ状態で開ける。同名の場面はIDで見分け、ひし形の共有は循環にしない。
extends SceneTree

const Composition := preload("res://scripts/strategy/cutscene_composition.gd")
const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const EventEditor := preload("res://scripts/strategy/scenario_event_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const WORKSHOP := "res://data/strategy/city_workshop.json"
const OUTER := "夜の水門 ／ 水門の外"
const WATCH := "夜の水門 ／ 見張り"
const LIGHT := "夜の水門 ／ 灯火"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# 外→見張り→灯火→外。灯火の先頭は正常な「星」への参照で、2本目が外へ戻る。
	var project := {"events": _cycle_events()}
	var rows := Composition.issues(project)
	_check(rows.size() == 3, "循環する3場面を検査し、正常な星は含めない")
	var from_outer := _row(rows, OUTER)
	_check(String(from_outer.get("problem", "")).contains("「%s」で循環しています" % OUTER)
		and String(from_outer.get("problem", "")).contains("「%s」 → 「%s」 → 「%s」 → 「%s」" % [OUTER, WATCH, LIGHT, OUTER]),
		"起点から通る場面の順と、戻り先を示す")
	_check(from_outer.get("event") == "e3" and from_outer.get("node") == "light" and from_outer.get("track_path") == ["back"]
		and from_outer.get("field") == "shot_ref" and from_outer.get("shot_ref") == {"event": "e1", "node": "outer"}
		and String(from_outer.get("problem", "")).contains("「%s」の帯「戻り」（ID：back）が「%s」へ戻っています" % [LIGHT, OUTER]),
		"外を起点にした行は、灯火の2本目（外へ戻る帯）を開く")
	var from_watch := _row(rows, WATCH)
	_check(from_watch.get("event") == "e1" and from_watch.get("track_path") == ["to_watch"],
		"見張りを起点にした行は、その経路の末尾（外→見張りの帯）を開く")
	var from_light := _row(rows, LIGHT)
	_check(from_light.get("event") == "e2" and from_light.get("track_path") == ["to_light"],
		"灯火を起点にした行は、見張り→灯火の帯を開く")
	var messages := {}
	for row: Dictionary in rows:
		messages["%s　%s" % [row.label, row.problem]] = true
	_check(messages.size() == 3, "3行の文はそれぞれ違う")

	# 輪を閉じる帯が埋め込みの中にあれば、親から順に帯のIDをたどる。
	var light_shot: Dictionary = project.events[2].nodes[0].shot
	var back: Dictionary = light_shot.tracks.pop_back()
	light_shot.tracks.append({"id": "box", "kind": "composition", "start": 0.0, "end": 2.0,
		"shot": {"duration": 2.0, "tracks": [back]}})
	from_outer = _row(Composition.issues(project), OUTER)
	_check(from_outer.get("node") == "light" and from_outer.get("track_path") == ["box", "back"]
		and Composition.same_identity(from_outer.get("track_identity"), Composition.UseIdentity.new(back)),
		"埋め込みの中の戻る帯を、道筋と元の帯で示す")
	light_shot.tracks.pop_back()
	light_shot.tracks.append(back)

	# 表示名が同じ場面は、イベントIDと場面IDを添えて見分ける。
	var same := {"events": _cycle_events()}
	for event: Dictionary in same.events:
		event.name = "同じ章"
		event.nodes[0].title = "同じ場面"
	var problem := String(_row(Composition.issues(same), "同じ章 ／ 同じ場面").get("problem", ""))
	_check(problem.contains("「同じ章 ／ 同じ場面（e1 ／ outer）」 → 「同じ章 ／ 同じ場面（e2 ／ watch）」")
		and problem.contains("（e3 ／ light）」の帯「戻り」"), "同名の場面をIDで見分ける：" + problem)

	# 設定しようとした参照だけを拒否し、その文にも経路を出す。作品の帯は変えない。
	var acyclic := {"events": _cycle_events()}
	var light_tracks: Array = acyclic.events[2].nodes[0].shot.tracks
	light_tracks.pop_back()
	_check(Composition.issues(acyclic).is_empty(), "戻る帯を外せば循環はない")
	var candidate: Dictionary = acyclic.events[2].nodes[0].shot.duplicate(true)
	candidate.tracks.append(_ref("back", "戻り", "e1", "outer"))
	var refused := Composition.replacement_problem(candidate, acyclic, {"event": "e3", "node": "light"})
	_check(refused.contains("で循環しています") and refused.contains("「%s」 → 「%s」 → 「%s」 → 「%s」" % [LIGHT, OUTER, WATCH, LIGHT])
		and light_tracks.size() == 1, "参照を選ぶときの拒否にも経路を出し、作品は変えない：" + refused)

	# ひし形（親→左・右→同じ孫）は循環ではない。
	var leaf := {"duration": 2.0, "tracks": [{"id": "b", "kind": "background", "source": "set.png", "start": 0.0, "end": 2.0}]}
	var diamond := {"events": [
		_event("top", "親", "main", {"duration": 2.0, "tracks": [_ref("l", "", "left", "n"), _ref("r", "", "right", "n")]}),
		_event("left", "左", "n", {"duration": 2.0, "tracks": [_ref("g", "", "leaf", "n")]}),
		_event("right", "右", "n", {"duration": 2.0, "tracks": [_ref("g", "", "leaf", "n")]}),
		_event("leaf", "孫", "n", leaf)]}
	_check(Composition.issues(diamond).is_empty(), "同じ孫を別々の枝から使っても循環にしない")

	# 作品の検査から［問題の場所へ］と同じ経路で開くと、灯火の2本目が選ばれる（正常な先頭帯ではない）。
	var data: Dictionary = Loader.load_json(WORKSHOP)
	data.events.append_array(_cycle_events())
	var editor := Editor.new()
	editor.initial_data = data
	root.add_child(editor)
	await process_frame
	var issue := {}
	for row: Dictionary in Inspector.inspect(editor.doc.data):
		if String(row.message).begins_with(OUTER) and row.has("track_path"):
			issue = row
	_check(issue.get("route") == "event" and issue.get("id") == "e3" and issue.get("node") == "light"
		and Inspector.severity_of(issue) == "error" and Inspector.category_of(issue) == "演出", "作品の検査の行は灯火の帯を指す誤り")
	# ［問題の場所へ］と同じく、押した時点の検査と照合してから開く。
	editor._follow_current_project_issue(issue)
	await process_frame
	await process_frame
	var events: EventEditor = null
	for child: Node in editor.get_children():
		if child is EventEditor:
			events = child
	_check(events != null and events._event().get("id") == "e3" and events._node().get("id") == "light",
		"灯火の場面を開く")
	if events != null:
		var tracks: Array = events._shot.shot.get("tracks", [])
		var selected: int = events._shot.selected
		_check(selected >= 0 and selected < tracks.size() and tracks[selected].id == "back"
			and events._shot._repair_track_path == ["back"], "外へ戻る2本目の帯を選ぶ")
	editor.queue_free()
	print("入れ子の循環の経路と戻る帯（#1175）　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _cycle_events() -> Array:
	var star := {"duration": 2.0, "tracks": [{"id": "sky", "kind": "background", "source": "set.png", "start": 0.0, "end": 2.0}]}
	return [
		_event("e1", "夜の水門", "outer", {"duration": 2.0, "tracks": [_ref("to_watch", "見張りへ", "e2", "watch")]}, "水門の外"),
		_event("e2", "夜の水門", "watch", {"duration": 2.0, "tracks": [_ref("to_light", "灯火へ", "e3", "light")]}, "見張り"),
		_event("e3", "夜の水門", "light", {"duration": 2.0, "tracks": [_ref("star_ref", "星", "e4", "star"),
			_ref("back", "戻り", "e1", "outer")]}, "灯火"),
		_event("e4", "星空", "star", star, "星"),
	]


func _event(id: String, title: String, node: String, shot: Dictionary, scene := "") -> Dictionary:
	return {"id": id, "name": title, "start": node, "nodes": [
		{"id": node, "kind": "shot", "title": node if scene.is_empty() else scene, "shot": shot, "next": "fin"},
		{"id": "fin", "kind": "end", "text": ""}]}


func _ref(id: String, title: String, event: String, node: String) -> Dictionary:
	var track := {"id": id, "kind": "composition", "start": 0.0, "end": 2.0, "shot_ref": {"event": event, "node": node}}
	if not title.is_empty():
		track.title = title
	return track


func _row(rows: Array[Dictionary], label: String) -> Dictionary:
	for row: Dictionary in rows:
		if row.label == label:
			return row
	return {}


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("失敗：", label)
	return ok
