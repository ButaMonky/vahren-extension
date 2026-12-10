# TASK-057。選択値を独立に計算し、実際のドラッグ・履歴・地図の編集結果と比べる。
extends "res://tests/editor_gimp_keys.gd"

const Mask := preload("res://scripts/editor/selection_mask.gd")
const FIRST := Rect2i(8,6,9,8)
const SECOND := Rect2i(13,10,8,7)

func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920,1080)
	var pointer := root.get_mouse_position()
	temp_dir = OS.get_temp_dir().path_join("vahren-057-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(temp_dir)
	test_mask_values()
	await start_editor()
	ed.section_open = true  # #813：断面の窓は閉じて始まる。この試験は開いた窓を使う
	ed._select_tool(ed.tool_i)
	await settle()
	await fresh_map()
	await shapes_and_modifiers()
	await handles_and_fields()
	await commands_and_tabs()
	await weighted_editors()
	root.warp_mouse(pointer)
	ed.queue_free()
	await settle()
	for filename in DirAccess.get_files_at(temp_dir): DirAccess.remove_absolute(temp_dir.path_join(filename))
	DirAccess.remove_absolute(temp_dir)
	print("選択範囲の仕組みの試験：成功 %d、失敗 %d" % [ok,ng])
	quit(0 if ng == 0 else 1)

# 四演算は仕様書の値、ぼかしは対称・単調な減衰と再現性で検査する。
func test_mask_values() -> void:
	var dims := Vector2i(23,23)
	var p := Vector2i(11,11)
	var a := Mask.new(dims)
	var b := Mask.new(dims)
	check("地図と同じ寸法の小数配列", a.dimensions == dims and a.values is PackedFloat32Array and a.values.size() == 529)
	check("最初は未選択", a.is_empty() and not a.active)
	a.set_value(p,0.8)
	b.set_value(p,0.5)
	for pair in [["replace",0.5],["add",0.8],["subtract",0.4],["intersect",0.5]]:
		var result = a.copy()
		result.combine(b,pair[0])
		check("0.8と0.5を%sした選択値" % pair[0], is_equal_approx(result.value(p),pair[1]))
	check("合成しても入力の二つの範囲は元の値", is_equal_approx(a.value(p),0.8) and is_equal_approx(b.value(p),0.5))
	check("一マスのbounds", a.bounds() == Rect2i(p,Vector2i.ONE))
	a.invert()
	check("反転して小数は0.2、もとの範囲外は1", is_equal_approx(a.value(p),0.2) and is_equal_approx(a.value(Vector2i.ZERO),1.0))
	a.all()
	check("全選択では全要素1・全地図のbounds", a.active and not a.is_empty() and a.values.count(1.0) == 529 and a.bounds() == Rect2i(Vector2i.ZERO,dims))
	a.invert()
	check("全選択の反転は選択中で全マス0", a.active and a.is_empty() and a.values.count(0.0) == 529)
	a.clear()
	check("解除は未選択になり全マス0", not a.active and a.is_empty() and a.bounds().size == Vector2i.ZERO)
	for y in range(6,17):
		for x in range(6,17): a.set_value(Vector2i(x,y),1.0)
	var same = a.copy()
	a.feather(2)
	same.feather(2)
	var inside: float = a.value(Vector2i(6,11))
	var outside: float = a.value(Vector2i(5,11))
	check("ぼかしは中央が1に近く遠くは0に近い", a.value(p) > 0.97 and a.value(Vector2i(0,0)) < 0.01)
	check("縁の内外に連続した小数ができる", inside > 0.5 and inside < 1 and outside > 0 and outside < 0.5)
	check("同じ距離の上下左右は同じ値", is_equal_approx(inside,a.value(Vector2i(11,6))) and is_equal_approx(outside,a.value(Vector2i(17,11))))
	check("同じ入力のぼかしは全マスで再現できる", a.values == same.values)

func option(text: String) -> Button:
	for button: Button in ed._height_ui.options.find_children("*","Button",true,false):
		if button.is_visible_in_tree() and button.text == text: return button
	check("選択の設定に「%s」がある" % text,false)
	return null

func press_option(text: String) -> void:
	var b := option(text)
	if b == null: return
	var panel := b.get_parent_control()
	while panel and not panel is ScrollContainer: panel = panel.get_parent_control()
	if panel:
		(panel as ScrollContainer).ensure_control_visible(b)
		await settle()
	await tap(b.get_global_rect().get_center())

func toggle(text: String, on: bool) -> void:
	var b := option(text)
	if b and b.button_pressed != on: await press_option(text)

func drag_region(start: Vector2i, end: Vector2i, ctrl := false, shift := false, after_ctrl := false, after_shift := false, alt := false) -> void:
	var a := pos_at(start)
	var b := pos_at(end)
	await motion(a,root.get_mouse_position(),false,ctrl,shift,alt)
	mouse(a,true,ctrl,shift,alt)
	# 物理ポインター移動に続いて、試す修飾付きのドラッグと解放を直接送る。
	if after_ctrl: await key_state(KEY_CTRL,true,true)
	if after_shift: await key_state(KEY_SHIFT,true,false,true)
	await motion(b,a,true,ctrl or after_ctrl,shift or after_shift,alt)
	mouse(b,false,ctrl or after_ctrl,shift or after_shift,alt)
	if after_ctrl: await key_state(KEY_CTRL,false)
	if after_shift: await key_state(KEY_SHIFT,false)
	await settle()

# 全マスを独立な矩形の包含判定で比べる。境界および範囲外も含む。
func matches_ranges(first: Rect2i, second := Rect2i(), combine := "replace") -> bool:
	for y in ed.map.height:
		for x in ed.map.width:
			var cell := Vector2i(x,y)
			var expected := first.has_point(cell)
			match combine:
				"add": expected = expected or second.has_point(cell)
				"subtract": expected = expected and not second.has_point(cell)
				"intersect": expected = expected and second.has_point(cell)
			if not is_equal_approx(ed.selection_mask.value(cell),1.0 if expected else 0.0): return false
	return true

func make_rectangle(rect: Rect2i) -> void:
	await key(KEY_A,true,true)
	await key(KEY_R)
	await press_option("置き換え")
	await drag_region(rect.position,rect.end-Vector2i.ONE)

func shapes_and_modifiers() -> void:
	await make_rectangle(FIRST)
	check("矩形のドラッグは両端を含む9×8マスだけを選ぶ", matches_ranges(FIRST))
	check("矩形選択の履歴の名前", ed.history.undo_label() == "矩形選択")
	for by_key in [false,true]:
		for spec in [["置き換え","replace",false,false],["加算","add",false,true],["減算","subtract",true,false],["交差","intersect",true,true]]:
			await make_rectangle(FIRST)
			if not by_key: await press_option(spec[0])
			# 既存選択の内側は移動の操作になるので、外にある角から同じ矩形を引く。
			await drag_region(SECOND.end-Vector2i.ONE,SECOND.position,by_key and spec[2],by_key and spec[3])
			var good := matches_ranges(SECOND) if spec[1] == "replace" else matches_ranges(FIRST,SECOND,spec[1])
			check(("開始前の修飾" if by_key else "左のボタン") + "の" + spec[0] + "を地図全体で比較",good)
	await make_rectangle(FIRST)
	await key(KEY_A,true,true)
	var p := Vector2i(12,8)
	await drag_region(p,p+Vector2i(5,2),false,false,false,true)
	check("開始後Shiftは長辺にそろえた6×6の正方形",matches_ranges(Rect2i(p,Vector2i(6,6))))
	await key(KEY_A,true,true)
	await drag_region(p,p+Vector2i(3,2),false,false,true)
	check("開始後Ctrlは始点を中心に左右3、上下2",matches_ranges(Rect2i(p-Vector2i(3,2),Vector2i(7,5))))
	await make_rectangle(FIRST)
	await drag_region(FIRST.position+Vector2i(3,3),FIRST.position+Vector2i(5,4),false,false,false,false,true)
	check("Altドラッグで値を変えず選択の形だけ移動",matches_ranges(Rect2i(FIRST.position+Vector2i(2,1),FIRST.size)))
	await key(KEY_A,true,true)
	await key(KEY_E)
	await toggle("アンチエイリアス",false)
	await drag_region(Vector2i(10,7),Vector2i(18,15))
	var binary := true
	for y in ed.map.height:
		for x in ed.map.width:
			var distance := Vector2(x-14,y-11).length()
			var expected := distance <= 4.5
			if not is_equal_approx(ed.selection_mask.value(Vector2i(x,y)), 1.0 if expected else 0.0): binary = false
	check("直径9マスの円内だけが1、円外が0",binary)
	await key(KEY_A,true,true)
	await drag_region(p,p+Vector2i(6,2),false,false,false,true)
	check("楕円の開始後Shiftで縦横7マスの正円",ed.selection_mask.bounds() == Rect2i(p,Vector2i(7,7)) and ed.selection_mask.value(p) == 0 and ed.selection_mask.value(p+Vector2i(3,3)) == 1)
	await key(KEY_A,true,true)
	await drag_region(p,p+Vector2i(5,2),false,false,true)
	check("楕円の開始後Ctrlで始点を中心に11×5",ed.selection_mask.bounds() == Rect2i(p-Vector2i(5,2),Vector2i(11,5)) and ed.selection_mask.value(p) == 1)
	await key(KEY_A,true,true)
	await toggle("アンチエイリアス",true)
	await drag_region(Vector2i(10,7),Vector2i(18,15))
	var partial := 0
	for v: float in ed.selection_mask.values:
		if v > 0 and v < 1: partial += 1
	check("アンチエイリアスで円の縁だけに中間値が生まれる", partial > 0 and ed.selection_mask.value(Vector2i(14,11)) == 1 and ed.selection_mask.value(Vector2i(9,11)) == 0)
	await key(KEY_A,true,true)
	await key(KEY_R)
	await toggle("境界をぼかす",true)
	var radius := ed._height_ui.options.find_child("SelectionFeatherRadius",true,false) as SpinBox
	check("ぼかしの初期半径は3マス", radius != null and radius.value == 3)
	await drag_region(FIRST.position,FIRST.end-Vector2i.ONE)
	check("チェックしたぼかしは矩形の外にも値が広がる", ed.selection_mask.value(FIRST.position+Vector2i(-1,3)) > 0 and ed.selection_mask.value(FIRST.position+Vector2i(4,3)) > 0.8)
	await toggle("境界をぼかす",false)
	await key(KEY_A,true,true)
	await toggle("角を丸める",true)
	radius = ed._height_ui.options.find_child("SelectionCornerRadius",true,false) as SpinBox
	if radius: radius.value = 4
	await drag_region(FIRST.position,FIRST.end-Vector2i.ONE)
	check("角を丸めると角は外れ内側は残る", ed.selection_mask.value(FIRST.position) < 0.5 and ed.selection_mask.value(FIRST.position+Vector2i(4,3)) == 1)
	await toggle("角を丸める",false)


func drag_pixels(from: Vector2, to: Vector2) -> void:
	await motion(from,root.get_mouse_position())
	mouse(from,true)
	await motion(to,from,true)
	mouse(to,false)
	await settle()

# 八方向の取っ手を独立に測った境界から動かし、Enter・Escの実際の結果まで確認する。
func handles_and_fields() -> void:
	for direction: Vector2i in [Vector2i(-1,-1),Vector2i(0,-1),Vector2i(1,-1),Vector2i(1,0),Vector2i(1,1),Vector2i(0,1),Vector2i(-1,1),Vector2i(-1,0)]:
		await make_rectangle(FIRST)
		var rect := Rect2(FIRST)
		var corner := rect.get_center() + rect.size * Vector2(direction) * 0.5
		var from: Vector2 = ed.get_canvas_transform() * ed.to_screen(corner.x,corner.y,0)
		var to := from + (pos_at(Vector2i(16,12)+direction*2)-pos_at(Vector2i(16,12)))
		await drag_pixels(from,to)
		var low := FIRST.position + direction.min(Vector2i.ZERO)*2
		var high := FIRST.end + direction.max(Vector2i.ZERO)*2
		await key(KEY_ENTER)
		check("取っ手 %s を動かしEnterで確定" % direction,matches_ranges(Rect2i(low,high-low)))
	await make_rectangle(FIRST)
	var edge: Vector2 = ed.get_canvas_transform() * ed.to_screen(FIRST.end.x,FIRST.end.y,0)
	await drag_pixels(edge,edge+pos_at(Vector2i(18,14))-pos_at(Vector2i(16,12)))
	await key(KEY_ESCAPE)
	check("取っ手のEscは確定前の範囲に戻す",matches_ranges(FIRST))
	for pair in [["SelectionX",9],["SelectionY",7],["SelectionWidth",7],["SelectionHeight",5]]:
		var spin := ed._height_ui.options.find_child(pair[0],true,false) as SpinBox
		check("数値を打てる欄："+pair[0],spin != null and spin.is_visible_in_tree())
		if spin:
			spin.get_line_edit().text = str(pair[1])
			spin.apply()
			await settle()
	await key(KEY_ENTER)
	check("入力した位置と寸法を確定",matches_ranges(Rect2i(9,7,7,5)))

# 履歴・全選択・反転・解除・タブ間の独立性。表示はマスの値と描画を別々に見る。
func commands_and_tabs() -> void:
	await make_rectangle(FIRST)
	var selected := ed.selection_mask.values.duplicate()
	await key(KEY_A,true)
	check("Ctrl+Aは全マス1",ed.selection_mask.values.count(1.0) == ed.map.width*ed.map.height)
	await key(KEY_Z,true)
	check("Ctrl+Zで前の矩形に戻る",ed.selection_mask.values == selected)
	await key(KEY_Y,true)
	check("Ctrl+Yで全選択を戻す",ed.selection_mask.values.count(1.0) == ed.map.width*ed.map.height)
	await key(KEY_I,true)
	check("すべてを反転すると編集を保護する全0",ed.selection_mask.active and ed.selection_mask.is_empty())
	await key(KEY_A,true,true)
	check("明示的な選択解除は保護なし",not ed.selection_mask.active)
	await make_rectangle(FIRST)
	var old_i := ed.doc_i
	ed.new_tab(18,15)
	check("別タブの選択は新しい地図の寸法で未選択",ed.selection_mask.dimensions == Vector2i(18,15) and not ed.selection_mask.active)
	await key(KEY_A,true)
	ed.switch_tab(old_i)
	await settle()
	check("元のタブでは矩形の全マスを保持",matches_ranges(FIRST))
	var shown := ed.selection_tool().selection_visible as bool
	var before := ed.selection_mask.values.duplicate()
	await motion(ed._map_space.get_global_rect().get_center()+Vector2(110,-100),root.get_mouse_position())
	await key(KEY_T,true)
	check("Ctrl+Tは値を変えず選択表示だけを反転",ed.selection_mask.values == before and ed.selection_tool().selection_visible != shown)
	await key(KEY_T,true)
	check("Ctrl+Tを戻すと同じ選択を表示",ed.selection_mask.values == before and ed.selection_tool().selection_visible == shown)
	# 部分選択の中心画素と境界付近を比較し、動く点線と選択色も描かれることを見る。
	var weight := Mask.new(Vector2i(ed.map.width,ed.map.height))
	for y in range(6,15):
		for x in range(9,20): weight.set_value(Vector2i(x,y),0.5)
	# ちょうど50%の面の隣に、しきい値をわずかに下回る面を作る。
	for y in range(6,15): weight.set_value(Vector2i(8,y),0.499)
	ed.apply_selection(weight,"表示用の範囲")
	await key(KEY_P)
	await settle()
	var region := Rect2i(Vector2i(pos_at(Vector2i(8,5))),Vector2i(pos_at(Vector2i(21,16))-pos_at(Vector2i(8,5))))
	var shown_image := await sample_region(region)
	var edges: Array[Vector2i] = ed.selection_outline._edges
	var half_edge := false
	var weak_edge := false
	for i in range(0,edges.size(),2):
		var left: Vector2i = edges[i].min(edges[i+1])
		var right: Vector2i = edges[i].max(edges[i+1])
		if left == Vector2i(9,10) and right == Vector2i(9,11): half_edge = true
		if left == Vector2i(8,10) and right == Vector2i(8,11): weak_edge = true
	check("点線は50%の境界にあり、49.9%の外端にはない",half_edge and not weak_edge)
	await create_timer(0.21).timeout
	var animated := await sample_region(region)
	check("同じ形の点線が時間とともに移動する",shown_image.get_data() != animated.get_data())
	await key(KEY_T,true)
	var hidden := await sample_region(region)
	var inside := Vector2i(pos_at(Vector2i(14,10)))-region.position
	check("半分選んだマスの薄い色が表示切替で消える",hidden.get_pixelv(inside) != shown_image.get_pixelv(inside))
	var weak := Vector2i(pos_at(Vector2i(8,10))) - region.position
	check("点線より外の49.9%のマスにも薄い色が付く",hidden.get_pixelv(weak) != shown_image.get_pixelv(weak))
	await key(KEY_T,true)

func sample_region(rect: Rect2i) -> Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image().get_region(rect)

# 編集の基準4、目標24。選択0・0.49・0.5・1のマスで実行結果を比べる。
func row_mask() -> void:
	var mask := Mask.new(Vector2i(ed.map.width,ed.map.height))
	for i in 4: mask.set_value(Vector2i(12+i,10),[0.0,0.49,0.5,1.0][i])
	ed.apply_selection(mask,"小数を含む試験範囲")

func heights_row() -> Array:
	var result := []
	for i in 4: result.append(ed.map.h_at(Vector2i(12+i,10)))
	return result

func weighted_editors() -> void:
	await fresh_map()
	row_mask()
	await key(KEY_P)
	ed._height_ui.set_paint_height(24)
	ed._set_brush(0)
	for i in 4: await tap(pos_at(Vector2i(12+i,10)))
	check("高さのブラシは外4、縁14、中24",heights_row() == [4,14,14,24])
	var soft := Mask.new(Vector2i(ed.map.width,ed.map.height))
	for y in range(4,19):
		for x in range(9,23): soft.set_value(Vector2i(x,y),1.0)
	soft.feather(4)
	ed.apply_selection(soft,"ぼかした境界")
	var border := Vector2i(9,16)
	var weight: float = soft.value(border)
	await tap(pos_at(border))
	check("ガウスぼかしの縁は選択量ぶんだけ筆が効く",weight > 0.4 and weight < 0.7 and ed.map.h_at(border) == roundi(4 + 20*weight))
	row_mask()
	ed.set_mode("terrain")
	await settle()
	var terrain = ed.tools[ed._tool_numbers.tool_terrain]
	terrain.current = "meadow"
	var cells: Array[Vector2i] = [Vector2i(12,10),Vector2i(13,10),Vector2i(14,10),Vector2i(15,10)]
	ed.begin_edit()
	terrain.apply(cells)
	ed.end_edit("地形")
	var ground := []
	for c in cells: ground.append(ed.map.terrain[ed.map.idx(c)])
	check("地形を塗るのは選択量が0.5以上のマスだけ",ground == ["grass","grass","meadow","meadow"])
	var edge = ed.tools[ed._tool_numbers.tool_edge]
	ed.begin_edit()
	edge.apply(cells)
	ed.end_edit("岸")
	var edges := []
	for c in cells: edges.append(ed.map.edge[ed.map.idx(c)])
	check("岸の形も0.49では保持し0.5で変更",edges == [0,0,1,1])
	await fresh_map()
	var height_tool = ed.tools[ed._tool_numbers.tool_height]
	height_tool.snap_step = 1
	row_mask()
	ed._select_tool(ed._tool_numbers.tool_shape)
	var shape = ed.tools[ed._tool_numbers.tool_shape]
	shape.radius = 1
	shape.height = 20
	shape.base_from_click = true
	for i in 4:
		await tap(pos_at(cells[i]))
	check("形を作る道具の丘の高さも選択量を掛ける",heights_row() == [4,14,14,24])
	await fresh_map()
	row_mask()
	ed.clipboard.size = Vector2i(4,1)
	for i in 4: ed.clipboard.tiles[Vector2i(i,0)] = ["meadow",24,1]
	ed.paste_at(cells[0],{"terrain":true,"height":true,"edge":true,"objects":false,"mix":"replace"})
	ground.clear()
	edges.clear()
	for c in cells:
		ground.append(ed.map.terrain[ed.map.idx(c)])
		edges.append(ed.map.edge[ed.map.idx(c)])
	check("貼り付けは各マスの選択量・各層の種類に従う",heights_row() == [4,14,14,24] and ground == ["grass","grass","meadow","meadow"] and edges == [0,0,1,1])
	await fresh_map()
	row_mask()
	await key(KEY_P)
	ed.set_bottom_panel(ed._section)
	var section = ed._section
	section.line_mode = "row"
	section._row = 10
	section.grip = "draw"
	section.band_width = 0
	await settle()
	var begin: Vector2 = section.get_global_transform_with_canvas() * section.point_of(12,24)
	var end: Vector2 = section.get_global_transform_with_canvas() * section.point_of(15,24)
	await drag_pixels(begin,end)
	check("断面をなぞると該当の行だけに選択量が掛かる",heights_row() == [4,14,14,24] and ed.map.h_at(Vector2i(14,11)) == 4)

