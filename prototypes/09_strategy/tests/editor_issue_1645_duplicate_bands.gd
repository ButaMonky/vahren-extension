extends "res://tests/editor_issue_1619_band_selection.gd"

# 実機の配置は0起算の段、開始、最終表示の順。選択順ごとの複製先頭段は1起算。
const CASES := [
	[[[0, 40, 99], [0, 140, 199], [0, 240, 299], [1, 80, 159], [2, 190, 269], [3, 300, 379]], {"a": [3], "b": [4], "c": [2], "d": [3], "e": [4], "f": [5], "ab": [4], "ad": [3], "ae": [3], "cf": [4], "bd": [4], "af": [4], "da": [3], "abc": [4], "abcd": [4], "abcdef": [4]}],
	[[[0, 40, 79], [0, 200, 239], [1, 100, 139], [2, 240, 279], [3, 60, 99], [5, 300, 359]], {"a": [2], "b": [2], "ab": [3], "ac": [2], "ad": [3], "ae": [5], "af": [6], "bd": [3], "be": [4], "bf": [6], "cf": [6], "df": [6], "ef": [6], "ba": [3], "da": [3], "ce": [4], "abe": [5]}],
	[[[0, 40, 79], [1, 200, 239], [2, 100, 139], [3, 40, 79], [4, 170, 199], [5, 300, 359]], {"ab": [2], "ac": [3], "bc": [3], "bd": [4], "be": [5], "ce": [5], "ae": [5], "abc": [3], "acd": [5], "cde": [5], "bcd": [4], "ef": [6]}],
	[[[0, 40, 79], [1, 200, 239], [2, 200, 239], [3, 40, 79], [4, 170, 199], [5, 300, 359]], {"ab": [3, 5], "ac": [3, 5], "bc": [4, 6], "bd": [4, 5], "abc": [3, 5], "acd": [5, 6], "abcd": [5, 7], "ba": [3, 5]}],
	[[[0, 40, 79], [1, 100, 139], [2, 160, 199], [3, 220, 259], [4, 280, 319], [5, 340, 379]], {"ac": [3, 4], "ad": [4, 5], "af": [6, 7], "bd": [4, 5], "ce": [5, 6], "df": [6, 7], "bf": [6, 7], "de": [5, 6], "abc": [3, 4], "abcdef": [6, 7], "fa": [6, 7]}],
	[[[0, 40, 79], [0, 200, 239], [1, 100, 139], [2, 90, 129], [3, 120, 150], [5, 340, 379]], {"ab": [5, 6], "ba": [5, 6], "ae": [4, 5], "af": [6, 7], "ef": [6, 7], "df": [6, 7], "acf": [6, 7], "bce": [4, 5]}]
]


func _scene(items: Array) -> Dictionary:
	var tracks := []
	for i in items.size():
		var row: Array = items[i]
		var id := "abcdef"[i]
		tracks.append({"id":id, "kind":"text", "layer":row[0]+1, "start":row[1]/60.0, "end":(row[2]+1)/60.0,
			"properties":{"text":id}})
	return {"duration":10.0,"layer_order":"free","tracks":tracks}


# 元の設定、相対段差、時刻と複製後の設定対象を全件照合する。
func _compare(items: Array, cases: Dictionary) -> void:
	for key: String in cases:
		var shot := _scene(items)
		var ids := {}
		for id in key:
			ids[id] = true
		var primary := key[0]
		for pass_index in cases[key].size():
			var top: int = cases[key][pass_index]
			var result := Board.BandClipboard.duplicate_bands(shot, ids, primary, pass_index > 0)
			if not result.problem.is_empty():
				_check(false, key + result.problem)
				continue
			var valid: bool = result.ids.size() == key.length() and result.shot.tracks.size() == shot.tracks.size()+key.length()
			var start_layer := 100
			for id in key:
				start_layer = mini(start_layer, items["abcdef".find(id)][0])
			var found := {}
			for track: Dictionary in result.shot.tracks:
				if not result.ids.has(track.id):
					continue
				var name: String = track.properties.text
				found[name] = true
				var original: Array = items["abcdef".find(name)]
				valid = valid and track.layer == top + original[0] - start_layer
				valid = valid and track.start == original[1]/60.0 and track.end == (original[2]+1)/60.0
				valid = valid and (track.id == result.primary) == (name == key[0])
			_check(valid and found.size() == key.length() and Array(key.split("")).all(func(id): return found.has(id)), str([key,top,pass_index]))
			shot = result.shot
			ids = result.ids
			primary = result.primary


