# AviUtl2の押下中の矢印キー操作を確認する。
# 帯の本体、開始端、終了端に同じ入力を送り、保存される時刻と段を比較する。
extends "res://tests/editor_issue_1645_layer_snap.gd"


# タイムラインにフォーカスがある状態でキー入力を送る。
func _arrow(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)


# 実機の100～139フレームは開発版では終了境界140になる。
func run() -> void:
	root.mode = Window.MODE_WINDOWED
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration":40.0, "layer_order":"free", "tracks":[
		{"id":"a","kind":"text","layer":1,"start":100.0/60,"end":140.0/60,"properties":{"text":"船着き場"}}]})
	board.select_track(0)
	await _settle()
	var line := board._timeline
	for extent in [Vector2i(1920,1080), Vector2i(1366,768)]:
		root.size = extent
		await _settle()
		line.set_scale_level(18)
		line.scroll_to_time(0.0)
		await _settle()
		for frame in [120,100,139]:
			for sample in [
				[[KEY_RIGHT],0,0,1,0], [[KEY_LEFT],0,0,-1,0], [[KEY_DOWN],0,0,0,1], [[KEY_UP],0,0,0,0],
				[[KEY_RIGHT,KEY_RIGHT,KEY_RIGHT],0,0,3,0], [[KEY_RIGHT],8,0,9,0], [[KEY_RIGHT],0,8,8,0],
				[[KEY_DOWN,KEY_RIGHT],0,0,1,1], [[KEY_RIGHT,KEY_LEFT],0,0,0,0]]:
				board.seek(22.0/60)
				var point := Vector2(line.pixel(frame / 60.0),row_y(board,"a"))
				button(line,point,true)
				if sample[1]:
					point.x += sample[1]
					move(line,point)
				for key in sample[0]:
					_arrow(key)
				if sample[2]:
					point.x += sample[2]
					move(line,point)
				var tag := str([extent.x,frame,sample])
				check(not board.can_undo_edit(), "解放前の履歴 " + tag)
				if path and frame == 120 and sample[4] and sample[3]:
					await _settle()
					root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
				button(line,point,false)
				var track := band(board,"a")
				var first: int = 100 if frame == 139 else 100 + sample[3]
				var last: int = 140 if frame == 100 else 140 + sample[3]
				var layer: int = 1 + sample[4] if frame == 120 else 1
				check(is_equal_approx(track.start,first/60.0) and is_equal_approx(track.end,last/60.0) and track.layer == layer, "位置 " + tag)
				check(Board.Cuts.sample(board.shot, first/60.0).texts.size() == 1, "開始フレーム表示 " + tag)
				check(Board.Cuts.sample(board.shot, last/60.0).texts.is_empty(), "終了境界で非表示 " + tag)
				check(is_equal_approx(board.time,22.0/60), "再生位置 " + tag)
				if layer != 1 or sample[3]:
					check(board.undo_edit() and not board.can_undo_edit(), "一度で戻る " + tag)
				else:
					check(not board.can_undo_edit(), "変更なし " + tag)
		var left := Vector2(line.pixel(100.0/60),row_y(board,"a"))
		button(line,left,true)
		_arrow(KEY_DOWN)
		move(line,left+Vector2.RIGHT)
		button(line,left+Vector2.RIGHT,false)
		check(not board.can_undo_edit(), "端の上下では1px移動を開始しない")
		var body := Vector2(line.pixel(2.0), row_y(board,"a"))
		button(line,body,true)
		_arrow(KEY_RIGHT)
		_arrow(KEY_ESCAPE)
		check(line._band_id.is_empty() and not board.can_undo_edit(), "取消")
	# 31コマ目の素材時計に1コマ足すと、補正しない場合は開始よりわずかに後になる。
	board.edit_shot({"duration":8.0, "layer_order":"free", "tracks":[
		{"id":"a","kind":"text","layer":1,"start":1.0/60,"end":2.0,"properties":{"text":"一緒に移動"}},
		{"id":"b","kind":"audio","source":"","layer":2,"start":31.0/60,"end":3.0,"source_clock":[31.0/60,0.25],"properties":{}}]})
	board._select_band(1,false)
	board._select_band(0,true)
	await _settle()
	var grab := Vector2(line.pixel(1.0),row_y(board,"a"))
	button(line,grab,true)
	_arrow(KEY_RIGHT)
	button(line,grab,false)
	check(band(board,"a").start == 2.0/60 and band(board,"b").start == 32.0/60, "複数選択で1コマ")
	check(band(board,"b").source_clock == [32.0/60,0.25], "素材時計と開始位置が一致")
	check(board.undo_edit() and band(board,"b").start == 31.0/60, "音声も一緒に戻る")
	board.free()
	print("押下中の矢印 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed > 0))
