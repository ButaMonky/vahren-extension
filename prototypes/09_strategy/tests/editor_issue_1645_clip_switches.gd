extends "res://tests/editor_issue_1645_band_menu.gd"

const LABELS := ["上のオブジェクトでクリッピング","クリッピングオブジェクト","カメラ制御の対象"]


func _state(board: Control, edit: PopupMenu, active: int) -> void:
	edit.about_to_popup.emit()
	for n in LABELS.size():
		var i := edit.get_item_index(41229+n)
		_check(not edit.is_item_disabled(i) and edit.is_item_checked(i) == (n == active),LABELS[n])
	var icons: Dictionary = board._inspector.switches
	_check(icons.size() == 3 and icons.camera.button_pressed == (active == 2) and icons.light.button_pressed == (active == 1),"設定見出しと一致")


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var base := {"id":"base","kind":"portrait","source":"res://library/共通/motions/temae_yarare_sample/face_ouch.png",
			"layer":1,"start":0.0,"end":3.0,"properties":{"x":960.0,"y":860.0,"scale":0.9}}
		var child := base.duplicate(true)
		child.merge({"id":"child","clip_base":"base","layer":2,"source":"res://library/共通/motions/temae_yarare_sample/face_blush.png"},true)
		board.edit_shot({"duration":4.0,"layer_order":"free","tracks":[base,child]})
		board._select_band(0,false)
		await _settle()
		var before := board.shot.duplicate(true)
		var bar := board.find_child("StoryMainMenu",true,false)
		var edit := (bar.get_child(1) as MenuButton).get_popup()
		_state(board,edit,2)
		var popup := await _open(board,1)
		popup.position = Vector2i(184,58)
		popup.set_focused_item(_index(popup,LABELS[0]))
		await _settle()
		for n in LABELS.size():
			var i := _index(popup,LABELS[n])
			_check(popup.is_item_checkable(i) and popup.is_item_checked(i) == (n == 0),"右クリックした帯の状態")
		_check(board.selected == 0,"開くだけでは選択しない")
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename()+"-small.png")
		await _press(popup,LABELS[0])
		_state(board,edit,-1)
		await _press(await _open(board,1),LABELS[2])
		_state(board,edit,2)
		edit.index_pressed.emit(edit.get_item_index(41229))
		_state(board,edit,0)
		await _press(await _open(board,1),LABELS[1])
		_state(board,edit,1)
		edit.index_pressed.emit(edit.get_item_index(41230))
		_state(board,edit,-1)
		board._inspector.toggle_heading("link")
		edit.index_pressed.emit(edit.get_item_index(41229))
		_state(board,edit,0)
		board._inspector.toggle_heading("camera")
		_state(board,edit,2)
		_check(not board._inspector.switches.link.button_pressed,"鎖は独立")
		board._select_band(0,true)
		edit.index_pressed.emit(edit.get_item_index(41229))
		_check(board._band_selection.size() == 2 and board._inspector.heading_active("upper",base) and board._inspector.heading_active("camera",child),"複数選択でも対象の1本だけ")
		board.select_track(1)
		_state(board,edit,2)
		# #1563 O1：切り替えは作品の "heading" にだけ保存し、ほかの値は変えない。
		var stripped := board.shot.duplicate(true)
		for track: Dictionary in stripped.tracks:
			track.erase("heading")
		_check(stripped == before and board.shot.tracks.any(func(track: Dictionary) -> bool: return track.has("heading")),"切り替えだけを作品に保存")
		board.select_track(-1)
		edit.about_to_popup.emit()
		_check(edit.is_item_disabled(edit.get_item_index(41229)),"未選択時は無効")
		board.free()
	print("クリッピング切替 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed > 0))
