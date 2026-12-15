extends "res://tests/editor_issue_1645_ctrl_drag.gd"

const SplitDrag := preload("res://scripts/strategy/cutscene_split_drag.gd")
const Drop := preload("res://scripts/strategy/cutscene_lane_drop.gd")


func _audio() -> void:
	var source := {"id":"voice","kind":"audio","source":"voice.wav","layer":1,"start":1.0,"end":3.0,"source_in":0.25}
	source.keys = {"volume":[[0.0,0.2,"random",{"interval":0.25,"seed":12}],[2.0,0.8]]}
	var parts := Board.Cuts.split_track({"duration":5.0,"layer_order":"free","tracks":[source]},0,2.0,"tail")
	var scene: Dictionary = parts.shot
	var original := scene.duplicate(true)
	for first in [false,true]:
		var id := "voice" if first else "tail"
		var delta := 1.0 if first else -1.0
		var model := SplitDrag.prepare(scene,[id],delta)
		var moved := Board.KeyTools.translate_bands(model,[id],delta,{id:2})
		_check(scene==original and moved.problem.is_empty(), "音声の元データを維持 "+id)
		if not moved.problem.is_empty():
			continue
		var frames: Array = Board.Cuts.sample(moved.shot,2.5 if first else 1.5).audio
		_check(frames.size()==2 and frames[0].playback_id!=frames[1].playback_id,"再生ID "+id)
		for frame: Dictionary in frames:
			var prior: Dictionary = Board.Cuts.sample(original,1.5 if frame.id=="voice" else 2.5).audio[0]
			_check(frame.pose.volume==prior.pose.volume,"ランダム音量 "+frame.id)
			_check(is_equal_approx(frame.offset,0.75 if frame.id=="voice" else 1.75),"音の読み始め "+frame.id)
	_check(SplitDrag.prepare(scene,["tail"],0.25)==original,"重ならなければ連続再生")
	_check(SplitDrag.prepare(scene,["voice","tail"],0.25)==original,"両片の相対位置を維持")
	var reserved := {"id":"tail_overlap_1","kind":"text","layer":3,"start":0.0,"end":1.0}
	scene.tracks.append(reserved)
	_check(SplitDrag.prepare(scene,["tail"],-1.0).tracks[1].split_group!="tail_overlap_1","予約済みIDを避ける")
	reserved.clip_base = "voice"
	_check(SplitDrag.prepare(scene,["tail"],-1.0)==scene,"土台の参照を維持")
	_check(is_zero_approx(Drop.nearest_shift(scene,scene.tracks[1],2,-1.0)),"土台の案内も重なりを避ける")


func _run() -> void:
	_audio()
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	_board = Board.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_timeline = _board._timeline
	var parts := Board.Cuts.split_track({"duration":5.0,"layer_order":"free","tracks":[
		{"id":"A","name":"A","kind":"text","layer":1,"start":100.0/60,"end":180.0/60},
		{"id":"C","name":"C","kind":"text","layer":1,"start":220.0/60,"end":260.0/60},
		{"id":"D","name":"D","kind":"text","layer":2,"start":140.0/60,"end":180.0/60}]},0,140.0/60,"B")
	parts.shot.tracks[1].name = "B"
	for size in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = size
		root.content_scale_size = size
		await process_frame
		_board.edit_shot(parts.shot.duplicate(true))
		await process_frame
		await process_frame
		_timeline.set_scale_level(18)
		_timeline.scroll_to_time(0)
		_board.seek(140.0/60)
		await process_frame
		var before := _board.shot.duplicate(true)
		var grab := _point(1,160.0/60)
		_click(_point(1,240.0/60),false)
		_click(grab)
		_click(_point(2,160.0/60))
		_button(grab,true,false)
		var dest := _point(2,120.0/60)
		_motion(dest,false)
		_check(roundi(_timeline._group_plan.get("shift",0.0)*60)==-40 and _board.shot==before,"複数の案内")
		await _capture(size.y,"drag")
		_button(dest,false,false)
		await process_frame
		_check(_position("A",1,100) and _position("B",2,100) and _position("D",3,100),"同時刻の3段")
		var after := _board.shot.duplicate(true)
		_check(Board.Cuts.validate(after).is_empty() and after.tracks[Board.KeyTools.track_index(after,"B")].split_group!="A","再生IDの独立")
		_check(after.tracks[Board.KeyTools.track_index(after,"B")].motion_origin_id=="A","補間基準の維持")
		await _capture(size.y,"drop")
		_check(_board.undo_edit() and _board.shot==before,"取消で分割元を復元")
		_check(_board.redo_edit() and _board.shot==after,"やり直しても同じID")
	_board.free()
	print("別段の重ね合わせ 成功 ",_passed," 失敗 ",_failed)
	quit(int(_failed>0))


func _capture(height: int, tag: String) -> void:
	await RenderingServer.frame_post_draw
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not path.is_empty():
		var rect := Rect2i(_timeline.global_position,Vector2i(435,132))
		root.get_texture().get_image().get_region(rect).save_png(path.replace(".png","-%d-%s.png"%[height,tag]))
