# 編成済みの味方・敵・部下を同じ兵種にし、数字の編集が他の行に漏れないかを調べる。
# 戦闘への引き渡しは別試験。ここでは詳細パネルと入力欄を実際に作る。
extends SceneTree

var passed := 0
var failed := 0
var picker: Node


# オートロードを待ってから編成画面の部品を作る。
func _initialize() -> void:
	_run.call_deferred()


# 失敗した条件を明記する。
func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗：", label)


# 編集対象のボタンを押して、確認窓に数値を入れる。
func _input_value(key: String, text: String, reset := false) -> void:
	var button := picker._profile.find_child("Edit_" + key, true, false) as Button
	if not is_instance_valid(button):
		_check(false, "編集ボタン " + key)
		return
	button.pressed.emit()
	var dialog := picker._profile.get_child(-1) as ConfirmationDialog
	var input := dialog.find_children("*", "LineEdit", true, false)[0] as LineEdit
	input.text = text
	input.caret_column = 1
	input.text_changed.emit(text)
	if text == "４5０":
		_check(input.text == "450" and input.caret_column == 1, "半角に変換して入力位置を保つ")
	if reset:
		dialog.custom_action.emit(&"reset")
	elif not dialog.get_ok_button().disabled:
		dialog.confirmed.emit()
	dialog.hide()
	await process_frame


# 表示元の兵種や別の部隊に触れず、個別の値と一行全体を元に戻せることを確かめる。
func _run() -> void:
	picker = load("res://scenes/test_battle_picker.tscn").instantiate()
	picker._font = SystemFont.new()
	picker._build()
	var panel: Control = picker.find_children("*", "MarginContainer", false, false)[0]
	panel.reparent(root, false)
	picker.units = {"one": {"name": "候補", "hp": 100, "atk": 5, "profile": {"level": 1, "stats": {"hp": 100, "attack": 5}}}}
	var source: Dictionary = picker.units.duplicate(true)
	var squad := {"leader": "one", "troops": [{"type": "one", "count": 2}]}
	var other := squad.duplicate(true)
	picker.teams = [[squad], [other]]
	picker._refresh_teams()
	picker._refresh_list()
	picker._list.select(0)
	picker._show_selected(0)
	_check(not picker._profile.find_child("Edit_hp", true, false), "追加前の候補は閲覧のみ")
	var row: TreeItem = picker._trees[0].get_root().get_first_child()
	row.select(0)
	_check(picker._ascii_digits("０１２３４５６７８９") == "0123456789", "全角数字10種")
	await _input_value("level", "１〇")
	_check(not squad.has("test_edit"), "数字以外は消さず不正値とする")
	await _input_value("level", "１００")
	_check(not squad.has("test_edit"), "上限超過は反映しない")
	await _input_value("level", "１５")
	await _input_value("hp", "４5０")
	_check(squad.get("test_edit") == {"level": 15, "stats": {"hp": 450}}, "味方の隊長に個別の値を保存")
	_check(row.get_text(0).contains("Lv15") and not other.has("test_edit"), "敵に影響しない")
	await _input_value("hp", "450", true)
	_check(squad.get("test_edit") == {"level": 15}, "HPだけを元に戻す")
	row.get_first_child().select(0)
	await _input_value("attack", "１２３")
	_check(squad.troops[0].get("test_edit") == {"stats": {"attack": 123}}, "部下の行だけ変更")
	picker._trees[1].get_root().get_first_child().select(0)
	await _input_value("hp", "777")
	_check(other.get("test_edit") == {"stats": {"hp": 777}}, "敵の同じ兵種に別の値を保存")
	for button: Button in picker._profile.find_children("*", "Button", true, false):
		if button.text == "初期化":
			button.pressed.emit()
			break
	_check(not other.has("test_edit") and squad.get("test_edit") == {"level": 15}, "敵の行のみ初期化")
	_check(picker.units == source, "元の定義は不変")
	await process_frame
	var before: Vector2 = picker._trees[0].global_position
	picker._refresh_teams()
	_check(picker._profile.visible and is_same(picker._profile_slot, other), "再構築後も敵の行を表示")
	picker._remove_row(1)
	await process_frame
	_check(picker._profile.visible and not picker._profile.find_child("Edit_hp",true,false), "削除後は閲覧のみ")
	picker._profile.hide()
	await process_frame
	await process_frame
	_check(before == picker._trees[0].global_position, "詳細を閉じても配置を維持")
	panel.free()
	picker.free()
	print("check_picker_edit_ui: 成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)
