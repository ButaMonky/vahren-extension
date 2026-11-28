# TASK-063。左右の実表示、同じマスに対する実入力、入力から画面に出るまでを確かめる。
extends "res://tests/editor_paint_engine.gd"

const SIDES := ["top","iso"]
const SINGLE := "1 画面"
const DOUBLE := "2 画面（左に真上・右に斜め）"
const LINK := "見ている所を合わせる"
const A := Vector2i(12,10)
const B := Vector2i(18,14)
var split

func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920,1080)
	var pointer := root.get_mouse_position()
	temp_dir = OS.get_temp_dir().path_join("vahren-063-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(temp_dir)
	node_added.connect(intercept_dialog)
	await start_editor()
	await fresh_map()
	split = ed.split_view
	await layout_cases()
	if split.enabled:
		await painting_and_selection()
		await guides()
		await cameras()
		await performance_comparison()
	ed.queue_free()
	await settle()
	root.warp_mouse(pointer)
	for file in DirAccess.get_files_at(temp_dir): DirAccess.remove_absolute(temp_dir.path_join(file))
	DirAccess.remove_absolute(temp_dir)
	print("2画面の試験：成功 %d、失敗 %d" % [ok,ng])
	quit(0 if ng == 0 else 1)

func screen_at(side: String, cell: Vector2i) -> Vector2:
	var pane = split.pane(side)
	return pane.global_position + pane.project_ground(Vector2(cell)+Vector2.ONE*0.5)

func section_rect(side: String) -> Rect2:
	return split.area(side)

func swipe(a: Vector2, b: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	await motion(a,root.get_mouse_position())
	mouse(a,true,false,false,false,button)
	var movement := InputEventMouseMotion.new()
	movement.position = b
	movement.global_position = b
	movement.relative = b-a
	movement.button_mask = MOUSE_BUTTON_MASK_MIDDLE if button == MOUSE_BUTTON_MIDDLE else MOUSE_BUTTON_MASK_LEFT
	root.push_input(movement,true)
	mouse(b,false,false,false,false,button)
	await settle()

func layout_cases() -> void:
	check("初期の地図は1画面",not split.enabled)
	await choose("表示",DOUBLE)
	check("表示メニューで左が真上、右が斜めの2画面",split.enabled and split.pane("top").is_visible_in_tree() and split.pane("iso").is_visible_in_tree() and section_rect("top").end.x <= section_rect("iso").position.x+1)
	await choose("表示",SINGLE)
	check("表示メニューで1画面へ戻す",not split.enabled)
	await key(KEY_F2,false,true)
	check("Shift+F2で2画面に切り替える",split.enabled)
	if not split.enabled: return
	var original: int = ed.doc_i
	var second: int = ed.new_tab(32,24)
	await settle()
	check("新しい地図は元の地図に影響されず1画面",not split.enabled and second != original)
	await key(KEY_TAB,true)
	check("Ctrl+Tabで元の地図の2画面を復元",ed.doc_i == original and split.enabled)
	await key(KEY_TAB,true)
	check("別の地図は1画面を保持",ed.doc_i == second and not split.enabled)
	await key(KEY_TAB,true)
	var divider := ed.find_child("SplitDivider",true,false) as Control
	check("実際にドラッグできる仕切りがある",divider != null and divider.is_visible_in_tree())
	if not divider: return
	var initial := section_rect("top").size.x
	var start := divider.get_global_rect().get_center()
	await swipe(start,start+Vector2(80,0))
	check("仕切りを右へ80px動かすと左が広く右が狭まる",absf(section_rect("top").size.x-initial-80) <= 3 and section_rect("iso").size.x < initial)
	start = divider.get_global_rect().get_center()
	await motion(start,root.get_mouse_position())
	var double := InputEventMouseButton.new()
	double.position = start
	double.global_position = start
	double.button_index = MOUSE_BUTTON_LEFT
	double.button_mask = MOUSE_BUTTON_MASK_LEFT
	double.pressed = true
	double.double_click = true
	root.push_input(double,true)
	mouse(start,false)
	await settle()
	check("仕切りのダブルクリックで半分ずつ",absf(section_rect("top").size.x-section_rect("iso").size.x) <= 2)

func rendered() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

# 画面中央の指定領域だけを比較する。ツール欄や状態の文字の変化は数えない。
func changed_pixels(before: Image, after: Image, region: Rect2, stride := 1) -> int:
	var scale := Vector2(after.get_size())/root.get_visible_rect().size
	var pixels := Rect2i(region.position*scale,region.size*scale).intersection(Rect2i(Vector2i.ZERO,after.get_size()))
	var changed := 0
	for y in range(pixels.position.y,pixels.end.y,stride):
		for x in range(pixels.position.x,pixels.end.x,stride):
			if before.get_pixel(x,y) != after.get_pixel(x,y): changed += 1
	return changed

func local_patch(side: String, cell: Vector2i, radius: int) -> Rect2:
	return Rect2(screen_at(side,cell)-Vector2.ONE*radius,Vector2.ONE*radius*2).intersection(section_rect(side))

func items(side: String, kind: String) -> PackedVector2Array:
	return split.pane(side).overlay_items.get(kind,PackedVector2Array())

func painting_and_selection() -> void:
	await key(KEY_N)
	await number("HeightBrushSize",3)
	await number("PaintOpacity",100)
	ed._height_ui.set_paint_height(19)
	var before: PackedInt32Array = ed.map.heights.duplicate()
	var from_left := PackedInt32Array()
	for side in SIDES:
		var origin := screen_at(side,A)
		var dest := screen_at(side,B)
		await motion(origin,root.get_mouse_position())
		check(side+"に乗せると同じマスの高さを下の帯に表示",split.active == side and ed._hover == A and ed._status.text.contains("(%d, %d)" % [A.x,A.y]))
		mouse(origin,true)
		drag_event(origin,dest)
		mouse(dest,false)
		await settle()
		check(side+"で筆を引くと両端の同じマスが描画の高さ",ed.map.h_at(A) == 19 and ed.map.h_at(B) == 19)
		if side == "top": from_left = ed.map.heights.duplicate()
		else: check("真上と斜めで同じ筆跡を全マス比較",from_left == ed.map.heights)
		await key(KEY_Z,true)
		check(side+"の筆を取り消すと両表示の共通地図が元どおり",before == ed.map.heights)
	var masks := PackedFloat32Array()
	await key(KEY_R)
	for side in SIDES:
		await swipe(screen_at(side,A),screen_at(side,B))
		check(side+"から矩形を選べて内と外を区別",ed.selection_mask.value(A+Vector2i.ONE) == 1 and ed.selection_mask.value(A-Vector2i.ONE) == 0)
		await rendered()
		for other in SIDES:
			check(side+"で選んだ輪郭を"+other+"にも投影",items(other,"selection").size() >= 2)
		if side == "top": masks = ed.selection_mask.values.duplicate()
		else: check("左右で選んだ矩形の全マスが一致",masks == ed.selection_mask.values)
		await key(KEY_Z,true)


func contains_projection(side: String, kind: String, cell: Vector2i) -> bool:
	var points := items(side,kind)
	if points.is_empty(): return false
	var bounds := Rect2(points[0],Vector2.ZERO)
	for p in points: bounds = bounds.expand(p)
	var pane = split.pane(side)
	return bounds.grow(3).has_point(pane.project_ground(Vector2(cell)+Vector2.ONE*0.5))

func guides() -> void:
	await key(KEY_P)
	await number("HeightBrushSize",5)
	ed._height_ui.set_paint_height(4)
	await motion(screen_at("top",A),root.get_mouse_position())
	var top_active := await rendered()
	for side in SIDES:
		check("筆の中心と輪郭が同じマスを囲む："+side,contains_projection(side,"brush",A))
	await motion(screen_at("iso",A),root.get_mouse_position())
	var iso_active := await rendered()
	for side in SIDES:
		check("対象を変えると同じ輪郭の色が変わる："+side,contains_projection(side,"brush",A) and changed_pixels(top_active,iso_active,local_patch(side,A,80)) > 0)
	await tap(screen_at("iso",A))
	await key_state(KEY_SHIFT,true,false,true)
	await motion(screen_at("iso",B),root.get_mouse_position(),false,false,true)
	await rendered()
	for side in SIDES:
		check("Shift直線の両端は両方の投影で同じマス："+side,contains_projection(side,"line",A) and contains_projection(side,"line",B))
	await key_state(KEY_SHIFT,false)
	await key(KEY_G)
	ed._height_ui.set_paint_height(90)
	ed._height_ui.set_paint_height(14,true)
	var start := screen_at("top",A)
	var end := screen_at("top",B)
	await motion(start,root.get_mouse_position())
	var before := await rendered()
	var map_before: PackedInt32Array = ed.map.heights.duplicate()
	mouse(start,true)
	drag_event(start,end)
	await settle()
	var preview := await rendered()
	for side in SIDES:
		check("離す前に両方にグラデーションの下見が出る："+side,items(side,"gradient").size() >= 2 and changed_pixels(before,preview,local_patch(side,Vector2i(15,10),12)) > 0)
	check("グラデーションの下見の間は地図の全マスが不変",ed.map.heights == map_before)
	mouse(end,false)
	await settle()
	check("確定した始点と終点の高さを左右で共有",ed.map.h_at(A) == 90 and ed.map.h_at(B) == 14)
	await key(KEY_Z,true)
	await key(KEY_M,false,true)
	for side in SIDES:
		start = screen_at(side,A)
		end = screen_at(side,B)
		await motion(start,root.get_mouse_position())
		mouse(start,true)
		drag_event(start,end)
		check("ものさしが"+side+"の始点・終点を読む",ed._ruler.result.get("start") == A and ed._ruler.result.get("end") == B)
		mouse(end,false)
		await settle()
	if not ed._section.is_visible_in_tree(): await choose("ウィンドウ","断面の窓")
	for side in SIDES:
		var cell := A if side == "top" else B
		await motion(screen_at(side,cell),root.get_mouse_position())
		var section_key := InputEventKey.new()
		section_key.keycode = KEY_I
		section_key.physical_keycode = KEY_I
		section_key.alt_pressed = true
		section_key.pressed = true
		root.push_input(section_key,true)
		section_key.pressed = false
		root.push_input(section_key,true)
		await settle()
		var cells: Array = ed._section.cells()
		var on_axis: bool = not cells.is_empty() and cells.has(cell)
		check("断面の位置を"+side+"のマウスから指定",on_axis)
	if ed._section.is_visible_in_tree(): await choose("ウィンドウ","断面の窓")

func cameras() -> void:
	check("初期は見ている所を合わせる",split.linked)
	var before: Vector2 = split.center("top")
	var origin := section_rect("top").get_center()
	await swipe(origin,origin+Vector2(46,20),MOUSE_BUTTON_MIDDLE)
	check("連動中のパンは両方で同じ地図位置を中心にする",before.distance_to(split.center("top")) > 0.1 and split.center("top").distance_to(split.center("iso")) < 0.1)
	await motion(origin,root.get_mouse_position())
	var iso_zoom: float = split.zoom_for("iso")
	var top_zoom: float = split.zoom_for("top")
	await key(KEY_PLUS)
	check("中心を合わせても拡大は操作した側だけ",split.zoom_for("top") > top_zoom and is_equal_approx(split.zoom_for("iso"),iso_zoom))
	await choose("表示",LINK)
	var left: Vector2 = split.center("top")
	var right: Vector2 = split.center("iso")
	origin = section_rect("iso").get_center()
	await swipe(origin,origin-Vector2(42,20),MOUSE_BUTTON_MIDDLE)
	check("連動オフでは右をパンしても左の中心が動かない",not split.linked and left.is_equal_approx(split.center("top")) and right.distance_to(split.center("iso")) > 0.1)
	await choose("表示",LINK)
	check("見ている所を合わせるを再びオンにできる",split.linked)

func fit_side(side: String) -> void:
	var canvas := section_rect(side) if split.enabled else ed._map_space.get_global_rect()
	await motion(canvas.get_center(),root.get_mouse_position())
	await key(KEY_J,true,true)
	await key(KEY_MINUS)
	await settle()

func bench_pos(cell: Vector2i) -> Vector2:
	return screen_at("top",cell) if split.enabled else pos_at(cell)

# 同じ地図・同じ5入力で比較し、毎回「地図の部分更新後の描画完了」までを実測する。
func measure(dual: bool) -> Array:
	ed.replace_map(ed.BattleMap.blank_dict(256,256),false)
	ed.set_mode("height")
	ed.set_view_mode("top")
	if split.enabled != dual: await key(KEY_F2,false,true)
	await key(KEY_P)
	await mode(0)
	await number("HeightBrushSize",128)
	await number("PaintOpacity",100)
	await number("PaintHardness",50)
	ed._height_ui.set_paint_height(196)
	if dual: await fit_side("iso")
	await fit_side("top")
	var sides: Array = SIDES if dual else ["top"]
	var areas := {}
	for side in sides:
		areas[side] = section_rect(side) if dual else ed._map_space.get_global_rect()
	# 更新前と比較する画像を筆の押下後に読み、一番初めの一押しを測定に含めない。
	var prev := bench_pos(Vector2i(90,128))
	await motion(prev,root.get_mouse_position())
	mouse(prev,true)
	var picture := await rendered()
	var changed := {"top":0,"iso":0}
	var cpu := PackedFloat64Array()
	var frame := PackedFloat64Array()
	var partial := true
	var start_count: int = ed.history.undo_count()
	for x in [106,122,138,154,170]:
		var next := bench_pos(Vector2i(x,128))
		var revision: int = ed.overview.update_count
		await RenderingServer.frame_post_draw
		var t := Time.get_ticks_usec()
		drag_event(prev,next)
		var back := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		for attempt in 3:
			if ed.overview.update_count > revision: break
			await RenderingServer.frame_post_draw
		var drawn := Time.get_ticks_usec()
		cpu.append((back-t)/1000.0)
		frame.append((drawn-t)/1000.0)
		partial = partial and ed.overview.update_count > revision and ed.overview.last_update_cells > 0 and ed.overview.last_update_cells < 65536
		# 計測時刻を確定した後で実際の２枚を読んで、各窓の中身が更新されたことを検査。
		var current := root.get_texture().get_image()
		for side in sides:
			var box: Rect2 = areas[side]
			if changed_pixels(picture,current,box.grow(-12),3) > 0: changed[side] += 1
		picture = current
		prev = next
	mouse(prev,false)
	await settle()
	var label := "2画面" if dual else "1画面"
	check(label+"は5回すべて全体より小さい範囲を更新",partial)
	check(label+"で一筆の履歴と終点の高さが変わる",ed.history.undo_count() == start_count+1 and ed.map.h_at(Vector2i(170,128)) > 4)
	for side in sides:
		check(label+"・"+side+"の表示は5回とも実画素が変化",changed[side] == 5)
		var box: Rect2 = areas[side]
		print(label+"・"+side+"の表示領域 ",box.size)
	print(label+"・256×256・直径128・硬さ50%（ms） 入力処理 ",cpu," ／ 入力から描画完了 ",frame)
	return [cpu,frame]

func performance_comparison() -> void:
	await choose("表示",SINGLE)
	await key(KEY_P)
	await details(true)
	await switched("PaintSmoothing",false)
	await switched("PaintIncremental",false)
	await number("PaintSpacing",10)
	await number("PaintAspect",1)
	await number("PaintAngle",0)
	await details(false)
	await shape("丸")
	var single := await measure(false)
	var dual := await measure(true)
	print("5回の平均（1画面／2画面、ms） 入力処理 %.3f ／ %.3f、入力から描画完了 %.3f ／ %.3f" % [average_ms(single[0]),average_ms(dual[0]),average_ms(single[1]),average_ms(dual[1])])
	await motion(screen_at("top",Vector2i(125,110)),root.get_mouse_position())
	var image := await rendered()
	var path := "user://TASK-063/split-view.png"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	check("1920×1080の左右の地図と大きい筆の画面写真を保存",image.get_size() == Vector2i(1920,1080) and image.save_png(path) == OK)
	print("画面写真 "+ProjectSettings.globalize_path(path))

func average_ms(samples: PackedFloat64Array) -> float:
	var total := 0.0
	for t in samples: total += t
	return total / samples.size()
