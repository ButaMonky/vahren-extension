# 表示＞グリッド(カメラ制御)の表示・編集視点(カメラ制御)表示・クリッピングオブジェクトの視覚化を確かめる（#1563）。
extends "res://tests/editor_issue_1641_main_menu.gd"

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Guides := preload("res://scripts/strategy/cutscene_camera_view_guides.gd")


func _text(id: String, layer: int, extra := {}) -> Dictionary:
	var track := {"id": id, "kind": "text", "layer": layer, "start": 0.0, "end": 2.0,
		"properties": {"text": "■■■■", "x": 960.0, "y": 540.0, "size": 120.0}}
	track.merge(extra, true)
	return track


# 線の色が画面のどこかに出ているか（下見の舞台の範囲で数える）。
func _count(image: Image, area: Rect2i, wanted: Color) -> int:
	var hits := 0
	for y in range(area.position.y, area.end.y, 2):
		for x in range(area.position.x, area.end.x, 2):
			var pixel := image.get_pixel(x, y)
			# 線の端は暗くにじむので、明るさをそろえて色の向きで比べる。
			var bright := maxf(pixel.r, maxf(pixel.g, pixel.b))
			if bright > 0.3:
				pixel = Color(pixel.r, pixel.g, pixel.b) * (maxf(wanted.r, maxf(wanted.g, wanted.b)) / bright)
			if bright > 0.3 and absf(pixel.r - wanted.r) < 0.12 and absf(pixel.g - wanted.g) < 0.12 and absf(pixel.b - wanted.b) < 0.12:
				hits += 1
	return hits


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	root.gui_embed_subwindows = true
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 段1 カメラ制御（斜め上から見下ろす）、段2 土台のテキスト、段3 上でクリッピングするテキスト。
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [
		{"id": "camera1", "kind": Cuts.CAMERA_CONTROL, "layer": 1, "start": 0.0, "end": 2.0,
			"properties": {"x": 300.0, "y": -600.0, "z": -1200.0}},
		_text("base", 2),
		_text("clip", 3, {"heading": {"camera": false, "link": true, "light": false, "upper": true}})]}
	board.edit_shot(shot)
	await _settle()
	board.seek(0.5)
	await _settle()
	var bar := board.find_child("StoryMainMenu", true, false) as HBoxContainer
	var view := (bar.get_child(2) as MenuButton).get_popup()
	var guides: Control = board._preview_stage.camera_guides
	for label: String in ["グリッド(カメラ制御)の表示", "編集視点(カメラ制御)表示", "クリッピングオブジェクトの視覚化"]:
		var at := _index(view, label)
		_check(at >= 0 and not view.is_item_disabled(at) and view.is_item_checkable(at), "押せる切り替え " + label)
	var stage: Control = board._preview_stage
	var area := Rect2i(stage.get_global_rect())
	_choose(view, "グリッド(カメラ制御)の表示")
	await _settle()
	_check(guides.visible and guides.show_grid, "格子を出す")
	_check(guides.cameras().size() == 1, "効いているカメラ制御 %d" % guides.cameras().size())
	view.about_to_popup.emit()
	_check(view.is_item_checked(_index(view, "グリッド(カメラ制御)の表示")), "チェックが付く")
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(_count(image, area, Guides.X_AXIS_INK) > 10 and _count(image, area, Guides.Z_AXIS_INK) > 10, "床の X 軸（赤）と Z 軸（青）")
	# 編集視点：右下に上から見た図。
	_choose(view, "編集視点(カメラ制御)表示")
	await _settle()
	await RenderingServer.frame_post_draw
	image = root.get_texture().get_image()
	var map := Rect2i(Vector2i(guides.get_global_rect().end - Guides.MAP_SIZE - Vector2(Guides.MAP_MARGIN, Guides.MAP_MARGIN)), Vector2i(Guides.MAP_SIZE))
	_check(_count(image, map, Guides.BASE_INK) > 3 and _count(image, map, Guides.CLIP_INK) > 1, "上から見た図にカメラと目標点")
	var bounds: Rect2 = Guides.map_bounds(guides.cameras())
	_check(is_equal_approx(guides.cameras()[0].eye.z, -1200.0), "下見と同じカメラの位置")
	_check(bounds.has_point(Vector2(300, -1200)) and bounds.has_point(Vector2.ZERO), "図の範囲にカメラと舞台が入る")
	# 下見でカメラ制御の段を隠すと、格子と図のカメラも消える。
	board._canvas.set_preview_tracks({"camera1": true}, {}, "")
	board._canvas.seek(0.5)
	_check(guides.cameras().is_empty(), "隠したカメラ制御は描かない")
	board._canvas.set_preview_tracks({}, {}, "")
	board._canvas.seek(0.5)
	_check(guides.cameras().size() == 1, "戻すとまた描く")
	# 格子を切ると図だけ残る。
	_choose(view, "グリッド(カメラ制御)の表示")
	await _settle()
	_check(not guides.show_grid and guides.show_view and guides.visible, "格子だけ消す")
	_choose(view, "編集視点(カメラ制御)表示")
	await _settle()
	_check(not guides.visible and not guides.is_processing(), "全部消すと描き直しも止まる")
	# クリッピングオブジェクト：段1 の形（見出しの light）が、段2 の物を切り抜く。形は下見に出ない。
	var mask := _text("mask", 1, {"heading": {"camera": true, "link": true, "light": true, "upper": false}})
	mask.properties.y = 600.0
	board.edit_shot({"duration": 2.0, "layer_order": "free", "tracks": [mask, _text("target", 2)]})
	await _settle()
	board.seek(0.5)
	await _settle()
	var before := JSON.stringify(board.shot)
	_check(guides.clip_pairs() == {"target": ["mask"]}, "クリッピングの組 %s" % [guides.clip_pairs()])
	# プレビューの右クリックからも同じ切り替え。
	var opened: bool = preload("res://scripts/strategy/cutscene_preview_context.gd").open(stage, board)
	var panel := board.find_child("StoryPanelMenu", true, false) as PopupMenu
	_check(opened and panel != null and not panel.is_item_disabled(_index(panel, "クリッピングオブジェクトの視覚化")), "右クリックで押せる")
	if panel != null:
		_choose(panel, "クリッピングオブジェクトの視覚化")
		panel.hide()
	await _settle()
	_check(guides.show_clipping and guides.visible, "クリッピングの視覚化を出す")
	await RenderingServer.frame_post_draw
	image = root.get_texture().get_image()
	_check(_count(image, area, Guides.CLIP_INK) > 10 and _count(image, area, Guides.BASE_INK) > 4, "橙と水色の点線")
	view.about_to_popup.emit()
	_check(view.is_item_checked(_index(view, "クリッピングオブジェクトの視覚化")), "上のメニューにもチェック")
	_check(JSON.stringify(board.shot) == before, "作品は変えない")
	_check(guides.z_index >= RenderingServer.CANVAS_ITEM_Z_MAX - 1, "線は作品の絵より上")
	print("カメラ表示メニュー 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
