extends "res://tests/editor_issue_1638_explorer_player.gd"

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var folder := ProjectSettings.globalize_path("user://位置-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(folder)
	var image := Image.create(40,40,false,Image.FORMAT_RGBA8)
	image.fill(Color.CORAL)
	var file := folder.path_join("夕日.png")
	_check(image.save_png(file)==OK,"静止画")
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration":5.0,"layer_order":"free","tracks":[]})
		var layout := board._panel_layout
		layout._set_open("media1",true)
		var panel: Control = layout._panels.media1
		panel.navigate(folder)
		await _settle()
		var line := board._timeline
		line.set_scale_level(18,0.0)
		await _settle()
		var source: Vector2 = panel.files.global_position+Vector2(50,24)
		var point := Vector2(line.pixel(2.005),line.HEADER+line.row_height*1.5)
		await _drag(source,line.global_position+point)
		_check(board.shot.tracks.size()==1,"素材一覧からドラッグ")
		if board.shot.tracks.size()!=1:
			board.free()
			continue
		var track: Dictionary = board.shot.tracks[0]
		print(point,track.layer,track.start,track.end)
		_check(track.layer==2 and track.start==2.0 and is_equal_approx(track.end,3.35),"Layer2 の120fに配置")
		_check(board.undo_edit() and board.shot.tracks.is_empty(),"1操作で戻す")
		_check(board.redo_edit() and board.shot.tracks[0].start==2.0,"配置をやり直す")
		await _settle()
		line._drop_data(point,{"cutscene_files":PackedStringArray([file])})
		await _settle()
		_check(board.shot.tracks.size()>=2 and board.shot.tracks[1].layer==2 and is_equal_approx(board.shot.tracks[1].start,3.35),"同じ位置を避ける")
		_check(Cuts.validate(board.shot).is_empty(),"配置結果")
		var fixed: Dictionary = board.shot.tracks[0].duplicate(true)
		fixed.layer = 2.0
		fixed.locked = true
		var added: Dictionary = track.duplicate(true)
		added.id = "added"
		var items: Array[Dictionary] = [added]
		var problem := preload("res://scripts/strategy/cutscene_media_position.gd").arrange(
			{"tracks":[fixed,added],"duration":8.0},items,{"layer":2,"at":0.0})
		_check(not problem.is_empty(),"鍵のある段へ追加しない")
		var gap := Vector2(line.pixel(1.505),point.y)
		line._drop_data(gap,{"cutscene_files":PackedStringArray([file])})
		await _settle()
		_check(board._current().start==1.5 and board._current().end==2.0,"次の帯までの30コマに収まる")
		_check(Cuts.validate(board.shot).is_empty(),"隙間配置の検証")
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if extent.x==1920 and not path.is_empty():
			var rect := Rect2i(line.global_position,Vector2(line.size.x,line.HEADER+line.row_height*4))
			root.get_texture().get_image().get_region(rect).save_png(path)
		_check(board.undo_edit() and board.shot.tracks.size()==2,"隙間への追加を取り消す")
		for sample in [[16,161],[20,41],[21,27],[27,5]]:
			line.set_scale_level(sample[0],0.0)
			line.scroll_to_time(0.0)
			var pos := Vector2(line.LABELS,line.HEADER+line.row_height*0.5)
			line._drop_data(pos,{"cutscene_files":PackedStringArray([file])})
			_check(is_equal_approx(board._current().end,sample[1]/60.0),"倍率別の尺 "+str(sample))
			_check(board.undo_edit(),"追加を取り消す")
		line.set_scale_level(18,0.0)
		line.scroll_to_time(0.0)
		await _settle()
		var early := Vector2(line.pixel(2.3/60.0),line.HEADER+line.row_height*0.5)
		var other := folder.path_join("朝日.png")
		_check(image.save_png(other)==OK,"二枚目の静止画")
		line._drop_data(early,{"cutscene_files":PackedStringArray([file,other])})
		_check(board.shot.tracks.size()==4,"二枚を配置")
		if board.shot.tracks.size()!=4:
			quit(1)
			return
		var first: Dictionary = board.shot.tracks[0]
		var second: Dictionary = board.shot.tracks[3]
		_check(first.start==2.0/60.0 and first.end==83.0/60.0,"83コマ目に画像を残さない")
		_check(second.layer==2 and second.end==first.end,"複数の静止画を連続する段に置く")
		_check(board.undo_edit(),"画像の組を取り消す")
		var sound := folder.path_join("無音.wav")
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate = 22050
		var samples := PackedByteArray()
		samples.resize(44100)
		wav.data = samples
		_check(wav.save_to_wav(sound)==OK,"音声素材")
		line._drop_data(Vector2(line.pixel(4.005),line.HEADER+line.row_height*1.5),
			{"cutscene_files":PackedStringArray([file,sound])})
		board.seek(1.0)
		for i in 300:
			if board._media_import_thread == null:
				break
			await process_frame
		_check(board._media_import_thread==null and board.shot.tracks.size()==4,"音声と画像の読込")
		if board.shot.tracks.size()==4:
			var still: Dictionary = board.shot.tracks[2]
			var audio: Dictionary = board.shot.tracks[3]
			_check(still.layer==2 and audio.layer==3 and is_equal_approx(still.start,4.7) and is_equal_approx(audio.start,4.7),"衝突回避後も時刻を揃える")
			_check(is_equal_approx(still.end,6.05) and is_equal_approx(audio.end,5.7) and is_equal_approx(board.shot.duration,6.05),"素材長を維持して尺を延長")
			_check(Cuts.validate(board.shot).is_empty(),"複数配置の検証")
			_check(board.undo_edit() and board.shot.tracks.size()==2 and board.shot.duration==5.0,"まとめて取り消し")
		layout._detach("timeline")
		await _settle()
		var win := line.get_window()
		win.size = Vector2i(1000,440)
		await _settle()
		var hover := InputEventMouseMotion.new()
		hover.position = line.global_position+Vector2(line.pixel(1.005),line.HEADER+line.row_height*3.5)
		win.push_input(hover,true)
		await _settle()
		win.files_dropped.emit(PackedStringArray([file]))
		await _settle()
		track = board._current()
		print("別窓 ",track.layer,track.start)
		_check(track.layer==4 and track.start==1.0,"分離窓でOSドロップ")
		layout._integrate("timeline")
		await _settle()
		board.free()
	print("素材の位置 成功 ",passed," 失敗 ",failed)
	quit(int(failed>0))
