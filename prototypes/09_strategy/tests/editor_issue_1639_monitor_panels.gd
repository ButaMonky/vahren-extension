# 実画面から色と環境情報を読み取る。
# 編集ログが作品に影響しないことを確認する。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
var failed := 0
var passed := 0


# ウィンドウ初期化を待つ。
func _initialize() -> void:
	_run.call_deferred()


# 分割と描画を待つ。
func _settle() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw


# 全項目を集計する。
func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗 ", label)


# 表示メニューからの開閉と一覧の行を確認する。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	var layout := board._panel_layout
	var panels: Dictionary = layout._panels
	var menu := (board.find_child("StoryPanelView", true, false) as MenuButton).get_popup()
	_check(panels.size() == 18 and layout.VIEW_ORDER.size() == 14, "14種類と素材4枠の配置")
	for id: String in panels:
		_check(layout._area_of(id) >= 0 and layout.VIEW_IDS.has(id) and layout.TITLES.has(id), "表示と配置 " + id)
	for i in menu.item_count:
		if menu.get_item_text(i) in ["ヒストグラム", "ログ表示", "システム情報"]:
			menu.id_pressed.emit(menu.get_item_id(i))
	await _settle()
	var graph: Control = panels.histogram
	var messages: Control = panels.log
	var info: Control = panels.system
	for item: Control in [graph, messages, info]:
		_check(item.is_visible_in_tree() and item.get_global_rect().end.x <= root.size.x, "画面内 " + str(item.name))
	_check(info.output.text.contains("[CPU]") and info.output.text.contains("[GPU]"), "環境を表示")
	board.add_short_text()
	await _settle()
	_check(not messages.lines.is_empty() and messages.output.text.contains(board.get_edit_history().labels.back()), "実際の操作を記録")
	var original := board.shot.duplicate(true)
	var count: int = board.get_edit_history().position
	messages._action(1)
	_check(messages.output.text.is_empty() and board.shot == original and board.get_edit_history().position == count, "台本を変えずログだけクリア")
	board.add_short_text()
	await create_timer(0.35).timeout
	await _settle()
	_check(graph.channels.size() == 4, "下見を集計")
	for bins: PackedInt32Array in graph.channels:
		var sum := 0
		for frequency in bins:
			sum += frequency
		_check(sum == 14400 and bins.count(0) < 255, "実画面の分布")
	var before: Array = graph.channels.duplicate(true)
	board._object_guide_mode.button_pressed = false
	await create_timer(0.4).timeout
	await _settle()
	_check(before == graph.channels, "選択ガイドの影響を受けない")
	layout._set_open("system", false)
	await _settle()
	_check(not info.is_processing(), "環境の更新停止")
	var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not capture.is_empty():
		root.get_texture().get_image().save_png(capture)
	layout._detach("histogram")
	await create_timer(0.35).timeout
	await _settle()
	_check(graph.get_window() != root and graph.channels.size() == 4, "別窓にも集計を表示")
	layout._set_open("preview", false)
	await create_timer(0.35).timeout
	await _settle()
	_check(graph.channels.is_empty(), "非表示の下見を集計しない")
	layout._integrate("histogram")
	layout._set_open("histogram", false)
	_check(not graph.is_processing(), "描画の更新停止")
	board.free()
	print("情報パネル 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
