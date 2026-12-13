# 帯の色と選択、マウス枠を実画面で確認する。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
var failed := 0
var passed := 0


# ウィンドウ初期化を待つ。
func _initialize() -> void:
	_run.call_deferred()


# 分割と描画を待つ。
func _settle() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw


# 全項目を集計する。
func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗 ", label)


var board := Board.new()
var line: Control


# 同じ時間に重なる映像・音・制御・フィルタを並べて測る。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tracks: Array = []
	for kind in ["camera", "text", "audio", "effect"]:
		tracks.append({"id": kind, "kind": kind, "layer": tracks.size() + 1, "start": 0.0, "end": 8.0, "properties": {}})
	tracks[1].properties = {"text": "霧の渡し場"}
	board.edit_shot({"duration": 10.0, "layer_order": "free", "tracks": tracks})
	board.select_track(1)
	board.seek(0.0)
	line = board._timeline
	line.show_waveform = false
	line.queue_redraw()
	await _settle()
	var origin := Vector2i(line.get_global_rect().position)
	var scene := root.get_texture().get_image()
	var colors := [["30b0c0","2090a0"],["3040e0","2030c0"],["d04030","b83020"],["30b030","209020"]]
	for i in colors.size():
		var y := 33 + 32 * i + 23
		for at in [2.0, 6.0]:
			var color := scene.get_pixelv(origin + Vector2i(int(line.pixel(at)), y))
			var expected := Color(colors[i][0]).lerp(Color(colors[i][1]), at / 8.0)
			_check(Vector3(color.r, color.g, color.b).distance_to(Vector3(expected.r, expected.g, expected.b)) < 0.014, "段%dの%.0f秒 %s" % [i + 1, at, color.to_html()])
	var x := int(line.pixel(4))
	_check(scene.get_pixelv(origin + Vector2i(85, 81)) == Color("3c4054"), "選択中の段名")
	_check(line._band_hit(Vector2(x, 69)) == line.BandHit.OUTSIDE and line._band_hit(Vector2(x, 70)) == line.BandHit.BODY, "帯の上端と入力境界")
	_check(line._band_hit(Vector2(x, 95)) == line.BandHit.BODY and line._band_hit(Vector2(x, 96)) == line.BandHit.OUTSIDE, "帯の下端と入力境界")
	var dashes := 0
	for dx in 64:
		if scene.get_pixelv(origin + Vector2i(x + dx, 70)).r > 0.7:
			dashes += 1
	_check(dashes > 15 and dashes < 50, "選択の点線 %d" % dashes)
	_move(Vector2(x, 113))
	await _settle()
	var hovered := root.get_texture().get_image()
	var edge := origin + Vector2i(x, 102)
	_check(hovered.get_pixelv(edge).g > scene.get_pixelv(edge).g + 0.25, "音声の枠が明るくなる")
	_check(board.selected == 1 and hovered.get_pixelv(edge + Vector2i(0, 10)) == scene.get_pixelv(edge + Vector2i(0, 10)), "枠は選択と塗りを変えない")
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not path.is_empty():
		hovered.save_png(path)
	_move(Vector2(x, 10))
	await _settle()
	_check(root.get_texture().get_image().get_pixelv(edge) == scene.get_pixelv(edge), "目盛りに移ると枠が消える")
	line.set_scale_level(25)
	line.scroll_to_time(3.0)
	await _settle()
	var after := root.get_texture().get_image()
	var same := after.get_pixelv(origin + Vector2i(int(line.pixel(4.0)), 88))
	_check(absf(same.b - scene.get_pixelv(origin + Vector2i(x, 88)).b) < 0.01, "拡大しても同じ時刻の色を維持")
	board.edit_shot({"duration": 10.0, "layer_order": "free", "tracks": [
		{"id": "a", "kind": "text", "layer": 1, "start": 0.0, "end": 1.0, "properties": {"text": "一"}},
		{"id": "b", "kind": "text", "layer": 1, "start": 1.0, "end": 2.0, "properties": {"text": "二"}}]})
	line.set_scale_level(0)
	_check(line._hover_at(Vector2(line.pixel(1.0) + 0.5, 48)) == 1, "最小幅が重なるときは手前の帯を優先")
	print("帯の配色 成功%d 失敗%d" % [passed, failed])
	quit(int(failed > 0))


func _move(point: Vector2) -> void:
	var move := InputEventMouseMotion.new()
	move.position = line.get_global_transform_with_canvas() * point
	move.global_position = move.position
	root.push_input(move, true)
