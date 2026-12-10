# TASK-040。距離と高さを手計算した地図で測り、実画面でクリック・ドラッグを送る。
# カーブの編集、下見、取り消し、斜め・真上の両方を通して検査する。
extends SceneTree

const MathPath := "res://scripts/editor/shape_math.gd"
const CurveModel := preload("res://scripts/editor/shape_curve.gd")
const CurveEdit := preload("res://scripts/editor/curve_edit.gd")
const SectionView := preload("res://scripts/editor/section_view.gd")
const CENTER := Vector2i(20,20)

var ed
var tool
var ok := 0
var ng := 0


# 期待値と実測値を記録する。
func check(label: String, got, want) -> void:
	if got == want:
		ok += 1
		print("OK ", label)
	else:
		ng += 1
		print("NG ", label, "　結果=", got, "　期待=", want)


# 部品の再配置と地図の入力処理を待つ。
func settle() -> void:
	for i in 3:
		await process_frame


# 実ウィンドウの寸法を揃え、試験終了後に部品を解放する。
func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	await settle()
	root.size = Vector2i(1920,1080)
	ed = load("res://scenes/editor.tscn").instantiate()
	ed.section_open = true  # #813：断面の窓は閉じて始まる。この試験は開いた窓を使う
	root.add_child(ed)
	await settle()
	var mouse_before := root.get_mouse_position()
	check("形の計算のスクリプトがある", ResourceLoader.exists(MathPath), true)
	if ResourceLoader.exists(MathPath):
		flat_map()
		var math = load(MathPath)
		test_distances(math)
		test_compute(math)
	await test_tool()
	root.warp_mouse(mouse_before)
	ed.queue_free()
	await settle()
	check("終了前に地図エディターを解放", not is_instance_valid(ed), true)
	print("形を作る道具の試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)


# 40×40の均一な草地を開き、地図と履歴を毎回初期化する。
func flat_map(h := 4) -> void:
	var data: Dictionary = ed.BattleMap.blank_dict(40,40)
	for y in 40:
		data.height[y] = ("%02x" % h).repeat(40)
	ed._open_dict(data)
	ed.look_at_cell(Vector2(20.5,20.5))
	ed.camera.force_update_scroll()


# 1・2：線分への垂線、両端の外、退化した線分を区別する。
func test_distances(math) -> void:
	var a := Vector2i(2,3)
	var b := Vector2i(8,3)
	check("回す：3対4の距離を半径10で割る", math.dist_revolve(Vector2i(5,7),a,10), 0.5)
	check("回す：半径０は１にする", math.dist_revolve(Vector2i(5,7),a,0), 5.0)
	check("沿わせる：線分の途中への垂線", math.dist_sweep(Vector2i(5,6),a,b,2), 1.5)
	check("沿わせる：始点より外では始点からの距離", math.dist_sweep(Vector2i(-1,7),a,b,2), 2.5)
	check("沿わせる：終点より外では終点からの距離", math.dist_sweep(Vector2i(11,7),a,b,2), 2.5)
	check("沿わせる：長さ０では点からの距離", math.dist_sweep(Vector2i(5,7),a,a,2), 2.5)
	# 斜めの軸を使い、一方の成分だけで計算する誤りを検出する。
	b = a + Vector2i(4,4)
	for pair in [[a,0.0], [b,1.0], [a+Vector2i(4,0),0.5], [a-Vector2i(2,2),-0.5], [b+Vector2i(2,2),1.5]]:
		check("端から：向きに沿った位置 %s" % pair[0], math.dist_edge(pair[0],a,b), pair[1])
	check("端から：長さ０は０", math.dist_edge(b,a,a), 0.0)
	for pair in [["replace",7.5],["add",15.0],["max",12.0],["min",7.5],["未登録",7.5]]:
		check("混ぜ方：" + pair[0], math.blend(pair[0],12,7.5,3.0), pair[1])


# 3～7：変わらないマスは辞書から省けるため、元の高さで補う。
func test_compute(math) -> void:
	var m = ed.map
	var hill = CurveModel.preset("hill")
	var r: Dictionary = math.compute(m,"revolve",CENTER,CENTER,10,4,20,hill,"replace")
	check("回す：中心は24", r.get(CENTER), 24)
	check("回す：半径の半分は14", r.get(Vector2i(25,20)), 14)
	check("回す：円周の高さは４", r.get(Vector2i(30,20),4), 4)
	check("回す：円外は辞書にない", r.has(Vector2i(31,20)), false)
	var sweep: Dictionary = math.compute(m,"sweep",Vector2i(5,10),Vector2i(30,10),3,4,20,hill,"replace")
	check("沿わせる：線分上は最大24", sweep.get(Vector2i(15,10)), 24)
	check("沿わせる：幅の外は辞書にない", sweep.has(Vector2i(15,14)), false)
	var edge: Dictionary = math.compute(m,"edge",Vector2i.ZERO,Vector2i(39,0),3,4,30,hill,"replace")
	var monotone := true
	var last := 35
	for x in 40:
		var v: int = edge.get(Vector2i(x,17),4)
		monotone = monotone and v <= last
		last = v
	check("端から：横に進むほど低くなる", monotone, true)
	check("端から：始めと終わりの高さ", [edge.get(Vector2i(0,17)),edge.get(Vector2i(39,17),4)], [34,4])
	var reverse_curve = CurveModel.preset("bowl")
	var limits: Dictionary = math.compute(m,"edge",Vector2i(10,15),Vector2i(20,15),3,4,30,reverse_curve,"replace")
	check("端から：始点より手前は範囲外", limits.has(Vector2i(9,38)), false)
	check("端から：終点を越えた遠い列も終点の高さ", limits.get(Vector2i(38,38)), 34)
	m.heights[m.idx(CENTER)] = 50
	for pair in [["max",50],["min",24],["add",70]]:
		var mixed: Dictionary = math.compute(m,"revolve",CENTER,CENTER,10,4,20,hill,pair[0])
		check("山の高さ50と混ぜる：" + pair[0], mixed.get(CENTER,50), pair[1])
	for pair in [[25,-20,5],[4,-20,0],[250,20,255]]:
		var bounded: Dictionary = math.compute(m,"revolve",CENTER,CENTER,10,pair[0],pair[1],hill,"replace")
		check("基準%dに高さ%+dを適用" % [pair[0],pair[1]], bounded.get(CENTER), pair[2])
	var rounded: Dictionary = math.compute(m,"revolve",CENTER,CENTER,10,4,21,hill,"replace")
	check("高さ14.5を整数15に四捨五入", rounded.get(Vector2i(25,20)), 15)


# 道具キーの押下と解放を実際のウィンドウに送る。
func keypress(code: Key, alt := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.alt_pressed = alt
		event.pressed = down
		root.push_input(event, true)
	await settle()


# 地図座標を、現在の投影とカメラに合わせてウィンドウの座標にする。
func cell_pixel(c: Vector2i) -> Vector2:
	var p: Vector2 = Vector2(c) + Vector2(0.5,0.5)
	return ed.get_canvas_transform() * ed.to_screen(p.x,p.y,ed.view.renderer.ground_at(p.x,p.y))


# マウス移動は実座標と入力イベントの両方へ反映する。
func pointer(pixel: Vector2, held := false) -> void:
	root.warp_mouse(pixel)
	var motion := InputEventMouseMotion.new()
	motion.position = pixel
	motion.global_position = pixel
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(motion, true)
	await settle()


# GUIを経由する左ボタンの押下または解放。
func button(pixel: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = pixel
	event.global_position = pixel
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	root.push_input(event, true)


# 地図の指定マスでクリックを完了する。
func click_cell(c: Vector2i) -> void:
	var p := cell_pixel(c)
	await pointer(p)
	button(p,true)
	button(p,false)
	await settle()


# 下の窓で表示されている、指定したスクリプトの部品を返す。
func visible_dock_item(script) -> Control:
	var dock: Control = ed.find_child("BottomDock",true,false)
	for child in dock.find_children("*","Control",true,false):
		if child.get_script() == script and child.is_visible_in_tree():
			return child
	return null


# 画面上の選択肢から種類・混ぜ方を選ぶ。
func pick_option(title: String) -> void:
	var quick: Control = ed.find_child("QuickBar",true,false)
	for select: OptionButton in quick.find_children("*","OptionButton",true,false):
		if select.is_visible_in_tree():
			for i in select.item_count:
				if select.get_item_text(i) == title:
					select.get_popup().index_pressed.emit(i)
					await settle()
					return
	check("よく使う設定に選択肢がある：" + title,false,true)


# 半径と高さは値域が異なるため、別々の入力欄として探す。
func quick_number(lo: int, hi: int) -> Range:
	var quick: Control = ed.find_child("QuickBar",true,false)
	for control: Range in quick.find_children("*","Range",true,false):
		if control.is_visible_in_tree() and control.min_value == lo and control.max_value == hi:
			return control
	return null


# 8：既存の番号、道具列、キー、設定の置き場を照合する。
func test_tool() -> void:
	flat_map()
	var legacy := []
	for i in 9:
		legacy.append(ed.tools[i].title)
	check("道具０～８番の名前と順序", legacy, ["地形を塗る","高さ","岸の形","物を置く","地点","区域","効果範囲","配置区域","守り"])
	ed.set_mode("terrain")
	await keypress(KEY_J)
	check("Ｊキーで高さのモードの形を作る道具へ", [ed.mode,ed.tools[ed.tool_i].title], ["height","形を作る"])
	if ed.tools[ed.tool_i].title != "形を作る":
		return
	tool = ed.tools[ed.tool_i]
	var grid: Control = ed.find_child("HeightToolGrid",true,false)
	var legacy_items := []
	for button: Button in grid.get_children():
		if not button.is_visible_in_tree(): continue
		for popup: PopupMenu in button.find_children("*", "PopupMenu", false, false):
			for i in popup.item_count:
				var caption := popup.get_item_text(i)
				if caption in ["矩形選択", "ブラシ", "形を作る", "守り"]: legacy_items.append(caption)
	check("高さの格子に従来の三道具が並び、守りを除き、形を作る道具を選択", [legacy_items, ed._height_ui.selected_id], [["矩形選択", "ブラシ", "形を作る"], "shape"])
	check("道具の初期設定", [tool.kind,tool.radius,tool.height,tool.base_from_click,tool.mode], ["revolve",12,24,true,"max"])
	check("道具の初期カーブは丘", tool.shape.to_points(), CurveModel.preset("hill").to_points())
	var status: String = ed._status.text
	check("状態欄に種類・半径・高さ・混ぜ方を表示", status.contains("回す") and status.contains("12") and status.contains("+24") and status.contains("高い方"), true)
	var headings := []
	var inspector: Control = ed.find_child("HeightOptions",true,false)
	for fold: FoldableContainer in inspector.find_children("*","FoldableContainer",true,false):
		if fold.is_visible_in_tree():
			headings.append(fold.title)
	var base_heading := headings.find("下の高さ")
	check("詳しい設定に下の高さ、説明の順で表示", base_heading >= 0 and headings.find("説明") > base_heading, true)
	var r := quick_number(1,256)
	var h := quick_number(-255,255)
	check("帯に半径と正負の高さの入力がある", r != null and h != null, true)
	if r == null or h == null:
		return
	r.value = 10
	h.value = 20
	await pick_option("置き換え")
	check("帯の設定が道具に反映", [tool.radius,tool.height,tool.mode], [10,20,"replace"])
	check("下の窓にカーブを表示", visible_dock_item(CurveEdit) != null, true)
	for view in ["iso","top"]:
		await test_click_and_undo(view)
	await test_drags()
	await test_base_controls()
	await test_mask_and_snap()
	await test_curve()


# 9・13：同じクリック・高さ・全マスの取り消しを両視点で確認。
func test_click_and_undo(view: String) -> void:
	ed.set_view_mode(view)
	flat_map()
	await settle()
	check("クリック時の表示：" + view, ed.view_mode, view)
	var before: PackedInt32Array = ed.map.heights.duplicate()
	var n: int = ed.history.undo_count()
	await click_cell(CENTER)
	check(view + "で中心・半径の半分・外側の高さ", [ed.map.h_at(CENTER),ed.map.h_at(Vector2i(25,20)),ed.map.h_at(Vector2i(31,20))], [24,14,4])
	check(view + "のクリックを一件で記録", ed.history.undo_count(), n+1)
	check(view + "の履歴の名前", ed.history.undo_label(), "形を作る")
	ed.undo()
	check(view + "で全マスが元の高さに戻る", ed.map.heights == before, true)
	check(view + "で履歴件数も元に戻る", ed.history.undo_count(), n)


# キャッシュの更新と描画完了を待って画面の実画素を取得する。
func frame_image() -> Image:
	await settle()
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


# 10：線を引く途中は着色された下見だけが変わり、離したところで確定する。
func test_drags() -> void:
	flat_map()
	await pick_option("沿わせる")
	quick_number(1,256).value = 3
	var a := Vector2i(13,20)
	var b := Vector2i(27,20)
	await pointer(cell_pixel(a))
	var before := await frame_image()
	var start := cell_pixel(a)
	var end := cell_pixel(b)
	button(start,true)
	await pointer(end,true)
	var preview := await frame_image()
	var center := Vector2i(cell_pixel(CENTER))
	var inside := Rect2i(center-Vector2i(12,110),Vector2i(24,220))
	var outside := Rect2i(center-Vector2i(12,175),Vector2i(24,22))
	check("ドラッグ中は地図の中央の高さを保持", ed.map.h_at(CENTER), 4)
	check("線分の途中に実画面の下見が出る", before.get_region(inside).get_data() != preview.get_region(inside).get_data(), true)
	check("半径の外には下見が出ない", before.get_region(outside).get_data() == preview.get_region(outside).get_data(), true)
	button(end,false)
	await settle()
	check("沿わせるドラッグの始点・途中・終点・範囲外", [ed.map.h_at(a),ed.map.h_at(CENTER),ed.map.h_at(b),ed.map.h_at(CENTER+Vector2i(0,4))], [24,24,24,4])
	check("沿わせるドラッグの履歴", [ed.history.undo_count(),ed.history.undo_label()], [1,"形を作る"])
	ed.undo()
	await pick_option("端から")
	await pointer(cell_pixel(a))
	button(cell_pixel(a),true)
	await pointer(cell_pixel(b),true)
	button(cell_pixel(b),false)
	await settle()
	check("端からのドラッグはクリックした向きの斜面", [ed.map.h_at(a),ed.map.h_at(CENTER),ed.map.h_at(b)], [24,14,4])
	check("端からは離れた列にも届き、後ろは保持", [ed.map.h_at(Vector2i(13,2)),ed.map.h_at(Vector2i(12,2))], [24,4])
	check("端からのドラッグの履歴", [ed.history.undo_count(),ed.history.undo_label()], [1,"形を作る"])
	ed.undo()


# 11：高さの道具の入力欄で指定した刻みを引き継ぎ、保護マスだけは上書きしない。
func test_mask_and_snap() -> void:
	flat_map(6)
	ed._height_ui.select_tool("ramp")
	await settle()
	var snap := quick_number(1,32)
	check("高さの刻みの入力欄がある", snap != null, true)
	if snap == null:
		return
	snap.value = 6
	await keypress(KEY_J)
	await pick_option("回す")
	quick_number(1,256).value = 10
	var masked: Array[Vector2i] = [CENTER]
	ed.mask_set(masked,true)
	await click_cell(CENTER)
	check("守った中心は高さ６のまま", ed.map.h_at(CENTER), 6)
	check("守りの外の半径の半分は16から18に丸める", ed.map.h_at(CENTER+Vector2i(5,0)), 18)
	var multiples := true
	for value in ed.map.heights:
		if value % 6 != 0:
			multiples = false
			break
	check("刻み６で地図全体が６の倍数", multiples, true)
	ed.undo()
	ed._height_ui.select_tool("ramp")
	await settle()
	quick_number(1,32).value = 1
	await keypress(KEY_J)


# 12：同じ地図の同じ位置をカーブ編集前後にクリックして比較する。
func test_curve() -> void:
	flat_map()
	await keypress(KEY_H, true)
	check("高さの道具へ戻すと断面を表示", visible_dock_item(SectionView) != null and visible_dock_item(CurveEdit) == null, true)
	await keypress(KEY_J)
	var edit = visible_dock_item(CurveEdit)
	check("形の道具へ戻るとカーブを表示", edit != null and visible_dock_item(SectionView) == null, true)
	if edit == null:
		return
	await click_cell(CENTER)
	check("編集前の丘の中心は24", ed.map.h_at(CENTER), 24)
	ed.undo()
	var start: Vector2 = edit.get_global_transform_with_canvas() * edit.to_view(Vector2(0,1))
	var finish: Vector2 = edit.get_global_transform_with_canvas() * edit.to_view(Vector2(0,0.25))
	await pointer(start)
	button(start,true)
	await pointer(finish,true)
	button(finish,false)
	await settle()
	check("下の窓の左ドラッグでカーブの中心を四分の一へ", absf(tool.shape.sample(0)-0.25) < 0.005, true)
	await click_cell(CENTER)
	check("編集後の丘の中心は９", ed.map.h_at(CENTER), 9)
	check("カーブ操作は地図の編集履歴を増やさない", ed.history.undo_count(), 1)


# 始点の地面から数値指定へ切り替え、負の高さでくぼみを作って設定の反映を確認。
func test_base_controls() -> void:
	flat_map()
	await pick_option("回す")
	var use_ground: CheckBox
	var base: SpinBox
	var inspector: Control = ed.find_child("HeightOptions",true,false)
	for option: CheckBox in inspector.find_children("*","CheckBox",true,false):
		if option.is_visible_in_tree():
			use_ground = option
	for spin: SpinBox in inspector.find_children("*","SpinBox",true,false):
		if spin.is_visible_in_tree() and spin.min_value == 0 and spin.max_value == 255:
			base = spin
	check("詳細の下の高さに切替と数値入力を表示", use_ground != null and base != null, true)
	if use_ground == null or base == null:
		return
	var scroll: Node = use_ground.get_parent()
	while scroll != null and not (scroll is ScrollContainer): scroll = scroll.get_parent()
	if scroll is ScrollContainer:
		scroll.ensure_control_visible(use_ground)
		await settle()
	var at := use_ground.get_global_rect().get_center()
	button(at,true)
	button(at,false)
	await settle()
	base.value = 35
	quick_number(-255,255).value = -10
	await click_cell(CENTER)
	check("手入力した基準35と高さ－10から中心25", ed.map.h_at(CENTER), 25)
	check("手入力の基準は円周で35", ed.map.h_at(CENTER+Vector2i(tool.radius,0)), 35)
	ed.undo()
	button(at,true)
	button(at,false)
	quick_number(-255,255).value = 20
	await settle()
