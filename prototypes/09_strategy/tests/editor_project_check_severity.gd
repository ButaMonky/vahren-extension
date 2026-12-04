# 作品の検査の使いやすさ（#588 前半）：誤りと注意・種類の表示、件数、絞り込み。
extends SceneTree

const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")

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
	_check(list.item_count == 3 and list.get_item_text(0).begins_with("［誤り］拠点「水路」")
		and list.get_item_text(2).begins_with("［注意］演出："), "各行に重さと種類を出す（文が種類で始まるなら重ねない）")
	_check(list.get_item_custom_fg_color(0) != list.get_item_custom_fg_color(2), "誤りと注意で色を変える")
	filter.select(2)
	filter.item_selected.emit(2)
	_check(list.item_count == 1 and list.get_item_text(0).contains("音が途中"), "注意だけに絞り込める")
	filter.select(1)
	filter.item_selected.emit(1)
	_check(list.item_count == 2, "誤りだけに絞り込める")
	list.item_activated.emit(1)
	_check(jumped.size() == 1 and jumped[0].id == "p1", "絞り込んだ一覧でも、ダブルクリックした行の場所へ移る")
	await process_frame
	print("作品の検査の重さと種類　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", label)
