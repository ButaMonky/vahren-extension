extends "res://tests/editor_issue_1635_panel_lists.gd"


# 制御の種類を切り替えたときも帯と一覧が同じ名前を使うことを確認する。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration":10.0,"layer_order":"free","tracks":[
		{"id":"c1","kind":"time_control_object","layer":1,"start":0.0,"end":6.0,"properties":{}},
		{"id":"c2","kind":"group_control","layer":2,"start":1.0,"end":7.0,"properties":{}},
		{"id":"c3","kind":"camera_control","layer":3,"start":0.0,"end":6.0,"properties":{}},
		{"id":"c4","kind":"image_composite","layer":4,"start":0.0,"end":6.0,"properties":{}},
		{"id":"s1","kind":"composition","layer":5,"start":0.0,"end":5.5,"properties":{},
		"shot":{"duration":6.0,"layer_order":"free","tracks":[]}},
		{"id":"t1","kind":"text","layer":6,"start":0.0,"end":6.0,"properties":{"text":"舟が来たぞ。\n急げ！"}}]})
	var objects := board._objects
	var line := board._timeline
	board._panel_layout._set_open("objects",true)
	board.select_track(1)
	_check(objects.rows == [0,2,3,4,5], "開始前のグループ制御を除く")
	board.seek(1.0) # 6本が重なるコマで全分類と表示名を確認。
	var before := board.shot.duplicate(true)
	var names := ["時間制御(オブジェクト)","グループ制御","カメラ制御","画像合成(オブジェクト)","シーン","舟が来たぞ。"]
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		line.set_scale_level(18,0.0)
		line.scroll_to_time(0.0)
		await _settle()
		_check(objects.visible and objects.rows.size()==6,"一覧を開く")
		for i in names.size():
			var track: Dictionary = board.shot.tracks[i]
			_check(board._band_caption(track)==names[i] and board._object_label(track)==names[i],names[i])
		board._reveal_track(4)
		await _settle()
		var screen := root.get_texture().get_image()
		var pos := Vector2i(line.global_position)+Vector2i(350,166)
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not path.is_empty() and extent.x==1920:
			screen.save_png(path)
		_check(screen.get_pixel(pos.x,pos.y+8).b>0.7 and screen.get_pixel(pos.x,pos.y+23)==Color("b83020"),"シーンの映像色と音声色")
		_check(screen.get_pixel(pos.x,pos.y+16).b>0.2 and screen.get_pixel(pos.x,pos.y+16).r>0.3,"境界の中間色")
		objects._filter(2)
		_check(objects.rows==[4,5],"制御を隠す")
		objects._filter(2)
		objects._filter(0)
		_check(objects.rows==[0,1,2,3],"制御のみ残す")
		objects._filter(0)
		_check(board.shot==before and board.selected==1,"選択と作品を維持")
	_check(line.object_category("camera_shake")==2 and line.object_category("effect")==1,"カメラの揺れと画面の色の分類")
	board._apply_object_name("船団",board.shot,board._current())
	_check(board._band_caption(board._current())=="船団","手動名")
	_check(board.undo_edit() and board._object_label(board._current())=="グループ制御","取り消して自動名")
	_check(board._object_label({"kind":"audio","source":""})=="音声ファイル","音声の初期名")
	_check(board._object_label({"kind":"portrait","source":"res://art/船.png"})=="船.png","素材のファイル名")
	print("帯と一覧 成功 ",passed," 失敗 ",failed)
	quit(1 if failed else 0)
