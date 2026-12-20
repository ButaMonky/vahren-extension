# 編成の検索・並べ替えで選択や追加先の ID が変わらないことを確認する。
# 自作の兵種を使い、保存済みの編成や作品のファイルには触れない。
extends SceneTree

const Order := preload("res://scripts/test_battle_list_order.gd")
var passed := 0
var failed := 0


# 自動読込が済んでから UI の部品を作る。
func _initialize() -> void:
	_run.call_deferred()


# 失敗した条件が分かるように最後まで検査する。
func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗：", label)


# 項目選択と同じ信号を送る。
func _pick(choice: OptionButton, index: int) -> void:
	choice.select(index)
	choice.item_selected.emit(index)


# 戦場を読まずに候補一覧と選択の動作を試す。
func _run() -> void:
	var picker = load("res://scenes/test_battle_picker.tscn").instantiate()
	picker._font = SystemFont.new()
	picker._build()
	var panel: Control = picker.find_children("*", "MarginContainer", false, false)[0]
	panel.reparent(root, false)
	picker.units = {
		"z": {"name": "Alpha", "profile": {"level": 12, "stats": {"hp": 120, "attack": 4}}, "hp": 1},
		"b": {"name": "Beta", "level": 3, "hp": 30, "atk": 5},
		"a": {"name": "Beta", "level": 2, "hp": 30, "atk": 7},
		"c": {"name": "Echo"},
	}
	var before: Dictionary = picker.units.duplicate(true)
	picker._refresh_list()
	_check(picker._ids == ["a", "b", "c", "z"], "初期順")
	picker._list.select(1)
	_pick(picker._sort_field, 1)
	_check(picker._ids == ["z", "a", "b", "c"] and picker._selected_unit() == "b", "名前と同名の選択")
	_pick(picker._sort_direction, 1)
	_check(picker._ids == ["c", "a", "b", "z"], "名前の降順、同名なら ID 順")
	_pick(picker._sort_field, 2)
	_check(picker._ids == ["z", "b", "a", "c"], "Lv の降順、未設定は末尾")
	_pick(picker._sort_field, Order.labels().find("HP"))
	_check(picker._ids == ["z", "a", "b", "c"] and picker._list.get_item_text(0).begins_with("HP 120"), "詳細の HP を優先")
	_pick(picker._sort_field, Order.labels().find("攻撃"))
	_check(picker._ids == ["a", "b", "z", "c"], "attack と atk を同じ列で比較")
	picker._search.text = " bEtA "
	picker._refresh_list()
	_check(picker._ids == ["a", "b"] and picker._selected_unit() == "b", "名前の絞り込みと選択")
	picker._search.text = "Z"
	picker._refresh_list()
	_check(picker._ids == ["z"] and picker._selected_unit().is_empty(), "検索で隠れた行は追加しない")
	picker._search.text = ""
	picker._refresh_list()
	_pick(picker._sort_field, 0)
	_check(picker._sort_direction.selected == 0 and picker._ids == ["a", "b", "c", "z"], "初期順への復帰")
	_check(picker._selected_unit() == "b" and picker.units == before, "選択を復元、兵種辞書は変更しない")
	panel.free()
	picker.free()
	print("check_picker_list_order: 成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)
