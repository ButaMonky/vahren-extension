# #1224：同じ文で行き先が違う選択肢を「注意」で知らせる検査。
extends SceneTree

const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const KEY := "同じ文"
var _failed := 0
var _passed := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	var found := _issues(_data([_opt("進む", "done"), _opt("進む", "ask")]))
	_check(found.size() == 1 and Inspector.severity_of(found[0]) == "warning", "同文・別行き先は注意1件")
	if found.size() == 1:
		var m := String(found[0].message)
		_check("門の問い" in m and "ask" in m and "1 行目" in m and "2 行目" in m and "done" in m and "文を変えて" in m, "場面名・ID・行・行き先・直し方を示す")
		_check(found[0].get("node") == "ask" and found[0].get("route") == "event", "その場面へ案内できる")
	_check(_issues(_data([_opt("進む", "done", "a"), _opt("進む", "done", "b")])).is_empty(), "同文・同じ行き先で Lua の値だけ違うものは対象外")
	found = _issues(_data([_opt("進む", "done", "a"), _opt("進む", "ask", "b")]))
	_check(found.size() == 1 and "値「b」" in String(found[0].message), "行き先が違えば値も添えて示す")
	_check(_issues(_data([_opt("進む", "done"), _opt("　　進む　　", "ask")])).size() == 1, "全角空白が2つ以上でも同じ文とみなす")
	var broken := _data([])
	broken.events[0].nodes[0].options = "進む"
	_check(_issues(broken).is_empty(), "選択肢の欄が配列でなくても止まらない")
	_check(_issues(_data([3, null, _opt("進む", "done")])).is_empty(), "数値や null の行が混ざっても止まらない")
	_check(_issues(_data([{"label": 3, "next": "done"}, {"label": 3, "next": "ask"}])).is_empty(), "文字でない文の行は対象外")
	_check(_issues(_data([_opt("進む", "done"), _opt("戻る", "ask")])).is_empty(), "別文は出ない")
	_check(_issues(_data([_opt("進む", "done"), _opt(" 進む　", "ask")])).size() == 1, "空白違いだけでも注意")
	_check(_issues(_data([_opt("", "done"), _opt(" ", "ask")])).is_empty(), "空欄同士はこの指摘なし")
	_check(_issues(_data([_opt("進む", "done", "a"), _opt("進む", "done", "a")])).is_empty(), "行き先も値も同じ完全な重複は対象外")
	found = _issues(_data([_opt("A", "done"), _opt("B", "done"), _opt("A", "ask"), _opt("B", "ask")]))
	_check(found.size() == 2, "2組なら2件")
	found = _issues(_data([_opt("進む", "done"), _opt("進む", "ask"), _opt("進む", "done")]))
	_check(found.size() == 1 and "3 行目" in String(found[0].message), "3行同文は1件にまとめる")
	var data := _data([_opt("進む", "done"), _opt("進む", "ask")])
	var before := JSON.stringify(data)
	Inspector.inspect(data)
	_check(JSON.stringify(data) == before, "検査で作品を書き換えない")
	var with_issue := Inspector.inspect(_data([_opt("進む", "done"), _opt("進む", "ask")])).filter(func(i: Dictionary) -> bool: return Inspector.severity_of(i) == "error")
	var without := Inspector.inspect(_data([_opt("進む", "done"), _opt("戻る", "ask")])).filter(func(i: Dictionary) -> bool: return Inspector.severity_of(i) == "error")
	_check(with_issue.size() == without.size(), "この指摘で誤りは増えない（配布は止めない）")
	_check_bundled()
	print("同文の選択肢：成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


func _check_bundled() -> void:
	var paths: Array[String] = []
	_collect("res://data", paths)
	var checked := 0
	for path in paths:
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not parsed is Dictionary or not parsed.has("events") or not parsed.has("factions"):
			continue
		checked += 1
		_check(_issues(parsed).is_empty(), "同梱作品に新しい指摘が出ない：" + path)
	print("同梱作品 %d 件を確認" % checked)


func _collect(dir: String, out: Array[String]) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".json"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_collect(dir.path_join(d), out)


func _issues(data: Dictionary) -> Array[Dictionary]:
	var picked: Array[Dictionary] = []
	for issue: Dictionary in Inspector.inspect(data):
		if KEY in String(issue.message) and "行き先が違います" in String(issue.message):
			picked.append(issue)
	return picked


func _opt(label: String, next: String, value := "") -> Dictionary:
	return {"label": label, "value": value, "next": next}


func _data(options: Array) -> Dictionary:
	return {
		"factions": [{"id": "blue", "name": "青", "capital": "west"}],
		"bases": [{"id": "west", "name": "西の町", "owner": "blue"}],
		"persons": [], "intro_events": {"blue": "gate"},
		"events": [{"id": "gate", "name": "門の章", "start": "ask", "nodes": [
			{"id": "ask", "kind": "choice", "title": "門の問い", "text": "どの門へ？", "options": options},
			{"id": "done", "kind": "end", "text": "終わり"}]}],
	}


func _check(ok: bool, name: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("失敗：", name)
