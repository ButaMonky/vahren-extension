# 作品の検査の使いやすさ（#588 前半）：誤りと注意・種類の表示、件数、絞り込み。
extends SceneTree

const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const Author := preload("res://scripts/strategy/scenario_authoring.gd")
const Loader := preload("res://scripts/data_loader.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var found: Array[Dictionary] = [
		{"route": "base", "id": "b1", "message": "拠点「水路」で戦う地図が見つかりません。", "node": ""},
		{"route": "person", "id": "p1", "message": "人材「マレ」の兵種が見つかりません。", "node": ""},
		{"route": "event", "severity": "warning", "id": "e1", "node": "n1", "track": 2, "time": 1.5,
			"message": "場面　1.50秒　音が途中で切れます"},
	]
	_check(Inspector.severity_of(found[0]) == "error" and Inspector.severity_of(found[2]) == "warning", "誤りと注意を見分ける")
	_check(Inspector.category_of(found[0]) == "拠点" and Inspector.category_of(found[1]) == "人材"
		and Inspector.category_of(found[2]) == "演出", "問題の種類を見分ける")
	_check(Inspector.summary(found) == "誤り 2・注意 1", "件数を誤りと注意に分ける")
	var dialog := Inspector.new()
	dialog.issues = found
	var jumped: Array = []
	dialog.fix_requested.connect(func(issue: Dictionary): jumped.append(issue))
	root.add_child(dialog)
	dialog.popup_centered()
	await process_frame
	var list := dialog.find_child("StrategyProjectIssues", true, false) as ItemList
	var filter := dialog.find_child("StrategyProjectFilter", true, false) as OptionButton
	var note := dialog.find_child("StrategyProjectSummary", true, false) as Label
	_check(note.text.contains("誤り 2・注意 1"), "見出しに誤りと注意の件数を出す")
	_check(list.item_count == 3 and list.get_item_text(0).begins_with("● ［誤り］拠点「水路」")
		and list.get_item_text(2).begins_with("▲ ［注意］演出："), "各行に重さと種類を出す（文が種類で始まるなら重ねない）")
	_check(list.get_item_custom_fg_color(0) != list.get_item_custom_fg_color(2), "誤りと注意で色を変える")
	filter.select(2)
	filter.item_selected.emit(2)
	_check(list.item_count == 1 and list.get_item_text(0).contains("音が途中"), "注意だけに絞り込める")
	filter.select(1)
	filter.item_selected.emit(1)
	_check(list.item_count == 2, "誤りだけに絞り込める")
	list.item_activated.emit(1)
	_check(jumped.size() == 1 and jumped[0].id == "p1", "絞り込んだ一覧でも、ダブルクリックした行の場所へ移る")
	_check(list.get_item_tooltip(0).contains("ダブルクリック"), "移れる行には移り方を書く")
	# 実際の作品で：本拠地の指定なしは遊べるので「注意」、見つからない本拠地は「誤り」。
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	var faction: Dictionary = data.factions[0]
	faction.capital = ""
	var unset := _faction_issues(Inspector.inspect(data), String(faction.id))
	_check(Author.validate(data).is_empty(), "本拠地の指定なしでも、試遊の検査は通る")
	_check(unset.size() == 1 and Inspector.severity_of(unset[0]) == "warning", "本拠地の指定なしは「注意」")
	# 本拠地の指定なし（注意）と、二重に登録した道（試遊できない誤り）が同時に出る。
	data.roads.append(data.roads[0].duplicate())
	var both := Inspector.inspect(data)
	_check(not Author.validate(data).is_empty(), "二重の道は試遊の検査で止まる")
	_check(Inspector.summary(both) == "誤り 1・注意 1" and both.any(func(issue: Dictionary) -> bool:
		return issue.route == "" and Inspector.severity_of(issue) == "error"), "注意だけのときも保存・試遊の誤りを拾い、両方を出す")
	data.roads.pop_back()
	faction.capital = "no_such_base"
	var missing := _faction_issues(Inspector.inspect(data), String(faction.id))
	_check(missing.size() == 1 and Inspector.severity_of(missing[0]) == "error", "見つからない本拠地は「誤り」")
	var plain := Inspector.new()
	plain.issues = [{"route": "", "id": "", "node": "", "severity": "error", "message": "保存・試遊の検査　名前がありません"}] as Array[Dictionary]
	root.add_child(plain)
	await process_frame
	var plain_list := plain.find_child("StrategyProjectIssues", true, false) as ItemList
	_check(not plain_list.get_item_tooltip(0).contains("ダブルクリック"), "移る先がない行には移り方を書かない")
	plain.queue_free()
	await process_frame
	print("作品の検査の重さと種類　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _faction_issues(found: Array[Dictionary], id: String) -> Array[Dictionary]:
	var picked: Array[Dictionary] = []
	for issue: Dictionary in found:
		if issue.route == "faction" and issue.id == id:
			picked.append(issue)
	return picked


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", label)
