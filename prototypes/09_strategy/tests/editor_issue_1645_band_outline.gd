extends "res://tests/editor_issue_1619_band_selection.gd"

# 実機の480px幅のテキスト帯。左上から36画素の赤成分、右端は角の重なりを除く。
const TOP := [136,224,224,224,70,48,48,92,224,224,224,103,48,48,59,224,224,224,135,47,47,47,202,224,224,180,47,47,47,169,224,224,213,47,47,47]
const RIGHT := [44,32,44,224,224,224,128,32,32,32,200,224,224,176,32,32,32,164,224,224,212,32,32,32]


func _capture() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _red(image: Image, start: Vector2i, count: int, direction := Vector2i.RIGHT) -> Array:
	var values := []
	for i in count:
		values.append(image.get_pixelv(start+i*direction).r8)
	return values


func _matches(actual: Array, expected: Array) -> bool:
	for i in expected.size():
		if absi(actual[i]-expected[i]) > 2:
			print(i, " 差 ", actual, " / ", expected)
			return false
	return true


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	_board = Board.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_timeline = _board._timeline
	var items := []
	for data in [["a",1,40,520,"霧の渡し場"],["b",2,80,360,"渡し守"],["c",3,160,480,"次の舟を待とう。"],["d",4,200,201,"灯"]]:
		items.append({"id":data[0],"kind":"text","layer":data[1],"start":data[2]/60.0,"end":data[3]/60.0,
			"properties":{"text":data[4]}})
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		_board.edit_shot({"duration":60.0,"layer_order":"free","tracks":items.duplicate(true)})
		await process_frame
		await process_frame
		_timeline.set_scale_level(18)
		_timeline.scroll_to_time(0)
		await process_frame
		_board._select_preview_objects(PackedStringArray(),"a")
		_motion(Vector2(30,15),false)
		var image := await _capture()

		var first := Vector2i(_timeline.global_position.round()) + Vector2i(_timeline.LABELS+40,_timeline.HEADER+_timeline.BAND_TOP)
		var second := first+Vector2i(40,32)
		_check(_matches(_red(image,first,36),TOP),"実機の上辺")
		_check(_matches(_red(image,first+Vector2i(479,2),22,Vector2i.DOWN),RIGHT.slice(1,23)),"実機の右辺")
		_board._select_preview_objects(PackedStringArray(["a","c","d"]),"b")
		var marked := await _capture()
		_check(_board._command_band_ids() == {"a":true,"c":true,"d":true},"選択色の帯が操作対象")
		_check(_red(marked,second,100).max()==224 and _board._current().id=="b","設定対象に破線を残す")
		_check(_red(marked,first+Vector2i(120,64),36).min()==88 and _red(marked,first+Vector2i(120,64),36).max()==88,"複数選択")
		_check(_red(marked,first+Vector2i(160,96),2)==[88,88],"1フレームの帯")
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if path:
			marked.save_png(path if extent.x==1920 else path.get_basename()+"-small.png")
		_timeline.grab_focus()
		_key(KEY_DELETE,false)
		_check(_board.shot.tracks.map(func(t): return t.id)==["b"],"選択色だけを削除")
		_check(_board.undo_edit() and _board._command_band_ids()=={"a":true,"c":true,"d":true},"取消で対象も戻る")
		_board._select_preview_objects(PackedStringArray(),"a")
		_timeline.scroll_to_time(91.0/60)
		var moved := await _capture()
		_check(_red(moved,first,108)==_red(image,first+Vector2i(91,0),108),"左端が隠れても破線は帯に固定")
		_timeline.scroll_to_time(0)
		_board._select_preview_objects(PackedStringArray(),"b")
		var cleared := await _capture()
		_check(_red(cleared,second,72).max()==224 and _red(cleared,first,72).max()<60,"選択解除で設定対象のみに戻る")
	_board.free()
	print("帯の選択枠 成功 ",_passed," 失敗 ",_failed)
	quit(int(_failed > 0))
