extends "res://tests/editor_issue_1645_layer_view_menu.gd"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration":8.0, "layer_names":{"1":"会話","2":"背景"}, "layer_order":"free", "tracks":[
			{"id":"a","kind":"text","layer":1,"start":0.0,"end":3.0,"properties":{"text":"非表示の台詞"}},
			{"id":"b","kind":"audio","source":"res://assets/sounds/rain_loop.wav","layer":1,"start":3.0,"end":7.0},
			{"id":"c","kind":"text","layer":2,"start":0.0,"end":8.0,"properties":{"text":"霧の渡し場"}}]})
		board.select_track(0)
		board.seek(1.0)
		await _settle()
		var bar := board.find_child("StoryMainMenu", true, false)
		var edit := (bar.get_child(1) as MenuButton).get_popup()
		var layers := _sub(edit, "レイヤー操作")
		var toggle := "現在のレイヤーを表示/非表示"
		var duplicate := "現在のレイヤーを複製"
		var before := board.shot.duplicate(true)
		_choose(layers, toggle)
		_check(board.shot == before and not board.can_undo_edit(), "下見の変更は作品の履歴に入れない")
		_choose(layers, duplicate)
		await _settle()
		if board.shot.tracks.size() != 5:
			_check(false, "複製できない " + board.Cuts.validate(board.shot))
			quit(1)
			return
		var caption: String = board.shot.tracks[2].id
		var sound: String = board.shot.tracks[3].id
		var canvas: Control = board._canvas
		_check(canvas._preview_hidden == {"a":true,caption:true}, "元と複製先の字幕を隠す")
		_check(not canvas._preview_audio_enabled("b") and not canvas._preview_audio_enabled(sound), "両方消音")
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename()+"-small.png")
		_choose(layers, toggle)
		_check(canvas._preview_hidden == {caption:true} and canvas._preview_audio_enabled("b") and not canvas._preview_audio_enabled(sound), "元だけ表示と試聴に戻す")
		_check(board.undo_edit() and board.shot == before and canvas._preview_hidden.is_empty() and canvas._preview_muted.is_empty(), "取り消しで複製先だけ除外")
		_check(board.redo_edit() and canvas._preview_hidden == {caption:true} and canvas._preview_muted == {sound:true}, "やり直しても元の下見を維持")
		board.select_track(2)
		_choose(layers, duplicate)
		_check(board.shot.tracks.size() == 7 and canvas._preview_hidden.size() == 2, "複製をさらに複製")
		_check(board.restore_edit_history_position(0) and canvas._preview_hidden.is_empty(), "履歴先頭")
		_check(board.restore_edit_history_position(2) and canvas._preview_hidden.size() == 2 and canvas._preview_muted.size() == 2, "複数の履歴をまたいで復帰")
		board.restore_edit_history_position(1)
		board.select_track(2)
		_choose(layers, "現在のレイヤーを削除")
		board.select_track(2)
		_choose(layers, duplicate)
		_check(board.shot.tracks[3].id == caption and canvas._preview_hidden.is_empty(), "別の段の複製に同じIDを再利用")
		_check(board.restore_edit_history_position(1) and canvas._preview_hidden == {caption:true} and canvas._preview_muted == {sound:true}, "履歴を戻して元の複製の下見に復帰")
		_check(board.restore_edit_history_position(3) and canvas._preview_hidden.is_empty() and canvas._preview_muted.is_empty(), "同じIDの別の帯を隠さない")
		board.free()
	print("下見複製 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
