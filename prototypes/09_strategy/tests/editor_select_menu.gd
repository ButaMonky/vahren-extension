# TASK-059。実際の選択メニューから一つずつ起動し、全マス・選択の有無・表示・履歴を比べる。
extends "res://tests/editor_selection_tools.gd"

const BOX := Rect2i(8,6,13,11)
const FUTURE := ["選択範囲のフロート化", "パスを選択範囲に", "選択範囲エディター", "選択範囲を歪める", "クイックマスク", "チャンネルに保存", "選択範囲をパスに"]

func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920,1080)
	var cursor := root.get_mouse_position()
	temp_dir = OS.get_temp_dir().path_join("vahren-059-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(temp_dir)
	node_added.connect(intercept_dialog)
	await start_editor()
	await fresh_map()
	await basic_items()
	await morphology_items()
	await deferred_items()
	ed.queue_free()
	await settle()
	root.warp_mouse(cursor)
	for entry in DirAccess.get_files_at(temp_dir): DirAccess.remove_absolute(temp_dir.path_join(entry))
	DirAccess.remove_absolute(temp_dir)
	print("選択メニューの試験：成功 %d、失敗 %d" % [ok,ng])
	quit(0 if ng == 0 else 1)

func new_mask() -> EditorSelectionMask:
	return Mask.new(Vector2i(ed.map.width,ed.map.height))

func box_mask() -> EditorSelectionMask:
	var mask := new_mask()
	for y in range(BOX.position.y,BOX.end.y):
		for x in range(BOX.position.x,BOX.end.x): mask.set_value(Vector2i(x,y),1.0)
	return mask

func state() -> Dictionary:
	return {"values":ed.selection_mask.values.duplicate(),"active":ed.selection_mask.active,"visible":ed.selection_tool().selection_visible}

# 試験の入力条件を用意してから、一操作が記録されたか確認する。
func start_case(mask: EditorSelectionMask) -> Dictionary:
	ed.apply_selection(mask,"試験する形")
	return {"state":state(),"count":ed.history.undo_count()}

func reversible(title: String, before: Dictionary) -> void:
	var after := state()
	check(title+"は一手の履歴",ed.history.undo_count() == before.count+1 and not ed.history.undo_label().is_empty())
	await key(KEY_Z,true)
	check(title+"のUndoで全マスと表示・選択状態が完全に戻る", state() == before.state)
	await key(KEY_Y,true)
	check(title+"のRedoで実行直後に戻る", state() == after)

func basic_items() -> void:
	var source := box_mask()
	var initial := start_case(source)
	await choose("選択","すべて選択")
	check("すべて選択は全マスを1にする",ed.selection_mask.active and ed.selection_mask.values.count(1.0) == ed.map.width*ed.map.height)
	await reversible("すべて選択",initial)
	initial = start_case(source)
	await choose("選択","選択の解除")
	check("選択の解除は未選択に戻す", not ed.selection_mask.active and ed.selection_mask.values.count(0.0) == ed.map.width*ed.map.height)
	await reversible("選択の解除",initial)
	source.set_value(Vector2i(12,9),0.25)
	initial = start_case(source)
	await choose("選択","選択範囲の反転")
	var good := true
	for i in source.values.size(): good = good and is_equal_approx(ed.selection_mask.values[i],1.0-source.values[i])
	check("選択範囲の反転は各マスで1から元の値を引く",good)
	await reversible("選択範囲の反転",initial)
	initial = start_case(source)
	await choose("選択","選択の表示の切り替え")
	check("表示を切り替えても範囲の値は保つ",ed.selection_tool().selection_visible != initial.state.visible and ed.selection_mask.values == initial.state.values)
	await reversible("選択の表示の切り替え",initial)
	await choose("選択","選択の表示の切り替え")
	source = new_mask()
	for i in 5: source.set_value(Vector2i(8+i,9),[0.0,0.49,0.5,0.51,1.0][i])
	initial = start_case(source)
	await choose("選択","境界の明確化")
	check("境界の明確化は0.5を含め上を1、未満を0にする",matches_cells([Vector2i(10,9),Vector2i(11,9),Vector2i(12,9)]))
	await reversible("境界の明確化",initial)
	await comparison_map()
	initial = start_case(box_mask())
	await choose("選択","色域の選択")
	check("選択メニューの色域は実際の色域道具を選ぶ",ed._height_ui.selected_id == "by_color")
	await toggle("アンチエイリアス",false)
	await criterion("両方")
	var field := threshold()
	if field: field.value = 4
	await tap(pos_at(P))
	check("色域を実行すると離れた同地形・同じ高さの範囲も含む",matches_cells([P,SOUTH,DIAGONAL,REMOTE]))
	await reversible("色域の選択",initial)

# 実際の入力窓で半径とぼかしを確定する。OKにはフォーカスを合わせてEnterを送る。
func amount(title: String, value: int, soften := false, cancel := false) -> void:
	await choose("選択",title)
	var win := dialog(title)
	if not win: return
	var field := win.find_child("SelectionRadius",true,false) as SpinBox
	if field:
		var entry := field.get_line_edit()
		entry.grab_focus()
		await settle()
		entry.select_all()
		for digit in str(value):
			var typed := InputEventKey.new()
			typed.keycode = digit.unicode_at(0) as Key
			typed.physical_keycode = typed.keycode
			typed.unicode = digit.unicode_at(0)
			typed.pressed = true
			root.push_input(typed,true)
			typed.pressed = false
			root.push_input(typed,true)
		await settle()
		field.apply()
		check(title+"の窓に半径%dを入力" % value,int(field.value) == value)
	else: check(title+"の半径欄",false)
	if title == "縁取り選択":
		var soft := win.find_child("SelectionSoftBorder",true,false) as CheckBox
		check("縁取り窓でぼかしを選べる",soft != null and soft.is_visible_in_tree())
		if soft: soft.button_pressed = soften
	if cancel:
		await close_dialog(win)
		return
	win.get_ok_button().grab_focus()
	for down in [true,false]:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_ENTER
		event.keycode = KEY_ENTER
		event.pressed = down
		root.push_input(event,true)
	await settle()

func morphology_items() -> void:
	var source := box_mask()
	var initial := start_case(source)
	await amount("境界をぼかす",2,true,true)
	check("ぼかしを取り消すと選択も履歴も変わらない",state() == initial.state and ed.history.undo_count() == initial.count)
	await amount("境界をぼかす",2)
	var in_edge: float = ed.selection_mask.value(Vector2i(8,11))
	var out_edge: float = ed.selection_mask.value(Vector2i(7,11))
	check("境界をぼかすと内外に連続する小数、中央は1に近い",out_edge > 0 and out_edge < 0.5 and in_edge > 0.5 and in_edge < 1 and ed.selection_mask.value(Vector2i(14,11)) > 0.98)
	await reversible("境界をぼかす",initial)
	initial = start_case(source)
	await amount("選択範囲の縮小",2)
	check("矩形を2マス縮小すると四辺が2マス内側",matches_ranges(BOX.grow(-2)))
	await reversible("選択範囲の縮小",initial)
	var point := Vector2i(15,11)
	source = new_mask()
	source.set_value(point,0.75)
	initial = start_case(source)
	await amount("選択範囲の拡大",3)
	var good := true
	for y in ed.map.height:
		for x in ed.map.width:
			var c := Vector2i(x,y)
			var want := 0.75 if (c-point).length_squared() <= 9 else 0.0
			good = good and is_equal_approx(ed.selection_mask.value(c),want)
	check("小数の一点を拡大すると半径3の円盤の内側だけ0.75",good)
	await reversible("選択範囲の拡大",initial)
	source = box_mask()
	# 直線部分では内側が切り上げ、外側が切り捨て。角は円盤までの距離で判定する。
	for width: int in [1, 2, 3, 4, 5]:
		initial = start_case(source)
		await amount("縁取り選択",width)
		good = true
		var outer_width := floori(width / 2.0)
		var inner_width := ceili(width / 2.0)
		for y in ed.map.height:
			for x in ed.map.width:
				var c := Vector2i(x,y)
				var nearest := c.clamp(BOX.position, BOX.end - Vector2i.ONE)
				var stripe := c.distance_squared_to(nearest) <= outer_width * outer_width and not BOX.grow(-inner_width).has_point(c)
				good = good and ed.selection_mask.value(c) == (1.0 if stripe else 0.0)
		check("幅%dの縁は内側%dマス・外側%dマス" % [width,inner_width,outer_width],good)
		await reversible("縁取り選択（幅%d）" % width,initial)
	initial = start_case(source)
	await amount("縁取り選択",2,true)
	var outside: float = ed.selection_mask.value(Vector2i(6,11))
	var edge: float = ed.selection_mask.value(Vector2i(8,11))
	check("柔らかい縁取りは帯の境界に小数があり中央・遠い外側は空", outside > 0 and outside < edge and edge < 1 and ed.selection_mask.value(Vector2i(14,11)) < 0.05 and ed.selection_mask.value(Vector2i(3,11)) < 0.01)
	await reversible("縁取り選択（ぼかし付き）",initial)
	var enclosed := Vector2i(12,10)
	source = box_mask()
	source.set_value(enclosed,0)
	source.set_value(enclosed+Vector2i.DOWN,0)
	source.set_value(Vector2i(12,8),0.25)
	for x in range(BOX.position.x,11): source.set_value(Vector2i(x,8),0)
	initial = start_case(source)
	await choose("選択","穴の削除")
	var expected := source.values.duplicate()
	expected[ed.map.idx(enclosed)] = 1
	expected[ed.map.idx(enclosed+Vector2i.DOWN)] = 1
	check("穴の削除は囲んだ二マスだけを埋め、外へ通じる穴・部分選択を保つ",ed.selection_mask.values == expected)
	await reversible("穴の削除",initial)
	source = box_mask()
	initial = start_case(source)
	await amount("角を丸める",3)
	good = true
	for y in ed.map.height:
		for x in ed.map.width:
			var c := Vector2i(x,y)
			if not BOX.has_point(c) and ed.selection_mask.value(c) != 0: good = false
	for corner in [BOX.position,BOX.end-Vector2i.ONE,Vector2i(BOX.position.x,BOX.end.y-1),Vector2i(BOX.end.x-1,BOX.position.y)]:
		good = good and ed.selection_mask.value(corner) == 0
	for middle in [Vector2i(14,6),Vector2i(14,16),Vector2i(8,11),Vector2i(20,11),point]:
		good = good and ed.selection_mask.value(middle) == 1
	check("角を丸めると四隅が外れ、四辺の中央と内部は残る",good)
	await reversible("角を丸める",initial)

func deferred_items() -> void:
	start_case(box_mask())
	var original := state()
	var map_state: Dictionary = ed.map.to_dict().duplicate(true)
	var count := ed.history.undo_count()
	for label: String in FUTURE:
		ed._notice = ""
		await choose("選択",label)
		check(label+"が未実装であると画面に出す",ed._notice.contains("まだ") and ed._notice.contains(label))
		check(label+"は選択・地図・履歴に影響しない",state() == original and ed.map.to_dict() == map_state and ed.history.undo_count() == count)

