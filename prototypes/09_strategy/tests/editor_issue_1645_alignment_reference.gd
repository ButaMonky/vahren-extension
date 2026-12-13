extends "res://tests/editor_issue_1619_band_selection.gd"

const Align := preload("res://scripts/strategy/cutscene_band_alignment.gd")
const ORIGINAL := [[40,99],[140,199],[240,299],[80,159],[190,269]]
const LAYERS := [1,1,1,2,3]

# 2.1.21aの保存結果。選択順・操作番号・変わった帯の両端（終了を含む）。
const CASES := [
	["ad",0,{"a":[80,99]}], ["da",0,{"d":[40,159]}],
	["ade",0,{"a":[99,99],"d":[159,159]}], ["eda",0,{"d":[40,159],"e":[40,269]}],
	["da",1,{"d":[80,99]}], ["dba",1,{"d":[80,199]}], ["dab",1,{"d":[80,199]}],
	["abd",1,{"b":[140,159]}], ["daec",1,{"d":[80,299],"e":[190,299]}],
	["da",2,{"d":[40,99]}], ["dba",2,{"d":[40,199]}], ["abd",2,{"a":[80,139]}],
	["daec",2,{"d":[40,299],"e":[40,299]}],
	["da",3,{"d":[40,119]}], ["dab",3,{"b":[100,159],"d":[40,119]}],
	["daec",3,{"b":[100,159],"c":[160,219],"d":[40,119],"e":[40,119]}],
	["da",4,{"d":[20,99]}], ["dba",4,{"a":[80,139],"d":[120,199]}],
	["daec",4,{"a":[120,179],"b":[180,239],"d":[220,299],"e":[220,299]}],
	["ac",5,{"a":[40,126],"b":[127,213],"c":[214,299]}],
	["acde",5,{"a":[40,126],"b":[127,213],"c":[214,299]}],
]


func _frames() -> Array:
	var result := []
	for t in _board.shot.tracks:
		result.append([roundi(t.start*60),roundi(t.end*60)-1])
	return result


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	_board = Board.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tracks := []
	for i in ORIGINAL.size():
		var id := "abcde"[i]
		tracks.append({"id":id,"kind":"text","layer":LAYERS[i],"start":ORIGINAL[i][0]/60.0,
			"end":(ORIGINAL[i][1]+1)/60.0,"properties":{"text":id}})
	_timeline = _board._timeline
	var bar := _board.find_child("StoryMainMenu",true,false)
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		_board.edit_shot({"duration":6.0,"layer_order":"free","tracks":tracks.duplicate(true)})
		await process_frame
		await process_frame
		_timeline.set_scale_level(18)
		_timeline.scroll_to_time(0)
		await process_frame
		for sample in CASES:
			_board.select_track(-1)
			_click(_point(1,12.0/60),false)
			for id in sample[0]:
				var i := "abcde".find(id)
				_click(_point(LAYERS[i],(ORIGINAL[i][0]+20)/60.0))
			var expected := ORIGINAL.duplicate(true)
			for id: String in sample[2]:
				expected["abcde".find(id)] = sample[2][id]
			var label: String = Align.COMMANDS.keys()[sample[1]]
			var before := _board.shot.duplicate(true)
			bar.actions[label].call()
			_check(_frames() == expected, str([sample,label,_frames()]))
			_check(_board._band_selection.size() == sample[0].length() and _board._current().is_empty(),"選択と設定欄を維持")
			_check(_board.undo_edit() and _board.shot == before, "間の帯も取消")
		_board._select_preview_objects(PackedStringArray(["a","d","e"]),"b")
		_board._open_band_menu(0)
		await process_frame
		await process_frame
		var popup := _board.find_child("StoryBandMenu",true,false) as PopupMenu
		for i in popup.item_count:
			if popup.get_item_text(i) != "整列":
				continue
			var sub := popup.get_node(popup.get_item_submenu(i)) as PopupMenu
			for j in sub.item_count:
				if sub.get_item_text(j) == "オブジェクトの開始点を揃える":
					sub.index_pressed.emit(j)
		popup.hide()
		_check(_frames() == [[40,99],[140,199],[240,299],[40,159],[40,269]], "右クリックしたaが基準")
		_check(_board.undo_edit() and _frames()==ORIGINAL and _board.redo_edit() and _frames()[4][0]==40,"右クリックの再実行")
		await process_frame
		await RenderingServer.frame_post_draw
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if path and extent.x == 1920:
			root.get_texture().get_image().save_png(path)
	_board.free()
	print("整列の基準 成功 ",_passed," 失敗 ",_failed)
	quit(int(_failed > 0))
