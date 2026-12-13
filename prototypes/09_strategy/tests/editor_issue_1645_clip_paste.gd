extends "res://tests/editor_issue_1645_align_bands.gd"

const RangeCut := preload("res://scripts/strategy/cutscene_range_cut.gd")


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
			"layer":2,"start":22.0/60,"end":28.0/60,"properties":{"x":960.0,"y":860.0,"scale":0.9}}
		var child := base.duplicate(true)
		child.merge({"id":"child","clip_base":"base","layer":3,"source":"res://library/共通/motions/temae_yarare_sample/face_blush.png"},true)
		var fixed := {"kind":"text","id":"fixed","layer":6,"start":30.0/60,"end":42.0/60,"properties":{"text":"残す帯"}}
		var head := {"kind":"text","id":"first","layer":1,"start":0.0,"end":11.0/60,"properties":{"text":"先頭"}}
		board.edit_shot({"duration":2.0,"layer_order":"free","tracks":[head,base,child,fixed]})
		await _settle()
		board._timeline._focus_layer(3)
		board._timeline.frame_range.anchor = 22
		board._timeline.frame_range.current = 27
		RangeCut.apply(board,"選択範囲を切り取り")
		_check(_frames(board) == [[0,10],[30,41]],"土台と子だけ切り取り")
		board.seek(41.0/60)
		board._paste_bands()
		await _settle()
		var tracks: Array = board.shot.tracks
		_check(_frames(board) == [[0,10],[41,46],[41,46],[30,41]],"最下段の手前に貼る")
		_check(tracks.size() == 4 and tracks[1].layer == 3 and tracks[2].layer == 4 and tracks[3].layer == 6,"指定段を維持")
		_check(tracks.size() == 4 and tracks[2].get("clip_base") == tracks[1].id and board.Cuts.validate(board.shot).is_empty(),"新しい土台に接続")
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename()+"-small.png")
		_check(board.undo_edit() and _frames(board) == [[0,10],[30,41]],"一括取り消し")
		_check(board.redo_edit() and board.shot.tracks[2].get("clip_base") == board.shot.tracks[1].id,"再実行で参照を維持")
		var piece := base.duplicate(true)
		piece.id = "piece"
		piece.split_group = "original"
		var top := child.duplicate(true)
		top.clip_base = "original"
		var stack := {"duration":2.0,"tracks":[piece,top]}
		var copies := board.BandClipboard.capture(stack,{"piece":true,"child":true})
		var result := board.BandClipboard.paste(stack,copies,1.0)
		_check(result.problem.is_empty() and result.shot.tracks[2].layer == 4 and result.shot.tracks[3].clip_base == result.shot.tracks[2].split_group,"元の組に割り込むときは分割土台ごと下へ")
		for overlap in [false,true]:
			var other := {"id":"other","layer":4,"kind":"text","properties":{"text":"別の帯"},
				"start":(35.0 if overlap else 1.0)/60,"end":(42.0 if overlap else 11.0)/60}
			board.edit_shot({"duration":2.0,"layer_order":"free","tracks":[head,base,child,other,fixed]})
			board._timeline._focus_layer(3)
			board._timeline.frame_range.anchor = 22
			board._timeline.frame_range.current = 27
			RangeCut.apply(board,"選択範囲を切り取り")
			var before := board.shot.duplicate(true)
			board.seek(41.0/60)
			board._paste_bands()
			await _settle()
			var after: Array = board.shot.tracks
			var at := 42 if overlap else 41
			var frames := _frames(board)
			_check(after.size() == 5 and after[1].layer == 3 and after[2].layer == 4 and after[2].get("clip_base") == after[1].id,"既存帯の段でも土台と子を維持")
			_check(frames.size() == 5 and frames[1] == [at,at+5] and frames[2] == frames[1],"重なるときだけ2本とも後ろへ %s" % [frames])
			_check(after.size() == 5 and after[3] == before.tracks[1] and after[4] == before.tracks[2],"既存帯を動かさない")
			if path and overlap:
				root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename()+"-small.png")
			_check(board.undo_edit() and board.shot == before,"既存帯のある段で一括取消")
		var old_base := base.duplicate(true)
		old_base.merge({"id":"old","layer":3,"start":1.0/60,"end":11.0/60},true)
		var old_child := child.duplicate(true)
		old_child.merge({"id":"old_child","clip_base":"old","layer":4,"start":1.0/60,"end":11.0/60},true)
		board.edit_shot({"duration":2.0,"layer_order":"free","tracks":[head,base,child,old_base,old_child,fixed]})
		board._timeline._focus_layer(3)
		board._timeline.frame_range.anchor = 22
		board._timeline.frame_range.current = 27
		RangeCut.apply(board,"選択範囲を切り取り")
		var prior := board.shot.duplicate(true)
		board.seek(41.0/60)
		board._paste_bands()
		await _settle()
		var paired: Array = board.shot.tracks
		_check(_frames(board) == [[0,10],[1,10],[41,46],[1,10],[41,46],[30,41]],"実機と同じ2組の配置 %s" % [_frames(board)])
		if paired.size() == 6:
			_check(paired[2].layer == 3 and paired[4].layer == 4 and paired[4].get("clip_base") == paired[2].id and paired[3] == old_child,"土台を組ごとに保持")
			_check(board._canvas._clip_groups.has(paired[2].id),"後の組を描画")
			if path:
				root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename()+"-small.png")
			board.seek(5.0/60)
			await _settle()
			_check(board._canvas._clip_groups.has("old") and not board._canvas._clip_groups.has(paired[2].id),"先の組に戻る")
			var conflict := board.shot.duplicate(true)
			conflict.tracks[2].start = 5.0/60
			_check(not board.Cuts.clipping_problem(conflict).is_empty(),"同時に描画する別の土台は挟めない")
			_check(board.undo_edit() and board.shot == prior,"2組目だけ取り消す")
			_check(board.redo_edit() and board.Cuts.validate(board.shot).is_empty(),"2組目を復元")
		var middle := {"kind":"text","id":"mid","layer":4,"start":1.0,"end":2.0,"properties":{"text":"間"}}
		old_base.merge({"start":0.0,"end":2.0},true)
		old_child.merge({"layer":5,"start":0.0,"end":1.0},true)
		board.edit_shot({"duration":2.0,"layer_order":"free","tracks":[old_base,middle,old_child]})
		board._settings_open = true
		board.select_track(2)
		await _settle()
		var valid := board.shot.duplicate(true)
		_check(board.Cuts.validate(valid).is_empty(),"境界だけが接する帯")
		board._commit_band_drag(2,Board.Timeline.BandHit.RIGHT_EDGE,PackedFloat64Array([0.0,1.5]),1.5)
		_check(board.shot == valid,"別の帯が間に入る端ドラッグを拒む")
		var field := board.find_child("StoryTrackEnd",true,false) as SpinBox
		if field:
			field.value = 1.5
		_check(field != null and field.value == 1.0 and board.shot == valid,"数値入力でも不正な延長を戻す")
		if field:
			var frames_field := field.get_meta("frames_field") as SpinBox
			frames_field.value = 90
			_check(frames_field.value == 60 and board._time_value(field) == 1.0,"フレーム入力の拒否後も正確な時刻を戻す")
			field.value = 0.75
		_check(board.shot.tracks[2].end == 0.75,"重ならない変更は受け付ける")
		board.free()
	print("クリップ貼付 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed > 0))
