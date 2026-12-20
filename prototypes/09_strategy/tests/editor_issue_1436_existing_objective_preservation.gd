# 通常拠点の既存勝ち条件を開き、偽の欄で壊せないことを確認する。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Objectives := preload("res://scripts/battle_objectives.gd")
var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(description)


func _section(node: Node) -> VBoxContainer:
	if node is VBoxContainer and node.get_child_count() >= 4:
		var add := node.get_child(node.get_child_count() - 1) as Button
		if add != null and add.text == "＋ 勝ち条件を足す":
			return node
	for child: Node in node.get_children():
		var result := _section(child)
		if result != null:
			return result
	return null


func _run() -> void:
	root.size = Vector2i(1366, 768)
	var source: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	var base_id := String(source.bases[0].id)
	var before := [
		{"kind": "destroy", "object": "gate", "winner": "attack"},
		{"kind": "take", "point": "shrine", "seconds": 5, "range": 1, "winner": "attack"},
		{"kind": "hold", "area": "court", "seconds": 7, "winner": "defend"},
		{"kind": "defeat", "mark": "raider", "winner": "attack"},
	]
	source.bases[0][Objectives.BASE_FIELD] = before.duplicate(true)
	var editor := Editor.new()
	editor.initial_data = source
	root.add_child(editor)
	await process_frame
	editor.map_pressed(base_id, Vector2.ZERO)
	await process_frame
	var base: Dictionary = editor.doc.get_base(base_id)
	var items: Array = base.get(Objectives.BASE_FIELD, [])
	var panel := _section(editor._inspector)
	_check(panel != null and Objectives.clean(items) == before, "拠点を開いた直後は全条件が有効")
	if panel == null:
		quit(1)
		return
	var expected := [
		["物を壊す", "物：gate", "攻め側の勝ち"],
		["確保する", "地点：shrine", "攻め側の勝ち"],
		["区域を占領する", "区域：court", "守り側の勝ち"],
	]
	for index: int in 3:
		var row := panel.get_child(index)
		var columns := []
		for i: int in 3:
			var label := row.get_child(i) as Label
			columns.append("" if label == null else label.text)
		_check(columns == expected[index], "行%sの実際の種類・対象・勝利側を読み取り専用表示" % index)
		var old_edit := row.get_child(1) as LineEdit
		if old_edit != null and old_edit.editable:
			old_edit.text = "misleading-target"
			old_edit.text_changed.emit(old_edit.text)
	_check(items == before and Objectives.clean(items).size() == 4, "誤った入力へ進めず、戦闘に渡る4件は変わらない")
	var capture := OS.get_environment("VAHREN_OBJECTIVE_PRESERVATION_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		var scroll: Node = panel.get_parent()
		while scroll != null and not scroll is ScrollContainer:
			scroll = scroll.get_parent()
		if scroll is ScrollContainer:
			scroll.ensure_control_visible(panel)
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "通常の編集画面を描画して撮影")

	var normal := panel.get_child(3).get_child(1) as LineEdit
	_check(normal != null and normal.editable, "撃破の目印は引き続き編集できる")
	if normal != null:
		normal.text = "new-raider"
		normal.text_changed.emit(normal.text)
	_check(items[3].mark == "new-raider" and Objectives.valid_entry(items[3]), "撃破の目印を変えても有効")
	panel.get_child(4).pressed.emit()
	_check(items.size() == 5 and items[4].kind == "defeat", "既存の追加ボタンは撃破条件を作る")
	panel.get_child(4).get_child(3).pressed.emit()
	_check(items.size() == 4 and items[3].mark == "new-raider", "撃破条件の削除は選んだ行だけを外す")
	panel.get_child(2).get_child(3).pressed.emit()
	_check(items.size() == 3 and items.map(func(x): return x.kind) == ["destroy", "take", "defeat"], "撃破以外の条件も明示的に削除できる")
	# 実ファイルで有効な長い名称でも、欄の幅と削除操作を押し出さない。
	var long_target := "北の水門区域".repeat(20)
	items[0].object = long_target
	_check(Objectives.valid_entry(items[0]), "長い名称も戦闘条件として有効")
	editor.map_pressed(base_id, Vector2.ZERO)
	await process_frame
	panel = _section(editor._inspector)
	if panel != null:
		var target_label := panel.get_child(0).get_child(1) as Label
		_check(target_label != null and target_label.get_combined_minimum_size().x <= 256.0
			and target_label.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS
			and target_label.tooltip_text == "物：" + long_target, "長い名称だけ横幅を制限し全文をツールチップへ")
		var short_label := panel.get_child(1).get_child(1) as Label
		_check(short_label != null and short_label.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING
			and short_label.text == "地点：shrine", "短い名称は省略しない")
	print("ISSUE-1436 existing objectives checks=%s failures=%s" % [checks, failures])
	quit(int(failures > 0))
