extends "res://tests/editor_issue_1619_band_selection.gd"

const LayerMenu := preload("res://scripts/strategy/cutscene_layer_menu.gd")
const COMMANDS := ["オブジェクトを削除","オブジェクトを切り取り","オブジェクトをコピー","オブジェクトを複製","オブジェクトの長さを変更","オブジェクト名を変更","オブジェクトの表示・非表示"]


func _run() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920,1080)
	_board = Board.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_timeline = _board._timeline
	for grouped in [false,true]:
		for focus in [0,1]:
			for lock in [0,1]:
				await _case(grouped,focus,lock)
	_board.free()
	print("施錠と選択 成功 ",_passed," 失敗 ",_failed)
	quit(int(_failed>0))


func _case(grouped: bool, focus: int, lock: int) -> void:
	var tracks := []
	for i in 2:
		var track := {"id":["a","b"][i],"kind":"text","layer":i+1,"start":0.0,"end":5.0,"properties":{"text":"字幕"}}
		if grouped:
			track.band_group = "g"
		tracks.append(track)
	_board.edit_shot({"duration":8.0,"layer_order":"free","tracks":tracks})
	await process_frame
	await process_frame
	_timeline.set_scale_level(18)
	_timeline.scroll_to_time(0)
	_timeline.select_group_on_click = false
	await process_frame
	_click(_point(focus+1,1.0),false)
	_click(_point(1,1.0))
	_click(_point(2,1.0))
	var label := str([grouped,focus,lock])
	_check(_board.selected==focus and _board._command_band_ids(false).size()==2,label+" 2本選択")
	var menu := LayerMenu.build(_board,lock,lock+1)
	_check(menu.get_item_text(0)=="レイヤーのロック",label+" 段名メニュー")
	menu.index_pressed.emit(0)
	menu.free()
	var left: String = tracks[1-lock].id
	var ids := {} if grouped else {left:true}
	_state(ids,label)
	_check(_board.selected==(-1 if focus==lock else focus),label+" 設定対象")
	_check(_board.undo_edit() and _board._command_band_ids(false).size()==2 and _board.selected==focus,label+" 取り消し")
	_check(_board.redo_edit(),label+" やり直し")
	_state(ids,label+" 再適用")
	var before := _board.shot.duplicate(true)
	var history := _board.get_edit_history()
	_board._remove_bands(false)
	if grouped:
		_board._apply_object_name("変更禁止",_board.shot,_board.shot.tracks[1-lock])
		_check(_board._command_track().is_empty() and _board.shot==before,label+" 組の改名も禁止")
		_check(_board.shot==before and _board.get_edit_history()==history,label+" 組は削除されない")
	else:
		_check(_board.shot.tracks.size()==1 and _board.shot.tracks[0]==before.tracks[lock],label+" 未施錠のみ削除")
		if _board.shot==before:
			return
		_check(_board.undo_edit() and _board.shot==before,label+" 削除を戻す")
		_board._layer_action(1-lock,3,2-lock)
		_state({},label+" 全施錠")


func _state(ids: Dictionary, label: String) -> void:
	_check(_board._command_band_ids(false)==ids,label+" 操作対象")
	var bar := _board.find_child("StoryMainMenu",true,false)
	var edit := (bar.get_child(1) as MenuButton).get_popup()
	edit.about_to_popup.emit()
	for cmd in COMMANDS:
		var index := -1
		for i in edit.item_count:
			if edit.get_item_text(i)==cmd:
				index = i
				break
		_check(index>=0 and edit.is_item_disabled(index)==ids.is_empty(),label+" "+cmd)
