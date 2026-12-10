# TASK-060。実際の描画区画・地図全体の高さ・描画後の画素に照らして縮小と大きな筆を確かめる。
extends "res://tests/editor_gimp_keys.gd"

const Resize := preload("res://scripts/editor/resize_map.gd")
const Selection := preload("res://scripts/editor/selection_mask.gd")
const PICTURES := "user://TASK-060"
const CENTER := Vector2i(128,128)
const DIAMETER := 128
const PAINT_HEIGHT := 40

func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920,1080)
	var cursor := root.get_mouse_position()
	temp_dir = OS.get_temp_dir().path_join("vahren-zoom-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(temp_dir)
	node_added.connect(intercept_dialog)
	await start_editor()
	ed.section_open = true  # #813：断面の窓は閉じて始まる。この試験は開いた窓を使う
	ed._select_tool(ed.tool_i)
	await settle()
	await key(KEY_P)
	await zoom_limits()
	await peak_fit()
	ed.replace_map(ed.BattleMap.blank_dict(300,40),false)
	await settle()
	await brush_sizes()
	# 斜めで平坦な台地を持ち上げた時も、地形の帯の移動を実画素で識別できる地図。
	var model := ed.BattleMap.blank_dict(256,256)
	model["terrain_palette"]["m"] = "meadow"
	for y in 256:
		if y % 10 < 5: model["terrain"][y] = "m".repeat(256)
	ed.replace_map(model,false)
	await settle()
	for view in ["top","iso"]:
		ed.set_view_mode(view)
		await settle()
		await zoom_to_minimum()
		await show_outline(view,1)
		await show_outline(view,DIAMETER)
		await paint_and_measure(view,false)
		await paint_and_measure(view,true)
	root.warp_mouse(cursor)
	ed.queue_free()
	await settle()
	for filename in DirAccess.get_files_at(temp_dir): DirAccess.remove_absolute(temp_dir.path_join(filename))
	DirAccess.remove_absolute(temp_dir)
	print("縮小と大きなブラシの試験：成功 %d、失敗 %d" % [ok,ng])
	quit(0 if ng == 0 else 1)

# マップデータの寸法と実最高点を用い、真上・斜めの投影を全八隅について独立に計算する。
func map_bounds() -> Rect2:
	var maximum := 0
	for h in ed.map.heights: maximum = maxi(maximum,h)
	var box := Rect2(ed.to_screen(0,0,0),Vector2.ZERO)
	for x in [0,ed.map.width]:
		for y in [0,ed.map.height]:
			for level in [0,maximum]: box = box.expand(ed.to_screen(x,y,level))
	return box

func zoom_to_minimum() -> void:
	for i in 32:
		var previous := ed.camera.zoom.x
		await key(KEY_MINUS)
		if is_equal_approx(previous,ed.camera.zoom.x): return
	check("32回以内に縮小の下限に到達する",false)

func fit_ratio() -> float:
	var canvas := ed._map_space.get_global_rect()
	var bounds := map_bounds()
	return minf(4.0,minf(canvas.size.x/bounds.size.x,canvas.size.y/bounds.size.y))

func centered_and_inside() -> bool:
	var canvas := ed._map_space.get_global_rect()
	var real := ed.get_canvas_transform()*map_bounds()
	return canvas.grow(2).encloses(real) and canvas.get_center().distance_to(real.get_center()) < 2.0

func zoom_limits() -> void:
	var initial_min := 0.0
	for dimensions: Vector2i in [Vector2i(64,64),Vector2i(256,256),Vector2i(300,40)]:
		if dimensions == Vector2i(64,64): ed.replace_map(ed.BattleMap.blank_dict(64,64),false)
		else: Resize.resize(ed,dimensions,Vector2i.ZERO,"grass",4,false)
		await settle()
		check("地図の大きさを変更：%s" % dimensions,Vector2i(ed.map.width,ed.map.height) == dimensions)
		for view in ["top","iso"]:
			ed.set_view_mode(view)
			await settle()
			var label := "%s %s" % [dimensions,view]
			var ratio := fit_ratio()
			# 左右の欄と上の帯・断面を引いた地図区画を使う。
			var canvas := ed._map_space.get_global_rect()
			check(label+"では地図区画は画面全体より小さい",canvas.size.x < root.get_visible_rect().size.x and canvas.size.y < root.get_visible_rect().size.y)
			await key(KEY_J,true,true)
			check(label+"のCtrl+Shift+Jで上下または左右が区画に接して全体が中央に収まる",is_equal_approx(ed.camera.zoom.x,ratio) and centered_and_inside())
			await zoom_to_minimum()
			check(label+"の下限は全体表示の半分で、区画の中央に全体が見える",is_equal_approx(ed.camera.zoom.x,ratio*0.5) and centered_and_inside())
			var minimum := ed.camera.zoom
			await key(KEY_MINUS)
			check(label+"ではさらに縮小しても倍率は下限のまま",ed.camera.zoom == minimum)
			if dimensions == Vector2i(64,64):
				for i in 32:
					var old := ed.camera.zoom.x
					await key(KEY_PLUS)
					if ed.camera.zoom.x == old: break
				check(label+"で拡大し続けても従来の上限4倍",is_equal_approx(ed.camera.zoom.x,4))
				if view == "top": initial_min = minimum.x
			if dimensions == Vector2i(256,256) and view == "top":
				check("同じ区画で地図の辺を4倍にすると倍率の下限が4分の1になる",is_equal_approx(minimum.x*4,initial_min))

# 平地にはない高台を中央に一マスだけ置く。四隅に存在しない最高点による余白は含めない。
func peak_fit() -> void:
	var model := ed.BattleMap.blank_dict(64,64)
	model["height"][32] = "04".repeat(32)+"f0"+"04".repeat(31)
	ed.replace_map(model,false)
	ed.set_view_mode("iso")
	await settle()
	var real := Rect2(ed.to_screen(0,0,0),Vector2.ZERO)
	for x in [0,64]:
		for y in [0,64]:
			for h in [0,4]: real = real.expand(ed.to_screen(x,y,h))
	for x in [32,33]:
		for y in [32,33]: real = real.expand(ed.to_screen(x,y,240))
	var canvas := ed._map_space.get_global_rect()
	var expected := minf(canvas.size.x/real.size.x,canvas.size.y/real.size.y)
	check("中央の高台は四隅に最高点を置く仮定と異なる倍率になる",expected > fit_ratio()+0.001)
	await key(KEY_J,true,true)
	var projected := ed.get_canvas_transform()*real
	check("孤立した高台の実際の投影を中央に収めて余白なく合わせる",is_equal_approx(ed.camera.zoom.x,expected) and canvas.grow(2).encloses(projected) and canvas.get_center().distance_to(projected.get_center()) < 2)
	await zoom_to_minimum()
	check("高台のある地図の下限は実際に収めた倍率の半分",is_equal_approx(ed.camera.zoom.x,expected*0.5))

# 数値入力・スライダー・キーボードから同じ設定を確かめる。
func brush_sizes() -> void:
	ed.set_view_mode("top")
	await key(KEY_P)
	var spin := ed._height_ui._preview.find_child("HeightBrushSize",true,false) as SpinBox
	check("300×40の地図でブラシ直径を数値入力できる",spin != null and spin.is_visible_in_tree())
	if spin == null: return
	check("数値で選べる最大径は長辺300マス",int(spin.max_value) == 300)
	spin.get_line_edit().text = "300"
	spin.apply()
	await settle()
	check("入力した300マスの筆を選べる",ed.brush_diameter == 300)
	var slider := ed._height_ui._preview.find_child("HeightBrushSize",true,false) as SpinBox
	slider.value = slider.min_value
	slider.value = slider.max_value
	await settle()
	check("スライダーの右端も300マス",ed.brush_diameter == 300)
	await key(KEY_BRACKETRIGHT)
	check("]も地図より大きな筆にはしない",ed.brush_diameter == 300)
	await key(KEY_BRACKETLEFT)
	check("[は300の1割、30マスずつ小さくする",ed.brush_diameter == 270)
	await key(KEY_BRACKETRIGHT)
	check("]は270の1割、27マスずつ大きくする",ed.brush_diameter == 297)
	spin.get_line_edit().text = "1"
	spin.apply()
	await key(KEY_BRACKETRIGHT)
	check("最小径では]で1から2になる",ed.brush_diameter == 2)
	await key(KEY_BRACKETLEFT)
	check("最小近くの[で2から1になる",ed.brush_diameter == 1)

func image_now() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

# 画面の同じ部分をポインターが来る前後で比較する。地図の色が変わらなくても輪郭を識別できる。
func show_outline(view: String, diameter: int) -> void:
	ed.set_brush_diameter(diameter)
	var canvas := ed._map_space.get_global_rect()
	var away := canvas.position+Vector2(4,4)
	await motion(away,root.get_mouse_position())
	var before := await image_now()
	var p := pos_at(CENTER)
	await motion(p,away)
	var after := await image_now()
	var scale := Vector2(after.get_size())/root.get_visible_rect().size
	var span := Vector2.ZERO
	for direction: Vector2 in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
		var c := Vector2(CENTER)+Vector2(0.5,0.5)+direction*diameter*0.5
		var projected: Vector2 = ed.get_canvas_transform()*ed.to_screen(c.x,c.y,4)
		span = span.max((projected-p).abs())
	var margin := (span*1.75+Vector2(12,12))*scale
	var region := Rect2i(Vector2i(p*scale-margin),Vector2i(margin.ceil())*2).intersection(Rect2i(Vector2i.ZERO,after.get_size()))
	var changed := Rect2i()
	var count := 0
	for y in range(region.position.y,region.end.y):
		for x in range(region.position.x,region.end.x):
			var v := Vector2i(x,y)
			if before.get_pixelv(v) == after.get_pixelv(v): continue
			if count == 0: changed = Rect2i(v,Vector2i.ONE)
			else: changed = changed.expand(v)
			count += 1
	var minimum := Vector2(2,2).max(span*scale)
	check("%s・直径%dで地図上に輪郭の実画素が見える" % [view,diameter],count > 2 and changed.size.x >= minimum.x and changed.size.y >= minimum.y)


# 一辺の半分を選択、または選択を解除する。変更対象は独立した円の式で65536マスを比較する。
func prepare_selection(limited: bool) -> void:
	var mask := Selection.new(Vector2i(256,256))
	if limited:
		for y in 256:
			for x in range(CENTER.x): mask.set_value(Vector2i(x,y),1)
	ed.apply_selection(mask,"試験の左半分")
	await settle()

func painted_correctly(limited: bool, original: PackedInt32Array) -> bool:
	var cx := CENTER.x+0.5
	var cy := CENTER.y+0.5
	for y in 256:
		for x in 256:
			var dx := x-cx
			var dy := y-cy
			var covered := dx*dx+dy*dy <= DIAMETER*DIAMETER*0.25
			var i := y*256+x
			var expected := PAINT_HEIGHT if covered and (not limited or x < CENTER.x) else original[i]
			if ed.map.heights[i] != expected: return false
	return true

# 通常の画面入力から次の描画完了までを区切る。画像の読み戻しと照合の時間は含めない。
func paint_and_measure(view: String, limited: bool) -> void:
	await prepare_selection(limited)
	ed.set_brush_diameter(DIAMETER)
	await key(KEY_P)
	ed._height_ui.set_paint_height(PAINT_HEIGHT)
	var original := ed.map.heights.duplicate()
	var history := ed.history.undo_count()
	var point := pos_at(CENTER)
	await motion(point,root.get_mouse_position())
	check(view+"で指定マスは操作欄に隠れない",ed._map_space.get_global_rect().has_point(point) and root.gui_get_hovered_control() == null)
	var baseline := await image_now()
	var previous_updates: int = ed.overview.update_count
	var begin := Time.get_ticks_usec()
	mouse(point,true)
	mouse(point,false)
	var input_done := Time.get_ticks_usec()
	await RenderingServer.frame_post_draw
	for i in 4:
		if ed.overview.update_count > previous_updates: break
		await RenderingServer.frame_post_draw
	var finished := Time.get_ticks_usec()
	var actual := root.get_texture().get_image()
	var label := "%s・%s" % [view,"選択あり" if limited else "全体"]
	var cpu: float = ed.overview.last_update_ms
	var changed: int = ed.overview.last_update_cells
	print("描き直し（%s、256×256、直径128）簡略地図更新 %.3f ms（%dマス）、入力処理 %.3f ms、入力開始から描画完了 %.3f ms" % [label,cpu,changed,(input_done-begin)/1000.0,(finished-begin)/1000.0])
	check(label+"は次の描画で全地図より小さい更新領域を処理",ed.overview.update_count > previous_updates and changed > 0 and changed < 256*256)
	check(label+"で描画後の地図の画素が変わる",map_pixels_changed(baseline,actual))
	check(label+"で直径128の円・選択境界・範囲外を全65536マスで照合",painted_correctly(limited,original))
	check(label+"の一筆は履歴一つ",ed.history.undo_count() == history+1)
	if not limited:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PICTURES))
		var path := PICTURES.path_join(view+".png")
		check(view+"の画面写真を保存",actual.save_png(path) == OK)
		print("画面写真 "+ProjectSettings.globalize_path(path))
	await key(KEY_Z,true)
	check(label+"のUndoで全65536マスを復元",ed.map.heights == original)

# HUDと輪郭線を外し、円の内側にある広い領域で複数の画素が変化したか調べる。
func map_pixels_changed(before: Image, after: Image) -> bool:
	var scale := Vector2(after.get_size())/root.get_visible_rect().size
	var count := 0
	for y in range(CENTER.y-24,CENTER.y+25,4):
		for x in range(CENTER.x-28,CENTER.x-5,4):
			var pixel: Vector2 = ed.get_canvas_transform()*ed.to_screen(x+0.5,y+0.5,4)
			var pos := Vector2i(pixel*scale)
			if before.get_pixelv(pos) != after.get_pixelv(pos): count += 1
	return count >= 4
