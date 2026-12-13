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
		board.free()
	print("クリップ貼付 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed > 0))