func _check_stack() -> void:
	var base := {"id":"base","kind":"portrait","source":"res://library/共通/motions/temae_yarare_sample/face_ouch.png",
		"layer":1,"start":0.0,"end":1.0,"properties":{"x":960.0,"y":860.0,"scale":0.9}}
	var child := base.duplicate(true)
	child.merge({"id":"child","clip_base":"base","layer":3},true)
	var fixed := {"kind":"text","id":"fixed","layer":5,"start":0.0,"end":1.0,"properties":{"text":"字幕"}}
	var shot := {"duration":2.0,"layer_order":"free","tracks":[base,child,fixed]}
	var result := Board.BandClipboard.duplicate_bands(shot, {"base":true,"child":true}, "child", false)
	_check(result.problem.is_empty() and result.shot.tracks[3].layer == 6 and result.shot.tracks[4].layer == 8
		and result.shot.tracks[4].clip_base == result.shot.tracks[3].id, "字幕をまたぐ候補を避け土台と子を組で複製")
	var locked := _scene([[98,0,59]])
	locked.layer_locks = {"100":true}
	result = Board.BandClipboard.duplicate_bands(locked, {"a":true}, "a", false)
	_check(result.problem.is_empty() and result.shot.tracks[1].layer == 101, "鍵付きの100段目を避ける")


func _run() -> void:
	_check_stack()
	for sample in CASES:
		_compare(sample[0],sample[1])
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920,1080)
	_board = Board.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_board.edit_shot(_scene(CASES[4][0]))
	_board.select_track(-1)
	_timeline = _board._timeline
	await process_frame
	await process_frame
	_timeline.set_scale_level(18)
	_timeline.scroll_to_time(0)
	await process_frame
	_click(_point(1,24.0/60),false)
	_click(_point(3,180.0/60))
	_click(_point(1,60.0/60))
	var before := _board.shot.duplicate(true)
	var at := _board.time
	var cursor := _board._layer_cursor
	_key(KEY_D,true)
	_check(_board._current().get("layer") == 5 and _board._band_selection.size() == 2, "Ctrl+Dで先に選んだcの複製を開く")
	_check(_board.time == at and _board._layer_cursor == cursor and _board.shot.duration == before.duration, "時刻・段カーソル・長さを維持")
	var once := _board.shot.duplicate(true)
	await process_frame
	await RenderingServer.frame_post_draw
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	if path:
		root.get_texture().get_image().save_png(path)
	var bar := _board.find_child("StoryMainMenu",true,false)
	bar.actions["オブジェクトを複製"].call()
	_check(_board._current().get("layer") == 6 and _board.shot.tracks.size() == 10, "編集メニューで連続複製")
	_check(_board.undo_edit() and _board.shot == once, "二度目を取消")
	_check(_board.undo_edit() and _board.shot == before and _board._current().is_empty(), "初回を取消")
	_check(_board.redo_edit() and _board.shot == once, "初回を復元")
	_timeline.grab_focus()
	_key(KEY_D,true)
	_check(_board._current().get("layer") == 6, "復元後も連続で配置")
	_board.free()
	print("同時刻複製 成功 ",_passed," 失敗 ",_failed)
	quit(int(_failed > 0))
