extends "res://tests/editor_issue_1621_band_groups.gd"

const GROUP_OPTION := "クリック時にオブジェクトのグループを選択(レイヤー)"
const Ruler := preload("res://scripts/strategy/cutscene_ruler_menu.gd")
const BandMenu := preload("res://scripts/strategy/cutscene_band_menu.gd")


func _settle() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw


func _index(menu: PopupMenu, label: String) -> int:
	for i in menu.item_count:
		if menu.get_item_text(i) == label:
			return i
	return -1


func _toggle(from_blank: bool) -> void:
	if from_blank:
		_board._open_add_menu(4, 1.0)
	else:
		Ruler.open(_timeline, 150)
	await _settle()
	var menu := _board.find_child("StoryAddObjectMenu" if from_blank else "StoryRulerMenu", true, false) as PopupMenu
	var options := menu.get_node(menu.get_item_submenu(_index(menu, "オプション"))) as PopupMenu
	var i := _index(options, GROUP_OPTION)
	_check(i >= 0 and options.is_item_checkable(i) and not options.is_item_disabled(i), "グループ選択の項目")
	_check(options.is_item_checked(i) == from_blank, "空白と時間目盛で設定共有")
	options.index_pressed.emit(i)
	menu.hide()
	await _settle()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		_board = Board.new()
		root.add_child(_board)
		_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_board.edit_shot({"duration":10.0, "layer_order":"free", "tracks":[
			{"id":"first","kind":"text","name":"見出し","band_group":"g","layer":1,"start":1.0,"end":5.0,"properties":{"text":"霧の渡し場"}},
			{"id":"second","kind":"text","name":"語り","band_group":"g","layer":2,"start":2.0,"end":4.0,"properties":{"text":"舟を待とう"}},
			{"id":"other","kind":"text","name":"背景説明","band_group":"g","layer":3,"start":6.0,"end":8.0,"properties":{"text":"夕方"}}]})
		_timeline = _board._timeline
		await _settle()
		var original := _board.shot.duplicate(true)
		_click(_point(1, 1.5), false)
		_check(_board._band_selection.size() == 3, "既定で組全体")
		await _settle()
		if path and extent.x == 1920:
			root.get_texture().get_image().save_png(path.get_basename() + "-group.png")
		await _toggle(true)
		_click(_point(1, 1.5), false)
		_check(_board._command_band_ids() == {"first":true}, "同じ帯を個別選択")
		_check(original == _board.shot and not _board.can_undo_edit(), "設定と選択は作品に影響しない")
		await _settle()
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		_click(_point(1, 1.5))
		_click(_point(2, 2.5))
		_check(_pair(), "Ctrlで1本ずつ追加")
		_click(_point(1, 1.5))
		_check(_board._command_band_ids() == {"second":true}, "Ctrlで1本だけ外す")
		_drag(_point(2, 2.5), _point(2, 3.5), false)
		_check(is_equal_approx(_track("second").start, 3.0) and _track("first").start == 1.0 and _track("other").start == 6.0, "1本だけ移動")
		_check(_board.undo_edit() and _board._command_band_ids() == {"second":true}, "個別選択を復元")
		_drag(_point(2, 4.0) - Vector2(1, 0), _point(2, 4.5), false)
		_check(_track("second").end > 4.3 and _board._band_selection == {"second":true}, "端を動かしても個別表示")
		var edge_menu := BandMenu.build(_board, 1)
		edge_menu.index_pressed.emit(_index(edge_menu, "コピー"))
		edge_menu.free()
		_check(_board._band_clipboard.size() == 1 and _board._band_clipboard[0].id == "second", "端操作後の右クリックコピーは1本")
		_key(KEY_DELETE, false, false)
		_check(_board.shot.tracks.size() == 2 and _track("second").is_empty(), "端操作後の削除は1本")
		_check(_board.undo_edit() and _board.undo_edit() and _track("second").end == 4.0, "端操作まで戻す")
		var popup := BandMenu.build(_board, 0)
		popup.index_pressed.emit(_index(popup, "コピー"))
		popup.free()
		_check(_board._band_clipboard.size() == 1 and _board._band_clipboard[0].id == "first", "非選択の帯から1本だけコピー")
		await _toggle(false)
		_check(_board._command_band_ids() == {"first":true}, "設定だけでは選択を増やさない")
		_timeline.grab_focus()
		_key(KEY_DELETE, false, false)
		_check(_board.shot.tracks.size() == 2 and _group("second") == "g" and _group("other") == "g", "選択した1本だけ削除")
		_check(_board.undo_edit(), "削除を戻す")
		_click(_point(2, 2.5), false)
		_check(_board._band_selection.size() == 3, "設定を戻して再選択")
		await _toggle(true)
		_board._layer_action(2, 3, 3)
		var locked := _board.shot.duplicate(true)
		_drag(_point(1, 1.5), _point(1, 2.5), false)
		_key(KEY_DELETE, false, false)
		_check(_board.shot == locked, "鍵がある組は分断しない")
		var aligned := original.duplicate(true)
		aligned.tracks[0].end = 4.0
		_board.edit_shot(aligned)
		await _settle()
		_drag(_point(2, 4.0) - Vector2(1, 0), _point(2, 4.5), false)
		_check(_track("second").end > 4.3 and _track("first").end == _track("second").end and _track("other").end == 8.0, "揃った端だけ連動")
		_check(_board._command_band_ids() == {"second":true}, "端を連動させた後も個別選択")
		_board.free()
	print("組のクリック 成功 %d 失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))
