extends SceneTree
# #1340：人材を選んでいないとき、出撃・移動・兵を補充が使えない理由を画面に出す。
const StrategyData := preload("res://scripts/strategy/strategy_data.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var bridge := root.get_node("Bridge")
	var core = StrategyData.make_core()
	core.new_game(42)
	core.turn_index = core.turn_order.find(core.player_faction())
	bridge.core = core
	var ui: Control = load("res://scenes/strategy.tscn").instantiate()
	root.add_child(ui)
	ui.set_process(false)
	await process_frame
	var base := ""
	for bid: String in core.base_order:
		if core.bases[bid]["owner"] == core.player_faction() and not core.persons_in(bid, core.player_faction()).is_empty():
			base = bid
			break
	ui.selected_base = base
	ui._refresh()
	var ids := ["attack", "move", "hire"]
	for id: String in ids:
		var b: Button = ui.buttons[id]
		_check(b.disabled and not b.tooltip_text.is_empty(), "%s: 人材未選択で無効かつ理由つき" % id)
	_check("人材一覧" in ui.hint.text and "人材" in ui.buttons["hire"].tooltip_text, "案内行と補充の理由に人材一覧が出る")
	_check(ui.buttons["attack"].tooltip_text != ui.buttons["hire"].tooltip_text, "操作別の理由になっている")
	var pid: String = core.persons_in(base, core.player_faction())[0]["id"]
	for i in ui.person_list.item_count:
		if String(ui.person_list.get_item_metadata(i)) == pid:
			ui.person_list.select(i, false)
	ui._refresh_buttons()
	for id: String in ids:
		_check(not ui.buttons[id].disabled and ui.buttons[id].tooltip_text.is_empty(), "%s: 人材を選ぶと有効" % id)
	core.persons[pid]["acted"] = true
	ui._refresh_buttons()
	_check("行動" in ui.buttons["attack"].tooltip_text and "行動" in ui.buttons["move"].tooltip_text, "行動済みの理由が出る")
	_check(ui.buttons["hire"].tooltip_text.is_empty(), "補充は行動済みでも使える（規則は変えない）")
	# #1339：内政（拠点）は人材を選ばなくても自勢力の拠点なら使える。
	var db: Button = ui.buttons["dom_base"]
	_check(not db.disabled and db.tooltip_text.is_empty(), "内政(拠点): 自勢力の拠点で有効・理由なし")
	for bid: String in core.base_order:
		if core.bases[bid]["owner"] != core.player_faction():
			ui.selected_base = bid
			ui._refresh_buttons()
			_check(db.disabled and "自勢力の拠点" in db.tooltip_text, "内政(拠点): %s（%s）で無効かつ理由つき" % [bid, core.bases[bid]["owner"]])
			if core.bases[bid]["owner"] == "":
				break
	bridge.core = null
	ui.free()
	await process_frame
	print("戦略命令の理由表示　成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _check(ok: bool, failure: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + failure)
