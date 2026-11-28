# TASK-058。入力は実際のメニュー・キー・ドラッグから送り、選択された全マスを比較する。
extends "res://tests/editor_selection_core.gd"

const TOOLS_058 := ["free","fuzzy","by_color"]
const AREA := Rect2i(12,9,8,6)
const PREVIOUS := Rect2i(8,6,8,7)
const P := Vector2i(13,10)
const EAST := Vector2i(14,10)
const SOUTH := Vector2i(13,11)
const OVER := Vector2i(12,10)
const DIAGONAL := Vector2i(14,12)
const REMOTE := Vector2i(19,9)

func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920,1080)
	var pointer := root.get_mouse_position()
	temp_dir = OS.get_temp_dir().path_join("vahren-058-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(temp_dir)
	node_added.connect(intercept_dialog)
	await start_editor()
	await fresh_map()
	await free_selection()
	await similar_selection()
	await all_modes()
	ed.queue_free()
	await settle()
	root.warp_mouse(pointer)
	for filename in DirAccess.get_files_at(temp_dir): DirAccess.remove_absolute(temp_dir.path_join(filename))
	DirAccess.remove_absolute(temp_dir)
	print("自由・ファジー・色域の選択の試験：成功 %d、失敗 %d" % [ok,ng])
	quit(0 if ng == 0 else 1)

func choose_shape(id: String) -> void:
	match id:
		"free": await key(KEY_F)
		"fuzzy": await key(KEY_U)
		"by_color": await key(KEY_O,false,true)

func points_for(r: Rect2i) -> Array[Vector2i]:
	return [r.position,Vector2i(r.end.x,r.position.y),r.end,Vector2i(r.position.x,r.end.y)]

func double_click(cell: Vector2i) -> void:
	var pos := pos_at(cell)
	await motion(pos,root.get_mouse_position())
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.pressed = true
	event.double_click = true
	event.position = pos
	event.global_position = pos
	root.push_input(event,true)
	mouse(pos,false)
	await settle()

func outline(r: Rect2i, close: String) -> void:
	var points := points_for(r)
	for i in points.size():
		if i == points.size()-1 and close == "double": await double_click(points[i])
		else: await tap(pos_at(points[i]))
	match close:
		"start": await tap(pos_at(points[0]))
		"enter": await key(KEY_ENTER)

# 誤った頂点を加えてから消す場合も、凸多角形を最初から描く場合と全く同じ結果になる。
func free_selection() -> void:
	await choose_shape("free")
	await toggle("アンチエイリアス",false)
	await toggle("境界をぼかす",false)
	for close in ["start","double","enter"]:
		await key(KEY_A,true,true)
		var previous := ed.history.undo_count()
		await outline(AREA,close)
		check("自由選択を%sで閉じると矩形の内側だけを選ぶ" % close,matches_ranges(AREA))
		check("%sで閉じるまでは履歴を増やさず一手で確定" % close,ed.history.undo_count() == previous+1)
	await key(KEY_A,true,true)
	var points := points_for(AREA)
	await tap(pos_at(points[0]))
	await tap(pos_at(points[1]))
	await tap(pos_at(points[1]+Vector2i(3,1)))
	await key(KEY_BACKSPACE)
	await tap(pos_at(points[2]))
	await tap(pos_at(points[3]))
	await key(KEY_ENTER)
	check("Backspaceで余計な頂点だけ消して元の多角形を作れる",matches_ranges(AREA))
	await key(KEY_A,true,true)
	var a := pos_at(points[0])
	await motion(a,root.get_mouse_position())
	mouse(a,true)
	for i in range(1,points.size()):
		var pos := pos_at(points[i])
		await motion(pos,a,true)
		a = pos
	mouse(a,false)
	await key(KEY_ENTER)
	check("手描きの一続きのドラッグも囲んだマスだけを選ぶ",matches_ranges(AREA))
	await key(KEY_A,true,true)
	await toggle("アンチエイリアス",true)
	await tap(pos_at(Vector2i(10,8)))
	await tap(pos_at(Vector2i(19,9)))
	await double_click(Vector2i(12,16))
	check("斜めの自由選択はアンチエイリアスで縁に小数、内側に1",partial_count() > 0 and ed.selection_mask.value(Vector2i(13,11)) == 1 and ed.selection_mask.value(Vector2i(8,7)) == 0)

func partial_count() -> int:
	var amount := 0
	for weight: float in ed.selection_mask.values:
		if weight > 0 and weight < 1: amount += 1
	return amount

# どの比較方法・つながり方を使ったかを識別できる、小さい島と飛び地を用意する。
func comparison_map() -> void:
	await fresh_map()
	for sample in [[P,20,"meadow"],[EAST,24,"grass"],[SOUTH,16,"meadow"],[OVER,25,"meadow"],[DIAGONAL,20,"meadow"],[REMOTE,20,"meadow"]]:
		ed.set_cell(sample[0],sample[2],sample[1],-1)
	ed.flush()
	await settle()

func matches_cells(cells: Array) -> bool:
	for y in ed.map.height:
		for x in ed.map.width:
			var cell := Vector2i(x,y)
			if not is_equal_approx(ed.selection_mask.value(cell),1.0 if cell in cells else 0.0): return false
	return true

func criterion(label: String) -> void:
	var picker := ed._height_ui.options.find_child("SelectionCriterion",true,false) as OptionButton
	if not picker:
		check("何で比べるかの選択欄",false)
		return
	var row := index_of(picker.get_popup(),label)
	if row >= 0: await press_item(picker.get_popup(),row)

func threshold() -> SpinBox:
	return ed._height_ui.options.find_child("SelectionThreshold",true,false) as SpinBox

func similar_selection() -> void:
	await comparison_map()
	await choose_shape("fuzzy")
	await toggle("アンチエイリアス",false)
	await press_option("置き換え")
	var limit := threshold()
	check("しきい値の初期は4",limit != null and limit.value == 4)
	if not limit: return
	var all_layers := option("全部の層を見る")
	check("ファジーに将来の全部の層の項目がある",all_layers != null)
	await toggle("斜めもつながりとみなす",false)
	for spec in [["高さ",[P,EAST,SOUTH]],["地形",[P,SOUTH,OVER]],["両方",[P,SOUTH]]]:
		await criterion(spec[0])
		await tap(pos_at(P))
		check("ファジーの%s比較はつながった期待マスだけ" % spec[0],matches_cells(spec[1]))
	await criterion("高さ")
	await toggle("斜めもつながりとみなす",true)
	await tap(pos_at(P))
	check("斜めを許せば斜めにだけ接するマスへ届くが飛び地は含まない",matches_cells([P,EAST,SOUTH,DIAGONAL]))
	await toggle("斜めもつながりとみなす",false)
	limit.value = 0
	await tap(pos_at(P))
	check("しきい値0では差0のつながったマスだけ",matches_cells([P]))
	var start := pos_at(P)
	var end := start + Vector2(80,0)
	await motion(start,root.get_mouse_position())
	mouse(start,true)
	await motion(end,start,true)
	mouse(end,false)
	await settle()
	check("右ドラッグでしきい値が増え、元の種に対する選択が広がる",limit.value >= 5 and ed.selection_mask.value(OVER) == 1 and ed.selection_mask.value(REMOTE) == 0)
	var high := limit.value
	await motion(start,end)
	mouse(start,true)
	await motion(start-Vector2(80,0),start,true)
	mouse(start-Vector2(80,0),false)
	await settle()
	check("左に戻すとしきい値と範囲が小さくなる",limit.value < high and ed.selection_mask.value(OVER) == 0)
	await choose_shape("by_color")
	var diagonal := []
	for b: CheckBox in ed._height_ui.options.find_children("*","CheckBox",true,false):
		if b.is_visible_in_tree(): diagonal.append(b.text)
	check("色域の設定には斜めの項目がない",not "斜めもつながりとみなす" in diagonal and "全部の層を見る" in diagonal)
	limit = threshold()
	if not limit: return
	limit.value = 4
	await toggle("アンチエイリアス",false)
	for spec in [["高さ",[P,EAST,SOUTH,DIAGONAL,REMOTE]],["地形",[P,SOUTH,OVER,DIAGONAL,REMOTE]],["両方",[P,SOUTH,DIAGONAL,REMOTE]]]:
		await criterion(spec[0])
		await tap(pos_at(P))
		check("色域の%s比較は離れたマスも含み異なるマスを除く" % spec[0],matches_cells(spec[1]))


func seed_previous() -> void:
	var mask := Mask.new(Vector2i(ed.map.width,ed.map.height))
	for y in range(PREVIOUS.position.y,PREVIOUS.end.y):
		for x in range(PREVIOUS.position.x,PREVIOUS.end.x): mask.set_value(Vector2i(x,y),1.0)
	ed.apply_selection(mask,"合成前の選択")

# 比較選択の二つは同じ長方形の高地をクリックし、自由選択は同じ長方形を四点で囲む。
func select_area(id: String, ctrl := false, shift := false) -> void:
	if id == "free":
		var points := points_for(AREA)
		await tap(pos_at(points[0]),ctrl,shift)
		for i in range(1,points.size()): await tap(pos_at(points[i]))
		await key(KEY_ENTER)
	else:
		await tap(pos_at(AREA.position + Vector2i(2,2)),ctrl,shift)

func all_modes() -> void:
	await fresh_map()
	for y in range(AREA.position.y,AREA.end.y):
		for x in range(AREA.position.x,AREA.end.x): ed.set_cell(Vector2i(x,y),"meadow",36,-1)
	ed.flush()
	for id: String in TOOLS_058:
		await choose_shape(id)
		await toggle("アンチエイリアス",false)
		await toggle("境界をぼかす",false)
		if id != "free":
			await criterion("高さ")
			var limit := threshold()
			if limit: limit.value = 0
		for spec in [["置き換え","replace",false,false],["加算","add",false,true],["減算","subtract",true,false],["交差","intersect",true,true]]:
			seed_previous()
			await press_option(spec[0])
			await select_area(id)
			var pass_button := matches_ranges(AREA) if spec[1] == "replace" else matches_ranges(PREVIOUS,AREA,spec[1])
			check("%sの%sボタンの結果を全マスで照合" % [id,spec[0]],pass_button)
			seed_previous()
			await press_option("置き換え")
			await select_area(id,spec[2],spec[3])
			var pass_key := matches_ranges(AREA) if spec[1] == "replace" else matches_ranges(PREVIOUS,AREA,spec[1])
			check("%sの開始前修飾で%sした結果を全マスで照合" % [id,spec[0]],pass_key)
		await press_option("置き換え")
		await toggle("境界をぼかす",true)
		var radius := ed._height_ui.options.find_child("SelectionFeatherRadius",true,false) as SpinBox
		if radius: radius.value = 2
		await select_area(id)
		var just_out := ed.selection_mask.value(AREA.position+Vector2i(-1,3))
		var just_in := ed.selection_mask.value(AREA.position+Vector2i(0,3))
		var center := ed.selection_mask.value(AREA.position+Vector2i(4,3))
		check(id + "のぼかしの外側・内側・中央で値が連続して増える",just_out > 0 and just_out < 0.5 and just_in > 0.5 and just_in < center and center > 0.95)
		await toggle("境界をぼかす",false)
		await toggle("アンチエイリアス",true)
		await select_area(id)
		check(id + "の境界は滑らかで中央に1を保つ",partial_count() > 0 and ed.selection_mask.value(AREA.position+Vector2i(4,3)) == 1)

