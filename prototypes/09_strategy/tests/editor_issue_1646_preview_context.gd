extends "res://tests/editor_issue_1642_preview_zoom.gd"


func _open(win: Window, at: Vector2) -> PopupMenu:
	var hover := InputEventMouseMotion.new()
	hover.position = at
	win.push_input(hover, true)
	for down in [true,false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_RIGHT
		click.position = at
		click.pressed = down
		win.push_input(click, true)
	await _settle()
	return win.find_child("StoryPanelMenu", true, false) as PopupMenu


# メニューの行中央に移動し、実際にフォーカスされた項目を左クリックする。
func _pick_zoom(menu: PopupMenu, zoom: PopupMenu) -> void:
	var win := menu.get_parent().get_window()
	var input := win if win.gui_embed_subwindows else menu
	var hover := InputEventMouseMotion.new()
	hover.position = Vector2(menu.size.x * 0.5, 11.5 * 35)
	if input == win:
		hover.position += Vector2(menu.position)
	hover.global_position = hover.position
	hover.relative = Vector2(12,4)
	hover.velocity = Vector2(400,100)
	input.push_input(hover,true)
	await create_timer(0.35).timeout
	await _settle()
	_check(zoom.visible,"倍率一覧が展開する")
	if not zoom.visible:
		return
	var pointed: Array[int] = []
	zoom.id_focused.connect(func(id: int): pointed.append(id))
	var move := InputEventMouseMotion.new()
	move.position = Vector2(zoom.size.x * 0.5, zoom.size.y * 4.5 / 8.0)
	move.relative = Vector2.DOWN * 5
	input = win if win.gui_embed_subwindows else zoom
	if input == win:
		move.position += Vector2(zoom.position)
	move.position.x -= 30
	for step in 6:
		move.position.x += 5
		move.relative = Vector2.RIGHT * 5
		move.velocity = Vector2.RIGHT * 300
		move.global_position = move.position
		input.push_input(move,true)
		await process_frame
	await _settle()
	print("hover ",pointed, " focus ",zoom.get_focused_item(), " size ", zoom.size)
	_check(200 in pointed or zoom.get_focused_item()==_index(zoom,"200%"),"200%を指す")
	for down in [true,false]:
		var click := InputEventMouseButton.new()
		click.position = move.position
		click.pressed = down
		click.button_index = MOUSE_BUTTON_LEFT
		click.global_position = move.position
		input.push_input(click,true)
	await _settle()


# 表示した輪の中心・輪郭・すぐ外と、四隅の既存のつかみ幅を区別する。
func _check_ring(board: Board) -> void:
	var guide := board._object_guide
	var points := guide.handle_points("circle")
	var pivot: Vector2 = points.center
	var pixel := 1.0 / guide._pixel_scale()
	# AviUtl2 2.1.21a の画面では図形も中心に半径16の中空円が出るので、輪のつかみ幅も16px。
	for distance in [0, 15, 16, 17]:
		var at: Vector2 = pivot + Vector2.UP * distance * pixel
		var on_ring: bool = guide.show_rotation and distance <= 16
		_check((guide._anchor_at(at).get("part") == "rotate") == on_ring,
			"回転アンカー表示%s、中心から上に%dpx" % [guide.show_rotation, distance])
	if not guide.show_rotation:
		return
	for i in 4:
		var corner: Vector2 = points.vertices[i]
		var hit := guide._anchor_at(corner + Vector2.RIGHT * 7.0 * pixel)
		_check(hit.get("part") == "vertex" and hit.get("index") == i
			and guide._anchor_at(corner + Vector2.RIGHT * 8.0 * pixel).is_empty(),
			"頂点%dは7pxまで" % i)


# 輪の上端を右へ引く。位置や倍率を変えずに回転し、一度で元に戻せる。
func _drag_ring(board: Board, alt: bool) -> void:
	var guide := board._object_guide
	var win := guide.get_window()
	var pivot: Vector2 = guide.handle_points("circle").center
	var start := guide.get_global_transform_with_canvas() * (pivot + Vector2.UP * 8.0 / guide._pixel_scale())
	var delta := Vector2(20, -8 if alt else 0) / guide._pixel_scale()
	var before := board.shot.duplicate(true)
	var history: int = board.get_edit_history().position
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = start if down else start + delta
		click.global_position = click.position
		click.button_index = MOUSE_BUTTON_LEFT
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		click.pressed = down
		click.alt_pressed = alt
		win.push_input(click, true)
		if down:
			var move := InputEventMouseMotion.new()
			move.position = start + delta
			move.global_position = move.position
			move.relative = delta
			move.button_mask = MOUSE_BUTTON_MASK_LEFT
			move.alt_pressed = alt
			win.push_input(move, true)
	await _settle()
	var values: Dictionary = board.shot.tracks[0].properties
	var axis := "rotation" if alt else "rotation_y"
	_check(is_equal_approx(float(values.get(axis, 0.0)), 10.0) and values.x == 960.0
		and values.y == 540.0 and values.scale == 3.0
		and is_zero_approx(float(values.get("rotation_x", 0.0)))
		and is_zero_approx(float(values.get("rotation_y" if alt else "rotation", 0.0))), "輪の上端で" + axis + "だけを回す")
	_check(board.get_edit_history().position == history + 1 and board.undo_edit()
		and board.shot == before, "一度で取り消せる " + axis)
	await _settle()


func _run() -> void:
	if OS.get_cmdline_user_args().has("--xyz-hover-seek-only"):
		await _check_xyz_hover_seek()
		print("XYZホバーとシーク 成功 %d 失敗 %d" % [passed, failed])
		quit(int(failed > 0))
		return
	if OS.get_cmdline_user_args().has("--xyz-drawing-only"):
		await _check_xyz_simple_drawing()
		print("単独XYZの描画と判定 成功 %d 失敗 %d" % [passed, failed])
		quit(int(failed > 0))
		return
	await _check_single_pivot_drawing()
	if OS.get_cmdline_user_args().has("--pivot-drawing-only"):
		print("単独中心点の描画 成功 %d 失敗 %d" % [passed, failed])
		quit(int(failed > 0))
		return
	await _check_xyz_simple_drawing()
	var ops := preload("res://scripts/strategy/cutscene_common_ops.gd")
	var saved_ops_path: String = ops.path
	ops.path = "user://rotation_tooltip_%d.cfg" % Time.get_ticks_usec()
	ops.load_settings()
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	for extent in [Vector2i(1920,1080), Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var circle := Image.create(100,100,false,Image.FORMAT_RGBA8)
		for y in 100:
			for x in 100:
				if Vector2(x,y).distance_to(Vector2(50,50)) < 50:
					circle.set_pixel(x,y,Color.WHITE)
		var file := ProjectSettings.globalize_path("user://context-circle.png")
		_check(circle.save_png(file)==OK,"白円素材")
		board.edit_shot({"duration":8.0,"tracks":[{"kind":"portrait","id":"circle","source":file,"start":0.0,"end":8.0,
			# 一枚絵の立ち絵は絵の中央が X・Y（AviUtl2 の画像ファイルと同じ）。白円の中央を画面の中央に置く。
			"properties":{"x":960.0,"y":540.0,"scale":3.0}}]})
		board.select_track(0)
		board.seek(1.0)
		var guide := board._object_guide
		var original := board.shot.duplicate(true)
		var bar := board.find_child("StoryMainMenu",true,false)
		var view := (bar.get_child(2) as MenuButton).get_popup()
		for separate in [false,true]:
			if separate:
				board._panel_layout._detach("preview")
				await _settle()
				guide.get_window().size = Vector2i(1100,700)
			board._set_preview_percent(50)
			await _settle()
			var win := guide.get_window()
			_check_rotation_tooltip(board, true)
			_check(ops.save({ops.ALT: true}) and ops.enabled(ops.ALT), "試験内でAlt読み替えを有効化")
			_check_rotation_tooltip(board, true, true)
			_check(ops.save({}) and not ops.enabled(ops.ALT), "試験内でAlt読み替えを元に戻す")
			_check_rotation_tooltip(board, true)
			_check(guide.hit_test(guide.size*0.5).has("circle"),"白円上の位置")
			var menu := await _open(win,guide.get_global_rect().get_center())
			if not menu or not menu.visible or _index(menu,"拡大表示") < 0:
				_check(false,"映像面から右クリック")
				if menu:
					menu.hide()
				continue
			var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
			if capture and not separate and extent.x == 1920:
				menu.get_texture().get_image().save_png(capture)
			var rows := PackedStringArray()
			for i in menu.item_count:
				if not menu.is_item_separator(i):
					rows.append(menu.get_item_text(i))
			_check(rows.size()==14 and rows[0]=="貼り付け" and rows[10]=="再生速度" and rows[13]=="ウィンドウ配置","14項目と配置の順序")
			_check(menu.get_item_submenu_node(_index(menu,"再生速度")).item_count==9,"速度9項目")
			var zoom := menu.get_item_submenu_node(_index(menu,"拡大表示"))
			zoom.about_to_popup.emit()
			_check(zoom.item_count==8 and zoom.is_item_checked(_index(zoom,"50%")),"50%を選択中")
			zoom.id_pressed.emit(100)
			var lens := board._preview_row.lens.menu
			lens.about_to_popup.emit()
			_check(board._canvas.editor_percent==100 and lens.is_item_checked(_index(lens,"100%")),"虫眼鏡にも反映")
			var options := menu.get_item_submenu_node(_index(menu,"オプション"))
			_check(options.item_count==14,"オプション14項目")
			var snap := board.find_child("StoryObjectGuideSnap",true,false) as BaseButton
			var initial := snap.button_pressed
			_choose(options,"オブジェクトのスナップ(プレビュー)")
			_check(snap.button_pressed != initial and guide.snap_enabled == snap.button_pressed,"補助バーの吸着も同期")
			_choose(options,"オブジェクトの中心点を表示")
			_check(guide.show_center==separate,"中心点切替")
			_choose(menu,"回転アンカーの表示")
			view.about_to_popup.emit()
			_check(not view.is_item_checked(_index(view,"回転アンカーの表示")) and not guide.show_rotation,"上部の回転表示を解除")
			_check_ring(board)
			_check_rotation_tooltip(board, false)
			_choose(view,"回転アンカーの表示")
			_check(guide.show_rotation,"上部から再表示")
			var meter := board._status.meter.visible
			_choose(menu,"音量レベルメーターの表示(プレビュー)")
			_check(board._status.meter.visible != meter,"音量計切替")
			menu.hide()
			await _settle()
			board._set_preview_percent(50)
			await _settle()
			_check_ring(board)
			await _drag_ring(board, false)
			await _drag_ring(board, true)
			var bg := guide.size*0.5 + Vector2(-200,0)
			_check(guide.hit_test(bg).is_empty(),"背景の位置")
			var blank := await _open(win,guide.global_position + bg)
			if blank:
				_check(blank.is_item_checked(_index(blank,"回転アンカーの表示")),"背景でも最新のチェック")
				var sizes := blank.get_item_submenu_node(_index(blank,"拡大表示"))
				await _pick_zoom(blank,sizes)
				var upper := view.get_item_submenu_node(_index(view,"プレビュー編集の拡大表示"))
				upper.about_to_popup.emit()
				lens.about_to_popup.emit()
				_check(board._canvas.editor_percent==200 and upper.is_item_checked(_index(upper,"200%")) and lens.is_item_checked(_index(lens,"200%")),"背景から200%に変更して上部と虫眼鏡に反映")
				if is_instance_valid(blank):
					blank.hide()
			else:
				_check(false,"背景から右クリック")
			await _settle()
			_check(board.shot==original,"作品は不変")
		board._panel_layout._integrate("preview")
		await _settle()
		board.free()
	if FileAccess.file_exists(ops.path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ops.path))
	ops.path = saved_ops_path
	ops.load_settings()
	await _check_xyz_hover_seek()
	print("プレビューの右クリック 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed>0))


# 表示中の回転輪にだけ実機と同じ3行を返し、他の箇所の案内は維持する。
func _check_rotation_tooltip(board: Board, enabled: bool, alt_as_right := false) -> void:
	const EXPECTED := "ドラッグ : 縦横軸回転\nAlt+ドラッグ : 奥行き軸回転\nAlt+ダブルクリック : 正面に向ける"
	const ALTERNATE := "ドラッグ : 縦横軸回転\nAltを使う操作は『Altキー+左クリックで右クリック操作』がオフのときに使えます。"
	var guide := board._object_guide
	var points := guide.handle_points("circle")
	var pivot: Vector2 = points.center
	var pixel := 1.0 / guide._pixel_scale()
	var generic: String = guide.tooltip_text
	# Alt を右クリックにする設定の間は、輪以外の案内も Alt の操作を省く（#1646）。
	var other: String = guide.get_tooltip(guide.size * 0.5 - Vector2(200, 0))
	var expected := (ALTERNATE if alt_as_right else EXPECTED) if enabled else other
	_check((other != generic and not other.contains("Alt＋")) if alt_as_right else other == generic,
		"輪以外の案内は設定に合わせる")
	var win := guide.get_window()
	var focus := win.gui_get_focus_owner()
	var before := [board.shot.duplicate(true), board.get_edit_history(), board.selected, board.time, board._playing]
	var ring: Vector2 = pivot + Vector2.UP * 8.0 * pixel
	var corner: Vector2 = points.vertices[0]
	# 絵の中央は回転アンカーなので、本体は中央から下の辺へ7割寄った所（白円の内側）で確かめる。
	var middle: Vector2 = (points.vertices[0] + points.vertices[2]) * 0.5
	var body: Vector2 = middle + ((points.vertices[2] + points.vertices[3]) * 0.5 - middle) * 0.7
	var background: Vector2 = guide.size * 0.5 - Vector2(200, 0)
	var next: Button = board._preview_row.next
	var next_hint := next.get_tooltip(next.size * 0.5)
	print("回転案内 ", root.content_scale_size, " 窓=", win.get_window_id(), " 表示=", enabled, " Alt右=", alt_as_right,
		" 中心=", guide.get_tooltip(pivot).c_escape())
	_check(guide.is_visible_in_tree() and guide.show_rotation == enabled
		and (guide._anchor_at(pivot).get("part") == "rotate") == enabled, "回転案内の前提")
	_check(guide.get_tooltip(pivot) == expected, "中心は回転案内（設定対応）")
	_check(guide.get_tooltip(ring) == expected, "輪の外周も同じ案内")
	_check(not other.is_empty() and guide._anchor_at(corner).get("part") == "vertex"
		and guide.get_tooltip(corner) == other, "頂点の従来案内を維持")
	_check(guide._anchor_at(body).is_empty() and guide.hit_test(body).has("circle")
		and guide.get_tooltip(body) == other, "物体本体の従来案内を維持")
	_check(guide._anchor_at(background).is_empty() and guide.hit_test(background).is_empty()
		and guide.get_tooltip(background) == other, "空背景の従来案内を維持")
	_check(next.get_window() == win and not next_hint.is_empty() and next_hint not in [EXPECTED, ALTERNATE]
		and next.get_tooltip(next.size * 0.5) == next_hint, "操作列には回転案内なし")
	_check(generic == guide.tooltip_text and win.gui_get_focus_owner() == focus
		and before == [board.shot, board.get_edit_history(), board.selected, board.time, board._playing],
		"固定案内・フォーカス・作品・履歴・選択を維持")

# 架空の枠だけを持つ透明な下見に描き、画像は保存しない。
func _check_single_pivot_drawing() -> void:
	const CenterGuide := preload("res://scripts/strategy/cutscene_object_guide.gd")
	var viewport := SubViewport.new()
	viewport.size = Vector2i(128, 128)
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var guide := CenterGuide.new()
	viewport.add_child(guide)
	guide.size = Vector2(viewport.size)
	guide.show_rotation = false
	var center := Vector2(40, 40)
	var second := Vector2(92, 92)
	var box := PackedVector2Array([Vector2(-16, -16), Vector2(16, -16), Vector2(16, 16), Vector2(-16, 16)])
	var data: Array[Dictionary] = [
		{"id": "a", "quad": Transform2D(0, center) * box, "pivot": center},
		{"id": "b", "quad": Transform2D(0, second) * box, "pivot": second},
	]
	var stage := Rect2(Vector2.ZERO, Vector2(viewport.size))
	guide.present(data, PackedStringArray(["a"]), "a", stage)
	await _settle()
	var image := viewport.get_texture().get_image()
	_check(image != null and not image.is_empty(), "透明な下見の描画を取得")
	if image == null or image.is_empty():
		viewport.free()
		return
	_check(image.get_pixelv(Vector2i(center)).a > 0.7, "十字は既存の中心点を通る")
	for offset: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		_check(image.get_pixelv(Vector2i(center + offset * 6)).a > 0.7, "十字の腕 %s" % offset)
	_check(image.get_pixelv(Vector2i(center + Vector2(3, 3))).a > 0.7, "斜めの円周を描く")
	_check(image.get_pixelv(Vector2i(center + Vector2(7, 7))).a < 0.05, "円外は透明")
	guide.show_center = false
	guide.queue_redraw()
	await _settle()
	image = viewport.get_texture().get_image()
	_check(image.get_pixelv(Vector2i(center)).a < 0.05, "非表示なら中心点を描かない")
	guide.show_center = true
	guide.present(data, PackedStringArray(["a", "b"]), "a", stage)
	await _settle()
	image = viewport.get_texture().get_image()
	var group_pixel := image.get_pixelv(Vector2i(center))
	_check(group_pixel.is_equal_approx(CenterGuide.CENTER_GROUP)
		and image.get_pixelv(Vector2i(center + Vector2(6, 0))).a < 0.05, "複数選択は既存の丸を維持")
	viewport.free()

# 表示ピクセルとアンカーの当たりは別々に検査する。
func _check_xyz_simple_drawing() -> void:
	const Guide := preload("res://scripts/strategy/cutscene_object_guide.gd")
	var viewport := SubViewport.new()
	viewport.size = Vector2i(192, 192)
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var guide := Guide.new()
	viewport.add_child(guide)
	guide.size = Vector2(viewport.size)
	guide.show_center = false
	var c := Vector2(96, 96)
	var box := PackedVector2Array([Vector2(10, 10), Vector2(182, 10), Vector2(182, 182), Vector2(10, 182)])
	var data: Array[Dictionary] = [
		{"id": "text", "kind": "text", "quad": box, "pivot": c, "rotation_x": 0.0,
			"rotation_y": 0.0, "rotation": 0.0, "xyz_simple_rotation": true}
	]
	var stage := Rect2(Vector2.ZERO, Vector2(viewport.size))
	guide.present(data, PackedStringArray(["text"]), "text", stage)
	await _settle()
	var image := viewport.get_texture().get_image()
	_check(image != null and not image.is_empty(), "単独XYZの描画を取得")
	if image == null or image.is_empty():
		viewport.free()
		return
	_check(image.get_pixelv(Vector2i(c + Vector2(16, 0))).a > 0.7, "通常は半径16の円")
	_check(image.get_pixelv(Vector2i(c)).a < 0.05 and image.get_pixelv(Vector2i(c + Vector2(48, 0))).a < 0.05,
		"通常の円は中空、強調輪は描かない")
	for distance in [0, 8, 15, 16, 17]:
		var hit: bool = guide._anchor_at(c + Vector2.RIGHT * float(distance)).get("part") == "rotate"
		_check(hit == (distance <= 16), "円盤の包含判定 R%d" % distance)
	_check(guide._anchor_at(c + Vector2(12, 12)).is_empty(), "対角が円盤の外なら回転しない")
	guide._hover = {"id": "text", "part": "rotate"}
	guide.queue_redraw()
	await _settle()
	image = viewport.get_texture().get_image()
	for sample: Array in [[Vector2(0, 48), Guide.HANDLE_X], [Vector2(48, 0), Guide.HANDLE_Y],
			[Vector2(42, 42), Guide.HANDLE_Z]]:
		var pixel := image.get_pixelv(Vector2i(c + sample[0]))
		var target: Color = sample[1]
		_check(pixel.a > 0.65 and absf(pixel.r-target.r)+absf(pixel.g-target.g)+absf(pixel.b-target.b) < 0.2,
			"強調時に各軸の投影を描画 %s" % sample[0])
	_check(guide._anchor_at(c + Vector2(48, 0)).is_empty(), "補助輪は回転の判定範囲にしない")
	guide.show_center = true
	guide.queue_redraw()
	await _settle()
	image = viewport.get_texture().get_image()
	_check(image.get_pixelv(Vector2i(c)).is_equal_approx(Guide.ANCHOR), "強調輪と重なる中心点を隠さない")
	guide.show_center = false
	data[0]["rotation_x"] = 30.0
	data[0]["rotation_y"] = 60.0
	guide.present(data, PackedStringArray(["text"]), "text", stage)
	await _settle()
	image = viewport.get_texture().get_image()
	var tilted: Color = image.get_pixelv(Vector2i(c + Vector2(21, 55)))
	_check(tilted.a > 0.65 and tilted.b > 0.7 and tilted.r < 0.45, "XとYの複合姿勢でZ輪を投影")
	guide.show_rotation = false
	guide.queue_redraw()
	await _settle()
	image = viewport.get_texture().get_image()
	_check(image.get_pixelv(Vector2i(c + Vector2(16, 0))).a < 0.05 and guide._anchor_at(c).is_empty(),
		"回転表示OFFで描画と回転判定が消える")
	guide.show_rotation = true
	guide._hover = {}
	data[0]["xyz_simple_rotation"] = false
	guide.present(data, PackedStringArray(["text"]), "text", stage)
	_check(guide._anchor_at(c + Vector2(8, 0)).get("part") == "rotate" and guide._anchor_at(c + Vector2(9, 0)).is_empty(),
		"適用外は既存の半径8")
	data[0]["xyz_simple_rotation"] = true
	data[0]["quad"] = PackedVector2Array([c + Vector2(-10, -8), c + Vector2(50, -8),
		c + Vector2(50, 8), c + Vector2(-10, 8)])
	data[0]["scale"] = 1.0
	guide.present(data, PackedStringArray(["text"]), "text", stage)
	_check(guide._anchor_at(c + Vector2(-11, -8)).get("part") == "vertex", "小さい枠でも近い頂点を先に取る")
	_check(guide._anchor_at(c + Vector2(57, 8)).get("part") == "vertex"
		and guide._anchor_at(c + Vector2(58, 8)).is_empty(), "頂点の従来の7px範囲")
	data[0].erase("scale")
	var another := data[0].duplicate(true)
	another.id = "second"
	another.pivot = Vector2(175, 175)
	data.append(another)
	guide.present(data, PackedStringArray(["text", "second"]), "text", stage)
	_check(guide._anchor_at(c + Vector2(9, 0)).is_empty(), "複数選択は回転判定半径8のまま")
	data.pop_back()
	guide.present(data, PackedStringArray(["text", "second"]), "text", stage)
	_check(guide._anchor_at(c + Vector2(9, 0)).is_empty(), "非表示の別選択があれば単独扱いしない")
	viewport.free()

	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shot := {"duration": 4.0, "tracks": [
		{"kind": "text", "id": "guide_text", "name": "回転", "start": 0.0, "end": 4.0,
			"properties": {"text": "回転", "x": 960.0, "y": 540.0, "rotation_x": 30.0, "rotation_y": 20.0}}
	]}
	board.edit_shot(shot.duplicate(true))
	board.select_track(0)
	board.seek(1.0)
	await _settle()
	var active_guide := board._object_guide
	_check(active_guide._item("guide_text").get("xyz_simple_rotation", false),
		"通常の単独テキストに一時フラグを付ける")
	var point: Vector2 = active_guide.handle_points("guide_text").get("center", Vector2.ZERO)
	var scale := active_guide._pixel_scale()
	_check(active_guide._anchor_at(point + Vector2.RIGHT * 16.0 / scale).get("part") == "rotate",
		"実エディターでテキストの半径16は回転")
	board._set_preview_percent(50)
	await _settle()
	point = active_guide.handle_points("guide_text").get("center", Vector2.ZERO)
	scale = active_guide._pixel_scale()
	var within: bool = active_guide._anchor_at(point + Vector2.RIGHT * 15.0 / scale).get("part") == "rotate"
	var outside: bool = active_guide._anchor_at(point + Vector2.RIGHT * 17.0 / scale).get("part") != "rotate"
	_check(within and outside, "表示倍率を変えても画面の回転判定幅は一定")
	shot.tracks[0].properties.rotation = 25.0
	board.edit_shot(shot)
	board.select_track(0)
	board.seek(1.0)
	await _settle()
	_check(not active_guide._item("guide_text").get("xyz_simple_rotation", false),
		"非ゼロZは既存経路のまま")
	for kind in ["group_control", "camera_control"]:
		var with_parent := shot.duplicate(true)
		with_parent.tracks[0].properties.rotation = 0.0
		with_parent.tracks[0].layer = 2
		with_parent.tracks.append({"kind": kind, "id": "control", "name": "制御", "layer": 1,
			"start": 0.0, "end": 4.0, "properties": {"layers": 1.0}})
		board.edit_shot(with_parent)
		board.select_track(0)
		board.seek(1.0)
		await _settle()
		var item: Dictionary = active_guide._item("guide_text")
		_check(not item.is_empty() and not item.get("xyz_simple_rotation", false), "%s は既存経路" % kind)
	board.free()


# 時刻だけ変えた場合も、現在の位置にポインターが当たる輪だけを強調する。
func _check_xyz_hover_seek() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	await process_frame
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 4.0, "tracks": [
		{"kind": "text", "id": "seek_text", "start": 0.0, "end": 4.0,
			"properties": {"text": "回転の強調", "x": 780.0, "y": 470.0, "size": 80,
				"rotation_x": 28.0, "rotation_y": 20.0, "rotation": 0.0},
			"keys": {"x": [[0.0, 780.0, "linear"], [2.0, 1280.0, "linear"], [3.0, 1280.0, "linear"]]}}
	]})
	board.select_track(0)
	board.seek(0.5)
	await process_frame
	await process_frame
	var guide := board._object_guide
	var id := "seek_text"
	var points := guide.handle_points(id)
	var state := [board.shot.duplicate(true), board.get_edit_history(), board.is_edit_dirty(), board.selected]
	var actual_motion: Array[Vector2] = []
	guide.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseMotion:
			actual_motion.append(event.position))
	_check(points.has("rotate") and guide._uses_simple_rotation(guide._item(id), true), "単独の通常テキストを表示")
	if not points.has("rotate"):
		board.free()
		return
	var stage := guide.get_global_transform_with_canvas()
	var earlier: Vector2 = stage * points.rotate
	var stationary: Vector2 = stage * (points.rotate + Vector2.UP * 12.0 / guide._pixel_scale())
	await _move_xyz_pointer(stationary)
	var ready: bool = root.gui_get_hovered_control() == guide and actual_motion.size() == 1 and guide._rotation_is_highlighted(id)
	_check(ready, "実際のマウス移動で単独輪を強調")
	if not ready:
		board.free()
		return
	board.seek(2.5)
	await process_frame
	await process_frame
	stage = guide.get_global_transform_with_canvas()
	points = guide.handle_points(id)
	if not points.has("rotate"):
		_check(false, "移動後も同じ回転アンカーが存在")
		board.free()
		return
	var shifted: Vector2 = stage * points.rotate
	var same_target: bool = guide._uses_simple_rotation(guide._item(id), true) and guide.selected == PackedStringArray([id])
	_check(same_target and shifted.distance_to(earlier) > 40.0 and actual_motion.size() == 1
		and guide._anchor_at(stage.affine_inverse() * stationary).get("part") != "rotate",
		"ポインターが止まったまま同じ支点だけが移動")
	_check(not guide._rotation_is_highlighted(id), "シークで離れた単独輪の強調は追加のマウス移動なしで消える")
	# 同じIDでも再点灯するときは輪を描き直す。画素ではなく描画通知を確認する。
	var redraws: Array[int] = [0]
	guide.draw.connect(func(): redraws[0] += 1)
	await process_frame
	await process_frame
	var before_reentry := redraws[0]
	await _move_xyz_pointer(stage * (points.rotate + Vector2.UP * 12.0 / guide._pixel_scale()))
	_check(root.gui_get_hovered_control() == guide and actual_motion.size() == 2 and guide._rotation_is_highlighted(id),
		"現在の輪にポインターを移すと再び強調")
	_check(redraws[0] == before_reentry + 1, "同じ帯の輪への再入で描画通知が一度届く")
	board.seek(2.75)
	await process_frame
	await process_frame
	points = guide.handle_points(id)
	_check(points.has("rotate") and (guide.get_global_transform_with_canvas() * points.rotate).distance_to(shifted) < 0.2
		and actual_motion.size() == 2 and guide._rotation_is_highlighted(id),
		"支点が変わらないシークは有効な強調を維持")
	_check([board.shot, board.get_edit_history(), board.is_edit_dirty(), board.selected] == state and is_equal_approx(board.time, 2.75),
		"強調の変化は作品・選択・編集履歴を変更しない")
	board.free()


# ポインター移動は通知の直呼びではなく、実際に表示を持つ窓のGUIへ送る。
func _move_xyz_pointer(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.window_id = root.get_window_id()
	event.position = point
	event.global_position = point
	event.relative = Vector2(1, 0)
	root.push_input(event, true)
	await process_frame
	await process_frame
