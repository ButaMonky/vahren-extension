# テスト編成で実際に Tree にマウス入力を送る。
# 編成表と表示の両方を確かめ、押した行以外が消えたときも検出する。
extends SceneTree

var passed := 0
var failed := 0


# Bridge の準備後に編成画面を開く。
func _initialize() -> void:
	_run.call_deferred()


# 失敗した条件を記録して試験を続ける。
func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗：", label)


# Tree 内の座標を画面上の座標に変換して、押下と解放を送る。
func _click(tree: Tree, point: Vector2, button := MOUSE_BUTTON_RIGHT) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.pressed = down
		event.position = tree.get_global_transform_with_canvas() * point
		event.global_position = event.position
		root.push_input(event, true)
	await process_frame
	await process_frame


# 保存済みの編成を使わず、同じ構成で両軍の操作を試す。
func _run() -> void:
	root.size = Vector2i(1800, 900)
	var picker = load("res://scenes/test_battle_picker.tscn").instantiate()
	# 編成の UI だけを取り付け、保存済み編成の復元や戦場の先読みを避ける。
	picker._font = SystemFont.new()
	picker._build()
	var panel: Control = picker.find_children("*", "MarginContainer", false, false)[0]
	panel.reparent(root, false)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	picker.teams = [[{"leader": "a", "troops": [{"type": "b", "count": 2}, {"type": "c", "count": 1}]},
		{"leader": "d", "troops": []}], [{"leader": "e", "troops": []}]]
	picker._refresh_teams()
	await process_frame
	await process_frame
	var left: Tree = picker._trees[0]
	var right: Tree = picker._trees[1]
	var row := left.get_root().get_first_child()
	await _click(left, left.get_item_area_rect(row).get_center(), MOUSE_BUTTON_LEFT)
	_check(left.get_selected() == row and picker.teams[0].size() == 2, "左クリックは選ぶだけ")
	await _click(left, Vector2(30, left.size.y - 12))
	_check(picker.teams[0].size() == 2, "空白は外さない")
	await _click(left, left.get_item_area_rect(row.get_first_child()).get_center())
	var troops: Array = picker.teams[0][0].troops
	_check(troops.size() == 1 and troops[0].type == "c", "別の行が選択済みでも押した部下だけ外す")
	row = left.get_root().get_first_child()
	_check(row.get_child_count() == 1, "部下の表示も更新")
	await _click(left, left.get_item_area_rect(row).get_center(), MOUSE_BUTTON_LEFT)
	await _click(left, left.get_item_area_rect(row).get_center())
	_check(picker.teams[0].size() == 1 and picker.teams[0][0].leader == "d", "選択済みの隊長を部隊ごと外す")
	await _click(right, right.get_item_area_rect(right.get_root().get_first_child()).get_center())
	_check(picker.teams[1].is_empty() and right.get_root().get_child_count() == 0, "敵の最後の部隊を外す")
	panel.free()
	picker.free()
	print("check_picker_remove: 成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)
