# #842：効果を作る窓に内蔵の効果（毒・やけど など）を読むだけで並べ、複製して作れる。窓は画面の 85% に収まる。
extends SceneTree

const EffectWindow := preload("res://scripts/strategy/scenario_effect_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var stock := Loader.effects_for({})
	var scenario := {}
	var window := EffectWindow.new()
	window.scenario = scenario
	var edits := [0]
	window.edited.connect(func(): edits[0] += 1)
	root.add_child(window)
	window.popup_centered_clamped(Vector2i(820, 620), 0.85)
	await process_frame
	await process_frame
	var list := window.find_child("ScenarioEffectList", true, false) as ItemList
	var texts: Array[String] = []
	for i in list.item_count:
		texts.append(list.get_item_text(i))
	_check(texts.any(func(t: String) -> bool: return t.contains("内蔵の効果")), "作品の効果が無くても、一覧に「内蔵の効果」の見出しがある")
	_check(stock.has("poison") and texts.any(func(t: String) -> bool: return t.contains("（poison）")), "内蔵の毒（poison）が一覧に出る")
	_check(list.item_count == stock.size() + 1, "内蔵の効果が全部並ぶ（%d 件）" % stock.size())
	var copy := window.find_child("ScenarioEffectCopyStock", true, false) as Button
	_check(copy != null, "最初の内蔵の効果が選ばれ、［複製して作る］が出る")
	var remove := window.find_child("ScenarioEffectRemove", true, false) as Button
	_check(remove.disabled, "内蔵の効果は消せない")
	_check(window.find_child("ScenarioEffect_name", true, false) == null, "内蔵の効果には書き換えの欄を出さない（読むだけ）")
	var poison_row := -1
	for i in list.item_count:
		if String(list.get_item_metadata(i)) == "stock:poison":
			poison_row = i
	list.select(poison_row)
	list.item_selected.emit(poison_row)
	await process_frame
	copy = window.find_child("ScenarioEffectCopyStock", true, false) as Button
	copy.pressed.emit()
	await process_frame
	var defs: Dictionary = scenario.get("effect_defs", {})
	_check(defs.size() == 1 and edits[0] == 1, "複製すると作品の効果が1つ増える")
	var new_id: String = defs.keys()[0] if not defs.is_empty() else ""
	_check(new_id != "poison" and new_id.begins_with("poison") and String(defs[new_id].name).ends_with("の写し"), "IDは重ならない名前（%s）、名前は「〜の写し」" % new_id)
	_check(float(defs[new_id].get("duration_sec", 0)) == float(stock.poison.get("duration_sec", -1)), "値は内蔵の毒と同じ")
	_check(window.find_child("ScenarioEffect_name", true, false) != null, "写した効果はそのまま書き換えられる")
	_check(window.size.y <= 1080 * 0.85 + 1, "窓は画面の 85%% に収まる（高さ %d）" % window.size.y)
	window.queue_free()
	await process_frame
	print("効果を作る窓の内蔵の効果　成功 %d、失敗 %d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
		print("  ok  ", label)
	else:
		_failed += 1
		print("  NG  ", label)
	return ok
