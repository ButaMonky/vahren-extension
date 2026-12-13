extends "res://tests/editor_issue_1563_shortcut_settings.gd"

const Ops := preload("res://scripts/strategy/cutscene_common_ops.gd")


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	Ops.path = "user://frames_%d.cfg" % Time.get_ticks_usec()
	Shortcuts.path = Ops.path + ".keys"
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		board = Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await _settle()
		Shortcuts.save(Shortcuts.defaults())
		Ops.save({}, Ops.MOVES)
		_reset_shot()
		_key("PageDown")
		_check(roundi(board.time*60)==65,"既定の5コマ")
		_key("PageUp")
		_check(roundi(board.time*60)==60,"既定で戻る")
		Ops.open_dialog(board)
		await _settle()
		var dialog := board.get_node("StoryCommonOpsDialog") as ConfirmationDialog
		dialog.fields.A.text = "3f"
		dialog.fields.B.text = "0.5"
		dialog.fields.C.text = "7f"
		dialog.fields.D.text = "2"
		dialog.wheel.button_pressed = true
		var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
		if capture and extent.x == 1920:
			await _settle()
			root.get_texture().get_image().save_png(capture)
		dialog.confirmed.emit()
		await _settle()
		_check(Ops.enabled(Ops.WHEEL) and Ops.frame_step("A",60)==3,"設定画面から保存")
		var file := ConfigFile.new()
		_check(file.load(Ops.path)==OK and file.get_value("frames","A")=="3f","ファイルに保存")
		Ops._loaded = false
		Ops._moves = Ops.MOVES.duplicate()
		Ops.load_settings()
		_check(Ops.enabled(Ops.WHEEL) and Ops.frame_step("A",60)==3,"マウス設定と移動量の同時保存")
		_check(Ops.frame_step("B",60)==30 and Ops.frame_step("C",60)==7 and Ops.frame_step("D",60)==120,"秒とフレーム")
		Ops.open_dialog(board)
		await _settle()
		_check(dialog.fields.A.text=="3f","再表示")
		dialog.fields.A.text = "9f"
		dialog.get_cancel_button().pressed.emit()
		await _settle()
		_reset_shot()
		for pair in [["PageDown",63],["PageUp",60],["Right",61],["Left",60]]:
			_key(pair[0])
			_check(roundi(board.time*60)==pair[1],"取消後 "+str(pair))
		board._timeline.frame_range.jump_custom(board._timeline,"A",1)
		_check(roundi(board.time*60)==63,"メニューと同じ移動量")
		var map := Shortcuts.bindings()
		map["カスタムフレーム次移動A"] = ["F7","F8"]
		Shortcuts.save(map)
		_key("PageDown")
		_check(roundi(board.time*60)==63,"旧キーを解除")
		_key("F7")
		_key("F8")
		_check(roundi(board.time*60)==69,"主キーと予備キー")
		var custom := Shortcuts.defaults()
		custom["次のフレームに移動"] = ["J","PageDown"]
		custom["前のフレームに移動"] = ["H","PageUp"]
		Shortcuts.save(custom)
		Shortcuts.load_settings()
		_check(Shortcuts.conflicts(Shortcuts.bindings()).is_empty(),"移動量Aと旧予備キーの重複なし")
		_key("PageDown")
		_check(roundi(board.time*60)==72,"移動量Aの既定キー")
		_key("H")
		_check(roundi(board.time*60)==71,"独自キーは維持")
		custom["次のフレームに移動"] = ["J",""]
		custom["オブジェクトを分割"] = ["PageDown",""]
		Shortcuts.save(custom)
		Shortcuts.load_settings()
		_check(Shortcuts.conflicts(Shortcuts.bindings()).is_empty() and Shortcuts.matches("オブジェクトを分割",_event("PageDown")),"別操作に指定したキーを奪わない")
		board.free()
	for path in [Ops.path,Shortcuts.path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("移動量 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed>0))
