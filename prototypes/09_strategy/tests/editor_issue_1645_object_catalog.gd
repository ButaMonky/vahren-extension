# 実寸比較1642/追加一覧2314/items.tsv の第2列と第3列をタブで結び、各行末を LF にした UTF-8。
extends "res://tests/editor_issue_1645_band_menu.gd"

const OWN := ["エコー", "残響", "音の高さ", "スクリプト(シーンチェンジ)", "マウスに合わせて動く"]
const EXPECTED_SHA := "29781c6144544784cff8056247d1b13d7d3ac53e53f18758b3668a391bae0c14"
const OUTPUTS := ["標準描画", "音声再生", "映像再生", "基本出力", "仮想バッファ出力"]
const Alias := preload("res://scripts/strategy/cutscene_alias.gd")
const Order := preload("res://scripts/strategy/cutscene_menu_order.gd")


func _run() -> void:
	var old_directory := Alias.directory
	var old_labels := Alias.label_file
	var old_prefix := Order.prefix
	var folder := "user://object_catalog_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	Alias.directory = folder
	Alias.label_file = folder.path_join("labels.cfg")
	Order.prefix = folder.path_join("menu_")
	_check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder)) == OK, "試験専用フォルダを作成")
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 10.0, "layer_order": "free", "tracks": []})
	await _settle()
	await _catalog(board)
	board.free()
	for file: String in [Alias.label_file, Order.file("object"), Order.file("object") + ".tmp"]:
		if FileAccess.file_exists(file):
			_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(file)) == OK, "試験用ファイルを削除")
	Alias.directory = old_directory
	Alias.label_file = old_labels
	Order.prefix = old_prefix
	_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(folder)) == OK, "試験専用フォルダを削除")
	print("オブジェクト追加一覧 成功 ", passed, " 失敗 ", failed)
	quit(int(failed > 0))


func _catalog(board: Control) -> void:
	var dialog := Order.open(board, "object")
	await _settle()
	_check(dialog.search.placeholder_text == "検索", "検索欄の案内")
	var tsv := ""
	var outputs := []
	var own := []
	for row in dialog.rows.get_children():
		var label: String = row.get_child(1).text
		# 実機に無い自前の項目（#2673 段階6f、作者の決定）は、実機との照合から外して別に確かめる。
		if label in OWN:
			own.append(label)
			continue
		tsv += label + "\t" + row.get_child(2).text + "\n"
		if label in OUTPUTS:
			outputs.append(label)
			_check(row.get_meta(&"menu_key", "") == "output:" + label, "出力の保存名 " + label)
	_check(outputs == OUTPUTS, "出力専用の5行が元の表示名で並ぶ")
	_check(dialog.rows.get_child_count() == 149 + OWN.size() and tsv.sha256_text() == EXPECTED_SHA, "実機2314の149行の項目名・ラベル・順序")
	_check(own == OWN, "自前の項目も一覧にある")
	var path := OS.get_environment("OBJECT_CATALOG_TSV")
	if not path.is_empty():
		var file := FileAccess.open(path, FileAccess.WRITE)
		_check(file != null, "比較用の一覧を開く")
		if file != null:
			file.store_string(tsv)
			file.close()
	path = OS.get_environment("OBJECT_CATALOG_PNG")
	if not path.is_empty():
		# 試験窓の余白を指し、一覧にツールチップが重ならない状態で撮影する。
		var motion := InputEventMouseMotion.new()
		motion.position = Vector2(5, 5)
		motion.global_position = motion.position
		dialog.push_input(motion, true)
		await _settle()
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(path) == OK, "初期画面を記録")
	var first := dialog.rows.get_child(0) as Control
	var next := dialog.search.get_parent().get_child(2) as Button
	_check(next.disabled and not first.get_child(3).visible, "空の検索と非編集中のラベル")
	first.get_child(2).grab_focus()
	await _settle()
	_check(first.get_child(3).visible and not dialog.rows.get_child(1).get_child(3).visible, "編集中の行だけ候補を表示")
	dialog.search.grab_focus()
	dialog.search.text_changed.emit("出力")
	await _settle()
	_check(not next.disabled and not first.get_child(3).visible, "検索一致で移動を有効化")
	dialog.search.text_changed.emit("該当しない名称")
	_check(next.disabled, "一致がない場合は移動を無効化")
	dialog.search.text_changed.emit("")
	for row in dialog.rows.get_children():
		var label: String = row.get_child(1).text
		if label in OUTPUTS:
			row.get_child(2).text = "試験\\" + label
			row.get_child(0).button_pressed = label != "標準描画"
	dialog.confirmed.emit()
	await _settle()
	_check(FileAccess.file_exists(Order.file("object")), "設定を保存")
	dialog = Order.open(board, "object")
	await _settle()
	var restored := []
	for row in dialog.rows.get_children():
		var label: String = row.get_child(1).text
		if label in OUTPUTS:
			if row.get_child(2).text == "試験\\" + label and row.get_child(0).button_pressed == (label != "標準描画"):
				restored.append(label)
	_check(restored == OUTPUTS, "開き直して出力5行のラベルと表示を復元")
	dialog.hide()
	var tree: Array = JSON.parse_string(FileAccess.get_file_as_string(Order.BLANK_MENU))
	var branches := 0
	for entry: Variant in tree:
		if entry is Array and entry[0] in Order.OBJECT_BRANCHES:
			branches += 1
			var items := Order.object_tree(entry[0], Alias.extend_tree(entry[0], entry[1]))
			var found := {}
			Alias._collect(items, found)
			for label: String in OUTPUTS:
				_check(not found.has(label) and not found.has("output:" + label), entry[0] + " に混ぜない " + label)
	_check(branches == Order.OBJECT_BRANCHES.size(), "空白側の全枝を確認")

	# 旧設定の先頭と非表示を維持し、新規項目だけを末尾へ追加する。
	var old_items := []
	for row in dialog.rows.get_children():
		var name: String = row.get_child(1).text
		if not name in OUTPUTS and not name in OWN:
			old_items.push_front({"name": name, "folder": "既存", "shown": false})
	var config := ConfigFile.new()
	config.set_value("menu", "items", old_items)
	_check(old_items.size() == 144 and config.save(Order.file("object")) == OK, "旧一覧を作成")
	dialog = Order.open(board, "object")
	await _settle()
	var previous := dialog.rows.get_child(0) as Control
	_check(previous.get_child(1).text == old_items[0].name and previous.get_child(2).text == "既存" and not previous.get_child(0).button_pressed, "旧設定の順序・ラベル・表示を保持")
	_check(dialog.rows.get_child_count() == 149 + OWN.size() and dialog.rows.get_child(144).get_child(1).text == OUTPUTS[0]
		and dialog.rows.get_child(149).get_child(1).text == OWN[0], "追加出力は旧設定の末尾、自前の項目はその後")
	dialog.hide()
