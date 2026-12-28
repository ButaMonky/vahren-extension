# 物（城壁・塔・階段・足場・橋・家・木など）を置く道具。
#   分類で絞り込んで選ぶ。高さを変えられる物（城壁など）は高さを、向きのある物（階段）は向きを決める
#   足場の物（城壁・塔・足場・橋）の上には、さらに物を積める（松明・旗・塔など）。上に乗ったユニットは高所に立つ
#   やり方：置く（クリック・ドラッグで続けて）／取り除く（いちばん上の物）／階段を引く（ドラッグした向きに、だんだん高くなる階段）
# カーソルの所に、置く物の絵を薄く出す
extends "res://scripts/editor/editor_tool.gd"

var current := ""
var placement_preview := preload("object_placement_preview.gd").new()
const Auto := preload("auto_object_actions.gd")
const Shapes := preload("shapes.gd")
enum Mode { PLACE, REMOVE, STAIRS, LINE, MOVE, SELECT, BREAK_PREVIEW, SCATTER, ERASE, WALL, PREFAB, ALONG }
var _break_clip := {}
var _break_cell := Vector2i(-1,-1)
var _break_elapsed := 0.0
var mode := Mode.PLACE
var object_selection := preload("object_selection.gd").new()
var _selection_label: Label
var _selection_shortcuts: Label
var _use_selected: Button
var _promote_selected: Button
var _selection_filter: OptionButton
const Ops := preload("object_edit_ops.gd")
const ObjectChildren := preload("res://scripts/object_children.gd")
const Groups := preload("res://scripts/object_groups.gd")
const ObjectLights := preload("res://scripts/object_lights.gd")
var _inspector: VBoxContainer          # 選んだ物の性質の欄
var _inspector_key: Array = []         # 欄を作ったときの選択（変わったら作り直す）
var object_clipboard: Array = []       # 物だけの写し（Ctrl+C / Ctrl+X）
var group_drag_from := Vector2i(-1, -1) # 選んだ物をつかんだマス（つかんでいないときは -1）


# つかんで動かしている間、移動先の足元を緑（置ける）か赤（置けない）で出す
func _draw_group_drag(node: Node2D, surface) -> void:
	if group_drag_from.x < 0 or not editor.map.in_bounds(editor._hover): return
	var delta: Vector2i = editor._hover - group_drag_from
	if delta == Vector2i.ZERO: return
	var sel := _sel()
	var news: Array = []
	for k in sel:
		var ob: Dictionary = editor.map.objects[k].duplicate()
		ob.x = int(ob.x) + delta.x
		ob.y = int(ob.y) + delta.y
		news.append(ob)
	var ok := Ops.fits(editor, news, sel) == ""
	var preview = preload("object_placement_preview.gd").new()
	for ob in news:
		var index: Dictionary = {"occupied": {}, "repeated": {}, "support": {}, "level": 0} if ok else {"occupied": {Vector2i(ob.x, ob.y): true}, "repeated": {}, "support": {}, "level": 0}
		preview.draw_site(editor, node, surface, ob, index, false, false, "" if ok else "置けない")
const PLACE_HINT := "[左ドラッグ] 配置・直線・移動　[右クリック] 物を拾う　[Q] 回転　[Esc] 直線・移動の取消"
const SELECT_HINT := "[左クリック] 選択・重なり順の切替　[ドラッグ] 枠で選択　[右クリック] 拾う　[Esc] 取消"
const AUTO_SELECT_HINT := "[左クリック] 自動の物を選ぶ　[ドラッグ] 枠で選択　[Esc] 取消"
const SELECT_KEYS := "Shift＋クリック／枠：選択に足す・外す　Ctrl＋ドラッグ：選んだ物をまとめて動かす　Delete：消す　矢印：1マス動かす　Shift＋矢印：少しずらす　Q / Shift+Q：ひとつずつ回す　R / Shift+R：並びごと回す　F：裏返す　Ctrl+C / X / V：写す・切り取る・カーソルの位置に貼る　Ctrl+D：複製　Ctrl+A：すべて選ぶ"
var spacing := 1
var along_spacing := 3        # 道に沿って並べる：間隔（マス）
var along_offset := 1         # 線からの離れ（マス）
var along_sides := 0          # 0 両側 1 片側（左・上） 2 片側（右・下）
var scatter := preload("object_scatter.gd").new()
var wall := preload("object_wall.gd").new()
var prefab := preload("object_prefab.gd").new()
var _moving := -1
var _auto_move := false
var height := -1                # -1 = 物の決まりの高さ
var dir := 0                    # 向き（0 東 1 南 2 西 3 北）
var category := "すべて"
var _stairs_start := Vector2i(-1, -1)
var _stairs_end := Vector2i(-1, -1)
var _list: VBoxContainer
var _h_spin: SpinBox
var _box: VBoxContainer


func _init() -> void:
	title = "物を置く"
	hint = PLACE_HINT
	key = KEY_O


# 散らす・消すブラシだけ筆の直径を使う（[ ] で大きさ）。
func uses_brush() -> bool:
	return mode in [Mode.SCATTER, Mode.ERASE]


func _def() -> Dictionary:
	return editor.map.object_defs.get(current, {})


# 配置と選択を、設定欄を開かずにも行き来できるようにする。
func build_quick(bar: HBoxContainer) -> void:
	var button := Button.new()
	button.name = "ObjectSelectToggle"
	button.text = "配置に戻る" if mode == Mode.SELECT else "物を選ぶ"
	button.pressed.connect(_choose_mode.bind(Mode.PLACE if mode == Mode.SELECT else Mode.SELECT))
	bar.add_child(button)
	if mode in [Mode.PLACE,Mode.BREAK_PREVIEW] and _def().has("break_anim"):
		var preview := Button.new()
		preview.name = "ObjectBreakPreview"
		preview.text = "破壊の下見を終了" if mode == Mode.BREAK_PREVIEW else "破壊を試す"
		preview.pressed.connect(_choose_mode.bind(Mode.PLACE if mode == Mode.BREAK_PREVIEW else Mode.BREAK_PREVIEW))
		bar.add_child(preview)


# 別の地図や作業へ、途中の選択を持ち越さない。
func deactivate() -> void:
	object_selection.clear()
	if mode == Mode.BREAK_PREVIEW:
		mode = Mode.PLACE
		_break_clip = {}


# 描画と入力を一緒に切り替え、地図の貼り付け操作も終了する。
func _choose_mode(index: int) -> void:
	mode = index
	_break_elapsed = 0.0
	_break_cell = Vector2i(-1,-1)
	_break_clip = preload("../map_anim_clip.gd").get_clip(String(_def().get("break_anim",""))) if mode == Mode.BREAK_PREVIEW else {}
	object_selection.clear()
	if mode == Mode.STAIRS:
		current = "stairs_stone"
		height = -1
	if mode == Mode.SELECT and editor.selection_tool().pasting:
		editor.selection_tool().set_pasting(false)
	editor._select_tool(editor.tool_i)


func build_options(box: VBoxContainer) -> void:
	_box = box
	hint = SELECT_HINT if mode == Mode.SELECT else PLACE_HINT
	var defs: Dictionary = editor.map.object_defs
	if current == "" or not defs.has(current):
		for id in defs:
			current = id
			break
	var toggle := CheckButton.new()
	toggle.name = "ShowAutoObjects"
	toggle.text = "自動の物を表示"
	toggle.button_pressed = editor.map.show_auto_objects
	toggle.toggled.connect(func(on: bool) -> void:
		Auto.show_objects(editor, on)
		if mode == Mode.SELECT: _update_selection_details())
	box.add_child(toggle)
	# 種類ごとに一時的に隠す（保存しない）。家の下の道路を直すときなどに
	var shows := HBoxContainer.new()
	shows.name = "ObjectKindVisibility"
	shows.add_child(editor.make_label("表示"))
	for pair in [["standing", "立つ物"], ["decal", "地面の物"], ["floating", "浮いた物"]]:
		var cb := CheckBox.new()
		cb.name = "Show_" + pair[0]
		cb.text = pair[1]
		cb.button_pressed = not editor.map.editor_hidden.has(pair[0])
		cb.toggled.connect(func(on: bool) -> void: editor.set_object_hidden(pair[0], not on))
		shows.add_child(cb)
	box.add_child(shows)
	var buttons := HBoxContainer.new()
	box.add_child(buttons)
	var select := Button.new()
	select.text = "自動の物のマスを選ぶ"
	select.pressed.connect(func(): Auto.select_all(editor))
	buttons.add_child(select)
	var fix := Button.new()
	fix.text = "すべて固定"
	fix.pressed.connect(func(): Auto.fix(editor,Vector2i.ZERO,true))
	buttons.add_child(fix)
	box.add_child(editor.make_label("やり方"))
	var modes := OptionButton.new()
	modes.name = "ObjectModeChoice"
	var captions := ["置く", "取り除く", "階段を引く", "直線に並べる", "物を移す", "物を選ぶ"]
	for i in captions.size(): modes.add_item(captions[i], i)
	if _def().has("break_anim"): modes.add_item("破壊を試す", Mode.BREAK_PREVIEW)
	modes.add_item("散らす（ブラシ）", Mode.SCATTER)
	modes.add_item("消す（ブラシ）", Mode.ERASE)
	modes.add_item("城壁を引く", Mode.WALL)
	modes.add_item("組み物を置く", Mode.PREFAB)
	modes.add_item("道に沿って並べる", Mode.ALONG)
	modes.select(maxi(0, modes.get_item_index(mode)))
	modes.item_selected.connect(func(i: int) -> void: _choose_mode(modes.get_item_id(i)))
	box.add_child(modes)
	if mode == Mode.WALL:
		hint = "[クリック] 角を置く　[Shift] 縦横・45度　[Ctrl+クリック] 門　最初の角で囲う　[Enter] 作る　[Backspace] 角を消す　[Esc] やめる"
		_wall_options(box)
		return
	if mode == Mode.PREFAB:
		hint = "[クリック] 組み物を置く（左上の位置）　[R] 右に回す　[F] 左右を裏返す　[V] 上下を裏返す"
		_prefab_options(box)
		return
	if mode == Mode.SCATTER:
		hint = "[左ドラッグ] 物を散らす　[ / ] 筆の大きさ　置く物はパレットで選ぶ"
		scatter.build_options(self, box)
	elif mode == Mode.ERASE:
		hint = "[左ドラッグ] 筆の中の物を消す　[ / ] 筆の大きさ"
		scatter.build_erase_options(self, box)
		return
	if mode == Mode.BREAK_PREVIEW:
		hint = "空いているマスをクリックして破壊を再生　[Esc] 配置に戻る"
		box.add_child(editor.make_note(hint))
	if mode == Mode.SELECT:
		box.add_child(editor.make_label("枠で選ぶ条件（足元のマス）"))
		var rule := OptionButton.new()
		rule.name = "ObjectFrameRule"
		rule.add_item("物全体が入る")
		rule.add_item("一部でも触れる")
		rule.select(1 if object_selection.partial else 0)
		rule.item_selected.connect(func(i: int) -> void: object_selection.partial = i == 1)
		box.add_child(rule)
		box.add_child(editor.make_label("選ぶ対象"))
		var only := OptionButton.new()
		only.name = "ObjectSelectFilter"
		for t in ["すべての手置き", "立っている物", "地面に描く物（道路・文字）", "浮かせた物", "自動の物"]: only.add_item(t)
		only.select(object_selection.filter)
		only.item_selected.connect(_change_selection_filter)
		_selection_filter = only
		box.add_child(only)
		box.add_child(editor.make_note("重なった物は、同じ位置をもう一度クリックして切り替えます。"))
		_selection_label = editor.make_label("")
		box.add_child(_selection_label)
		_promote_selected = Button.new()
		_promote_selected.name = "ObjectPromoteAutomatic"
		_promote_selected.text = "手で置いた物にする"
		_promote_selected.tooltip_text = "地形を塗り直しても残るようにし、通常の物と同じ性質を編集します"
		_promote_selected.pressed.connect(_promote_automatic_selection)
		box.add_child(_promote_selected)
		_use_selected = Button.new()
		_use_selected.name = "PlaceSelectedObject"
		_use_selected.text = "選んだ物と同じ物を置く"
		_use_selected.pressed.connect(_use_selection)
		box.add_child(_use_selected)
		_inspector = VBoxContainer.new()
		_inspector.name = "ObjectInspector"
		_inspector_key = [null]
		box.add_child(_inspector)
		_selection_shortcuts = editor.make_note("")
		box.add_child(_selection_shortcuts)
		_object_census(box)
		_prefab_maker(box)
		_update_selection_details()
		return
	if mode == Mode.MOVE:
		box.add_child(editor.make_note("移したい物をつかみ、移動先で離します。Esc で取消。上に別の物が載っている土台は、上の物から移します。"))
		return
	if mode == Mode.ALONG:
		hint = "[ドラッグ] 道に沿って線を引く：線の両脇に、間隔をあけて並べる（街灯・街路樹など）"
		box.add_child(editor.make_label("間隔（マス）"))
		var sp: SpinBox = editor._spin(1, 64, along_spacing)
		sp.name = "AlongSpacing"
		sp.value_changed.connect(func(v: float) -> void: along_spacing = int(v))
		box.add_child(sp)
		box.add_child(editor.make_label("線からの離れ（マス）"))
		var off: SpinBox = editor._spin(0, 16, along_offset)
		off.name = "AlongOffset"
		off.value_changed.connect(func(v: float) -> void: along_offset = int(v))
		box.add_child(off)
		var sides := OptionButton.new()
		sides.name = "AlongSides"
		for t in ["両側", "片側（左・奥）", "片側（右・手前）"]: sides.add_item(t)
		sides.select(along_sides)
		sides.item_selected.connect(func(i: int) -> void: along_sides = i)
		box.add_child(sides)
		box.add_child(editor.make_note("道路の真ん中をドラッグすると、道の両脇に並びます（離れ 1）。0 にすると線の上に並びます。"))
	if mode == Mode.LINE:
		box.add_child(editor.make_label("配置間隔（マス）"))
		var interval: SpinBox = editor._spin(1, 64, spacing)
		interval.value_changed.connect(func(v: float) -> void: spacing = int(v))
		box.add_child(interval)
		box.add_child(editor.make_note("始点から終点へドラッグ。置ける場所に順に並べます。Esc で取消。"))
	if mode == 2:
		box.add_child(editor.make_note("階段を引く：下の端から上の端へドラッグします。上の端の高さは下の「高さ」で決めます（城壁と同じ高さにすると、そのまま城壁に登れます）。1段の差は登れる差（%d）以下になるよう、長さを決めてください" % int(editor.data["rules"]["max_step"])))
	# 高さと向き
	var d := _def()
	if bool(d.get("adjustable", false)) or mode == 2:
		var hr := HBoxContainer.new()
		hr.add_child(editor.make_label("高さ"))
		_h_spin = preload("number_slider.gd").new()
		_h_spin.min_value = 1
		_h_spin.max_value = 120
		_h_spin.value = height if height >= 0 else int(d.get("height", 6))
		_h_spin.suffix = "（%d px）" % int(_h_spin.value * 2)
		_h_spin.value_changed.connect(func(v: float) -> void:
			height = int(v)
			_h_spin.suffix = "（%d px）" % int(v * 2))
		hr.add_child(_h_spin)
		box.add_child(hr)
	if bool(d.get("directional", false)) or mode == 2:
		box.add_child(editor.make_label("向き（上る向き）"))
		var dr := HBoxContainer.new()
		var g2 := ButtonGroup.new()
		for i in 4:
			var b := Button.new()
			b.text = ["東", "南", "西", "北"][i]
			b.toggle_mode = true
			b.button_group = g2
			b.button_pressed = i == dir
			b.pressed.connect(func() -> void: dir = i)
			dr.add_child(b)
		box.add_child(dr)
	# 浮かせる高さ（アドバルーン・鳥・雲など）。浮かせた物は下を通れ、ほかの物と同じマスに置ける
	if not d.is_empty() and not bool(d.get("decal", false)) and mode in [Mode.PLACE, Mode.LINE, Mode.ALONG, Mode.SCATTER]:
		var lr := HBoxContainer.new()
		var lift_on := CheckBox.new()
		lift_on.name = "ObjectLiftOn"
		lift_on.text = "浮かせる"
		var def_lift := int(d.get("lift", 0))
		lift_on.button_pressed = editor.place_lift > 0 or (editor.place_lift < 0 and def_lift > 0)
		lr.add_child(lift_on)
		var lift_val = preload("number_slider.gd").new()
		lift_val.name = "ObjectLift"
		lift_val.min_value = 0
		lift_val.max_value = 200
		# 浮かせない時は 0 と「地面に置く」を出す（使わない値を見せて浮くと思わせない、#814）。
		lift_val.value = (editor.place_lift if editor.place_lift > 0 else def_lift) if lift_on.button_pressed else 0
		lift_val.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lift_val.editable = lift_on.button_pressed
		lr.add_child(lift_val)
		var show_suffix := func() -> void:
			lift_val.suffix = "（%d px）" % int(lift_val.value * 2) if lift_on.button_pressed else "（地面に置く）"
		show_suffix.call()
		var apply_lift := func() -> void:
			if lift_on.button_pressed and lift_val.value < 1:
				lift_val.set_value_no_signal(def_lift if def_lift > 0 else 30)
			elif not lift_on.button_pressed:
				lift_val.set_value_no_signal(0)
			editor.place_lift = int(lift_val.value) if lift_on.button_pressed else 0
			lift_val.editable = lift_on.button_pressed
			show_suffix.call()
		lift_on.toggled.connect(func(_on: bool) -> void: apply_lift.call())
		lift_val.value_changed.connect(func(_v: float) -> void: apply_lift.call())
		box.add_child(lr)
		if bool(d.get("overlap", false)):
			box.add_child(editor.make_note("この物は、ほかの物と同じマスに重ねて置けます。"))
	if not d.is_empty():
		var info := "足場（上に乗れる）" if bool(d.get("walkable", false)) else ("通れる" if bool(d.get("passable", true)) else "通れない")
		box.add_child(editor.make_note("%s：%s。占めるマス %d" % [String(d.get("name", current)), info, d.get("cells", [[0, 0]]).size()]))
	# 新しい画面（道具箱とパレット）では、置く物は左のパレットで選ぶ。
	if editor.mode == "object" and editor._height_ui.object_palette_view.is_inside_tree():
		box.add_child(editor.make_note("置く物は上のパレットで選びます。「＋」で一覧から足せます。"))
		return
	box.add_child(HSeparator.new())
	# 分類と一覧
	var cats := ["すべて"]
	for id in defs:
		var c := String(defs[id].get("category", "その他"))
		if not cats.has(c):
			cats.append(c)
	var ob := OptionButton.new()
	for i in cats.size():
		ob.add_item(cats[i])
		if cats[i] == category:
			ob.selected = i
	ob.item_selected.connect(func(i: int) -> void:
		category = cats[i]
		_fill_list())
	box.add_child(ob)
	_list = VBoxContainer.new()
	box.add_child(_list)
	_fill_list()


func _fill_list() -> void:
	for ch in _list.get_children():
		ch.queue_free()
	var defs: Dictionary = editor.map.object_defs
	var grid := GridContainer.new()
	grid.columns = 2
	_list.add_child(grid)
	var g := ButtonGroup.new()
	for id in defs:
		var def: Dictionary = defs[id]
		if category != "すべて" and String(def.get("category", "その他")) != category:
			continue
		var b := Button.new()
		b.text = String(def.get("name", id))
		b.toggle_mode = true
		b.button_group = g
		b.button_pressed = id == current
		b.icon = editor.object_icon(id)
		b.expand_icon = false
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.custom_minimum_size = Vector2(124, 40)
		b.tooltip_text = "%s（%s）" % [String(def.get("name", id)), String(def.get("world", ""))]
		b.pressed.connect(func() -> void:
			current = id
			height = -1
			if mode in [Mode.REMOVE, Mode.STAIRS, Mode.BREAK_PREVIEW]:
				mode = Mode.PLACE
			editor._select_tool(editor.tool_i))
		grid.add_child(b)


func _h() -> int:
	return height if height >= 0 else int(_def().get("height", 6))


func begin_stroke(start: Vector2i) -> void:
	if mode in [Mode.WALL, Mode.PREFAB]: return
	if mode in [Mode.SCATTER, Mode.ERASE]:
		scatter.begin()
		return
	if mode == Mode.BREAK_PREVIEW:
		if editor._object_at(start) >= 0:
			editor._message("空いているマスで試してください")
			return
		_break_cell = start
		_break_elapsed = 0.0
		return
	_stairs_start = start
	_moving = editor._object_at(start) if mode == Mode.MOVE else -1
	_auto_move = mode == Mode.MOVE and _moving < 0 and editor.map.show_auto_objects and editor.map.auto_source_at(start) >= 0
	_stairs_end = start


func apply(cells: Array[Vector2i]) -> void:
	if cells.is_empty():
		return
	match mode:
		Mode.SCATTER:
			scatter.apply(self, cells)
		Mode.ERASE:
			scatter.erase(self, cells)
		0:
			editor.place_object(current, cells[0], height if bool(_def().get("adjustable", false)) else -1, dir)
		1:
			editor.remove_object_at(cells[0])
		2:
			_stairs_end = cells[0]


# 道に沿って並べる場所：線の上を間隔ごとに進み、線と直角の向きへ離れた両脇（または片側）
func along_sites(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var path := Shapes.line_cells(a, b, 0, editor.map)
	var d := b - a
	var perp := Vector2i(0, 1) if absi(d.x) >= absi(d.y) else Vector2i(1, 0)
	var offsets: Array[Vector2i] = []
	if along_offset == 0: offsets = [Vector2i.ZERO]
	else:
		if along_sides in [0, 1]: offsets.append(-perp * along_offset)
		if along_sides in [0, 2]: offsets.append(perp * along_offset)
	for i in range(0, path.size(), maxi(1, along_spacing)):
		for o in offsets:
			var c: Vector2i = path[i] + o
			if editor.map.in_bounds(c) and not out.has(c): out.append(c)
	return out


# 配置予定のマスを、始点から指定した間隔で拾う。
func _line_sites(last: Vector2i) -> Array[Vector2i]:
	var sites: Array[Vector2i] = []
	var path := Shapes.line_cells(_stairs_start, last, 0, editor.map)
	for i in range(0, path.size(), spacing):
		sites.append(path[i])
	return sites


# 下書きを消し、ボタンを離しても配置しない。
func handle_key(event: InputEventKey) -> bool:
	if mode == Mode.PREFAB and event.pressed and not event.ctrl_pressed and prefab.clip != null:
		match event.keycode:
			KEY_R: prefab.rotate(); return true
			KEY_F, KEY_H: prefab.flip(true, false); return true
			KEY_V: prefab.flip(false, true); return true
	if mode == Mode.WALL and event.pressed:
		match event.keycode:
			KEY_ENTER, KEY_KP_ENTER:
				build_wall(false)
				return true
			KEY_BACKSPACE:
				if not wall.points.is_empty():
					var last: Vector2i = wall.points.pop_back()
					wall.gates.erase(last)
				return true
			KEY_ESCAPE:
				wall.clear()
				return true
	if mode == Mode.BREAK_PREVIEW and event.keycode == KEY_ESCAPE:
		_choose_mode(Mode.PLACE)
		return true
	if mode == Mode.SELECT and event.keycode == KEY_ESCAPE:
		if object_selection.dragging: object_selection.drag_surface_end()
		else: object_selection.clear()
		_update_selection_details()
		return true
	if editor._painting and event.keycode == KEY_ESCAPE and mode in [Mode.LINE, Mode.STAIRS, Mode.MOVE]:
		_stairs_start = Vector2i(-1, -1)
		return true
	return false


func end_stroke() -> void:
	if mode == Mode.PREFAB:
		if editor.map.in_bounds(editor._hover) and prefab.clip != null:
			_prefab_at = editor._hover
			_place_prefab_later.call_deferred()
		return
	if mode == Mode.WALL:
		if editor.map.in_bounds(editor._hover) and wall.add(editor._hover):
			_wall_pending = true
			_build_wall_later.call_deferred()
		return
	if mode == Mode.MOVE:
		if _auto_move and _stairs_start.x >= 0:
			if editor._hover != _stairs_start and not Auto.move(editor,_stairs_start,editor._hover):
				editor._message("移せません。空きと地図の端を確認してください")
		elif _moving >= 0 and _stairs_start.x >= 0 and editor.map.in_bounds(editor._hover) and editor._hover != _stairs_start:
			if not editor.move_object(_moving, editor._hover - _stairs_start):
				editor._message("移せません。空き・地図の端・上に載った物を確認してください")
		_moving = -1
		return
	if mode == Mode.ALONG and _stairs_start.x >= 0 and editor.map.in_bounds(editor._hover):
		var asites := along_sites(_stairs_start, editor._hover)
		var aplaced: int = editor.place_object_line(current, asites, height if _def().get("adjustable", false) else -1, dir)
		editor._message("道に沿って %d 個並べました・%d か所見送り" % [aplaced, asites.size() - aplaced])
		_stairs_start = Vector2i(-1, -1)
		return
	if mode == Mode.LINE and _stairs_start.x >= 0 and editor.map.in_bounds(editor._hover):
		var sites := _line_sites(editor._hover)
		var placed: int = editor.place_object_line(current, sites, height if _def().get("adjustable", false) else -1, dir)
		editor._message("%d 個配置・%d か所見送り" % [placed, sites.size() - placed])
		_stairs_start = Vector2i(-1, -1)
		return
	if mode != 2 or _stairs_start.x < 0:
		return
	if editor.map.in_bounds(editor._hover):
		_stairs_end = editor._hover
	var line := _line(_stairs_start, _stairs_end)
	var n := line.size()
	if n == 0:
		return
	var up := _stair_direction(_stairs_end)
	for k in n:
		editor.place_object("stairs_stone", line[k], _stair_height(k,n), up)
	_stairs_start = Vector2i(-1, -1)


# 階段を引く時は長い方の軸を上り方向とする。
func _stair_direction(last: Vector2i) -> int:
	var d := last - _stairs_start
	if absi(d.x) >= absi(d.y): return 0 if d.x >= 0 else 2
	return 1 if d.y >= 0 else 3


# 下書きと確定に同じ段の高さを使う。
func _stair_height(k: int, n: int) -> int:
	return maxi(1,roundi(float(_h())*(k+1)/n))


# 縦か横のまっすぐな線（長い方の向きにそろえる）
func _line(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var d := b - a
	if absi(d.x) >= absi(d.y):
		var s := 1 if d.x >= 0 else -1
		for i in absi(d.x) + 1:
			out.append(Vector2i(a.x + i * s, a.y))
	else:
		var s := 1 if d.y >= 0 else -1
		for i in absi(d.y) + 1:
			out.append(Vector2i(a.x, a.y + i * s))
	return out


# Alt では最上段の物の種類を採り、高さ・向きの設定を保つ。
func sample_cell(c: Vector2i) -> void:
	var k: int = editor._object_at(c)
	if k < 0: return
	current = editor.map.objects[k]["id"]
	if mode == Mode.BREAK_PREVIEW: mode = Mode.PLACE
	if category != "すべて": category = _def().get("category", "その他")
	editor._select_tool(editor.tool_i)


func pick(c: Vector2i) -> void:
	var k: int = editor._object_at(c)
	if k < 0:
		if editor.map.show_auto_objects and editor.map.auto_source_at(c) >= 0:
			var menu := PopupMenu.new()
			menu.add_item("固定にする")
			var map_ref: WeakRef = weakref(editor.map)
			menu.id_pressed.connect(func(_id):
				if map_ref.get_ref() == editor.map: Auto.fix(editor,c))
			menu.popup_hide.connect(menu.queue_free)
			editor._ui.add_child(menu)
			menu.position = Vector2i(editor.get_viewport().get_mouse_position())
			menu.popup()
		return
	var o: Dictionary = editor.map.objects[k]
	mode = Mode.PLACE
	current = o["id"]
	height = int(o.get("h", -1))
	dir = int(o.get("dir", 0))
	editor._select_tool(editor.tool_i)


func status_text() -> String:
	if mode == Mode.SELECT:
		_update_selection_details()
		var i := object_selection.current_candidate
		if i >= 0:
			var candidates := object_selection.candidates
			var ob: Dictionary = object_selection.item_at(editor, i)
			if ob.is_empty(): return _selection_summary()
			var label: String = ob.def.get("name",ob.id)
			if candidates.size() > 1:
				return "%s　候補 %d/%d（同じ位置をクリックして切替）" % [label,candidates.find(i)+1,candidates.size()]
			return label
		return _selection_summary()
	if mode == 2:
		return "階段を引く：下の端から上の端へドラッグ（上の端の高さ %d）" % _h()
	return ""


# 個数と単体名を設定欄・下の帯で共通に表示する。
func _selection_summary() -> String:
	var selected := object_selection.selected
	if selected.size() == 1:
		var ob: Dictionary = object_selection.item_at(editor, selected[0])
		if ob.is_empty(): return "0 個選択"
		return "1 個選択　%s" % ob.def.get("name",ob.id)
	return "%d 個選択" % selected.size()


# 地図や履歴が変わっても、別の物にボタンが作用しないようにする。
func _update_selection_details() -> void:
	object_selection.sync(editor)
	if is_instance_valid(_selection_label): _selection_label.text = _selection_summary()
	var automatic := object_selection.is_automatic()
	hint = AUTO_SELECT_HINT if automatic else SELECT_HINT
	if is_instance_valid(_selection_shortcuts):
		_selection_shortcuts.text = "Shift＋クリック／枠で選択に足す・外す　Ctrl+Aですべて選ぶ" if automatic else SELECT_KEYS
	if is_instance_valid(_use_selected):
		_use_selected.visible = not automatic
		_use_selected.disabled = automatic or object_selection.selected.size() != 1
	if is_instance_valid(_promote_selected):
		_promote_selected.visible = automatic
		_promote_selected.disabled = not automatic or object_selection.selected.is_empty()
	if is_instance_valid(_census) and _census_rev != editor.revision: _fill_census()
	if is_instance_valid(_inspector):
		var key: Array = [editor.revision, object_selection.filter, object_selection.selected.duplicate()]
		if key != _inspector_key:
			_inspector_key = key
			_build_inspector()


# 自動配置と通常配置の番号を持ち越さない。
func _change_selection_filter(index: int) -> void:
	object_selection.filter = index
	object_selection.clear()
	_update_selection_details()
	editor.queue_redraw()


# 手置きにした番号で選び直すと、直後から従来の性質の欄を使える。
func _promote_automatic_selection() -> void:
	object_selection.sync(editor)
	if not object_selection.is_automatic(): return
	var placed := Auto.fix_selected(editor, object_selection.selected)
	if placed.is_empty(): return
	object_selection.filter = 0
	_selection_filter.select(0)
	_after_op("", placed)
	editor._message("%d 個を手で置いた物にしました" % placed.size())

# ---- 選んだ物の性質の欄と、選んだ物への操作 ----

func _sel() -> Array[int]:
	object_selection.sync(editor)
	if object_selection.is_automatic(): return []
	return object_selection.selected.duplicate()


# 操作のあとも同じ物を選んだままにし、理由があれば知らせる
func _after_op(reason: String, keep: Array) -> void:
	if reason != "": editor._message("できません（%s）" % reason)
	object_selection.keep(editor, keep)
	_inspector_key = [null]
	_update_selection_details()
	editor.queue_redraw()


# 変更で地図の版が進む前に番号を控え、同じ物の性質を続けて直せるようにする。
func _set_selected_value(key_name: String, value: Variant, label: String) -> void:
	var keep := _sel()
	_after_op(Ops.set_value(editor, keep, key_name, value, label), keep)

func _slider(label: String, lo: float, hi: float, step: float, value: float, apply: Callable) -> void:
	var row := HBoxContainer.new()
	var l: Label = editor.make_label(label)
	l.custom_minimum_size.x = 96
	row.add_child(l)
	var sl = preload("number_slider.gd").new()
	sl.name = "Inspector" + label
	sl.min_value = lo
	sl.max_value = hi
	sl.step = step
	sl.value = value
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# ドラッグ中は待って、離したときに一度だけ決める（元に戻すが1回で済む）
	sl.value_changed.connect(func(v: float) -> void:
		if not sl.held: apply.call(v))
	sl.released.connect(func() -> void: apply.call(sl.value))
	row.add_child(sl)
	_inspector.add_child(row)


# 数値や素材の設定とは別に、置いた物ひとつにイベント用の名前を付ける。
func _event_name_field(ob: Dictionary) -> void:
	_inspector.add_child(editor.make_label("名前（イベント・勝ち条件で使う）"))
	var row := HBoxContainer.new()
	var field := LineEdit.new()
	field.name = "ObjectEventName"
	field.text = String(ob.get("event_name", ""))
	field.placeholder_text = "例：北の門（空欄でも可）"
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.text_submitted.connect(_apply_event_name.bind(field, ob))
	row.add_child(field)
	var apply_button := Button.new()
	apply_button.text = "適用"
	apply_button.pressed.connect(func() -> void: _apply_event_name(field.text, field, ob))
	row.add_child(apply_button)
	_inspector.add_child(row)


# 一組（object_groups.gd）：選んだ物を一組にする・ほどく。一組の物は一打目で組ごと選ばれる
func _group_fields(sel: Array) -> void:
	var objects: Array = editor.map.objects
	var whole := Groups.is_whole_group(objects, sel)
	var any_group := sel.any(func(k: int) -> bool: return String(objects[k].get("group", "")) != "")
	if not (sel.size() > 1 or any_group): return
	var row := HBoxContainer.new()
	if whole:
		row.add_child(editor.make_label("一組（%d 個）" % sel.size()))
	if sel.size() > 1 and not whole:
		var make := Button.new()
		make.name = "ObjectGroupMake"
		make.text = "一組にする"
		make.tooltip_text = "選んだ物を一組にします。一打目で組ごと選ばれ、まとめて動かす・写す・回すことができます。当たりや壊れ方は物ごとのままです"
		make.pressed.connect(func() -> void:
			var cur := _sel()
			if cur.size() < 2: return
			_after_op(Ops.set_value(editor, cur, "group", Groups.new_id(editor.map.objects), "一組にする"), cur))
		row.add_child(make)
	if any_group:
		var free := Button.new()
		free.name = "ObjectGroupFree"
		free.text = "組をほどく"
		free.pressed.connect(func() -> void:
			var cur := _sel()
			_after_op(Ops.set_value(editor, cur, "group", null, "組をほどく"), cur))
		row.add_child(free)
	_inspector.add_child(row)


# 子の物（煙・明かりなど）を持つ物は、置いた物ごとに子を出さない・止めているを選べる
func _children_fields(ob: Dictionary) -> void:
	var specs := []
	if not ObjectChildren.specs(ob.def).is_empty(): specs.append(["hide_children", "この物の子（煙・明かりなど）を出さない", "ObjectHideChildren"])
	var working := ObjectChildren.has_working(ob.def)
	var lamp := ObjectLights.stoppable(ob.def)
	if working or lamp:
		var what := "「動いている間」の子と明かりを出さない" if working and lamp else ("明かりを消す" if lamp else "「動いている間」の子を出さない")
		specs.append(["stopped", "止めている（%s）" % what, "ObjectStopped"])
	for spec in specs:
		var box := CheckBox.new()
		box.name = spec[2]
		box.text = spec[1]
		box.button_pressed = bool(ob.get(spec[0], false))
		var key: String = spec[0]
		box.toggled.connect(func(on: bool) -> void:
			var sel := _sel()
			if sel.size() != 1 or not is_same(editor.map.objects[sel[0]], ob): return
			_after_op(Ops.set_value(editor, sel, key, true if on else null, box.text), sel))
		_inspector.add_child(box)


# 看板の物は、置いた物ごとに文字を変えられる（空欄なら素材の文字）。改行は \n
func _sign_text_field(ob: Dictionary) -> void:
	_inspector.add_child(editor.make_label("看板の文字（空欄なら素材の文字）"))
	var row := HBoxContainer.new()
	var field := LineEdit.new()
	field.name = "ObjectSignText"
	field.text = String(ob.get("sign_text", "")).replace("\n", "\\n")
	field.placeholder_text = String((ob.def.sign as Dictionary).get("text", "")).replace("\n", "\\n")
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var apply := func(text: String) -> void:
		var sel := _sel()
		if sel.size() != 1 or not is_same(editor.map.objects[sel[0]], ob): return
		var value := text.strip_edges().replace("\\n", "\n")
		if value == String(ob.get("sign_text", "")): return
		_after_op(Ops.set_value(editor, sel, "sign_text", null if value.is_empty() else value, "看板の文字"), sel)
	field.text_submitted.connect(apply)
	row.add_child(field)
	var apply_button := Button.new()
	apply_button.text = "適用"
	apply_button.pressed.connect(func() -> void: apply.call(field.text))
	row.add_child(apply_button)
	_inspector.add_child(row)


# 名前が重なるときは元の参照を保つ。空欄にすると名前を外す。
func _apply_event_name(text: String, field: LineEdit, original: Dictionary) -> void:
	var sel := _sel()
	if sel.size() != 1 or not is_same(editor.map.objects[sel[0]], original):
		return
	var event_name := text.strip_edges()
	field.text = event_name
	var previous: String = original.get("event_name", "")
	if event_name == previous:
		return
	if not event_name.is_empty():
		for ob: Dictionary in editor.map.objects:
			if not is_same(ob, original) and ob.get("event_name", "") == event_name:
				editor._message("イベントで使う名前「%s」はすでに使われています" % event_name)
				return
	_after_op(Ops.set_value(editor, sel, "event_name", null if event_name.is_empty() else event_name, "物のイベント名"), sel)


func _build_inspector() -> void:
	for c in _inspector.get_children(): c.queue_free()
	var sel := _sel()
	if sel.is_empty(): return
	var objs: Array = []
	for k in sel: objs.append(editor.map.objects[k])
	var first: Dictionary = objs[0]
	_inspector.add_child(editor.make_label("選んだ物の性質（%d 個）" % objs.size()))
	_group_fields(sel)
	if objs.size() == 1:
		_event_name_field(first)
		if first.def.get("sign") is Dictionary: _sign_text_field(first)
		if not ObjectChildren.specs(first.def).is_empty() or ObjectLights.stoppable(first.def): _children_fields(first)
	var all_adjust := true
	var any_dir := false
	var any_team := false
	var any_decal := false
	for ob in objs:
		all_adjust = all_adjust and bool(ob.def.get("adjustable", false))
		any_dir = any_dir or bool(ob.def.get("directional", false)) or ob.def.get("cells", [[0, 0]]).size() > 1
		any_team = any_team or ob.def.has("gate") or ob.def.has("hp")
		any_decal = any_decal or bool(ob.def.get("decal", false))
	if all_adjust:
		_slider("高さ", 1, 255, 1, float(editor.map.object_height(first)), func(v: float) -> void:
			_set_selected_value("h", int(v), "物の高さ"))
	if not any_decal:
		_slider("浮かせる", 0, 200, 1, float(editor.map.object_lift(first)), func(v: float) -> void:
			_set_selected_value("lift", int(v), "浮かせる高さ"))
	_slider("大きさ", 0.25, 4.0, 0.05, float(first.get("scale", 1.0)), func(v: float) -> void:
		_set_selected_value("scale", null if is_equal_approx(v, 1.0) else v, "物の大きさ"))
	if any_team:
		var tr := HBoxContainer.new()
		tr.add_child(editor.make_label("勢力"))
		var team := OptionButton.new()
		team.name = "InspectorTeam"
		for t in ["なし", "攻め側（0）", "守り側（1）"]: team.add_item(t)
		team.select(int(first.get("team", -1)) + 1)
		team.item_selected.connect(func(i: int) -> void:
			_set_selected_value("team", null if i == 0 else i - 1, "物の勢力"))
		tr.add_child(team)
		_inspector.add_child(tr)
	var row := HBoxContainer.new()
	if any_dir:
		for pair in [["↺ 回す", -1], ["↻ 回す", 1]]:
			var b := Button.new()
			b.text = pair[0]
			b.pressed.connect(func() -> void:
				var keep := _sel()
				_after_op(Ops.rotate(editor, keep, pair[1]), keep))
			row.add_child(b)
	if objs.size() > 1:
		var rg := Button.new()
		rg.name = "InspectorRotateGroup"
		rg.text = "並びごと回す"
		rg.tooltip_text = "選んだ物の並びを、まとめて右に90度回します（R / Shift+R）"
		rg.pressed.connect(func() -> void:
			var keep := _sel()
			_after_op(Ops.rotate_group(editor, keep, 1), keep))
		row.add_child(rg)
	var fl := Button.new()
	fl.name = "InspectorFlip"
	fl.text = "裏返す"
	fl.tooltip_text = "左右に裏返します（F）。向きのない物（木・岩など）だけに効きます"
	fl.pressed.connect(func() -> void:
		var keep := _sel()
		_after_op(Ops.flip(editor, keep), keep))
	row.add_child(fl)
	var del := Button.new()
	del.name = "InspectorDelete"
	del.text = "消す"
	del.pressed.connect(delete_selected)
	row.add_child(del)
	var dup := Button.new()
	dup.text = "複製"
	dup.pressed.connect(duplicate_selected)
	row.add_child(dup)
	_inspector.add_child(row)
	var row2 := HBoxContainer.new()
	var same := Button.new()
	same.name = "InspectorSelectSame"
	same.text = "同じ種類をすべて選ぶ"
	same.pressed.connect(select_same)
	row2.add_child(same)
	var rep := Button.new()
	rep.name = "InspectorReplace"
	var cur_name: String = editor.map.object_defs.get(current, {}).get("name", current)
	rep.text = "「%s」に入れ替える" % cur_name
	rep.tooltip_text = "パレットで選んでいる物に、種類だけ入れ替えます（位置・向き・浮かせる高さは残す）"
	rep.disabled = current == "" or not editor.map.object_defs.has(current)
	rep.pressed.connect(func() -> void:
		var keep := _sel()
		_after_op(Ops.replace(editor, keep, current), keep))
	row2.add_child(rep)
	_inspector.add_child(row2)
	var info := "置いた位置 (%d, %d)" % [int(first.x), int(first.y)]
	if float(first.get("dx", 0.0)) != 0.0 or float(first.get("dy", 0.0)) != 0.0:
		info += "　ずらし (%.3f, %.3f)" % [float(first.get("dx", 0.0)), float(first.get("dy", 0.0))]
	_inspector.add_child(editor.make_note(info))


# 地図に置いた物の種類ごとの数。押すとその種類をすべて選ぶ（どこにあるか探すとき）
func _object_census(box: VBoxContainer) -> void:
	box.add_child(editor.make_label("置いた物の一覧（押すとその種類をすべて選ぶ）"))
	var list := ItemList.new()
	list.name = "ObjectCensus"
	list.custom_minimum_size.y = 120
	list.auto_height = false
	_census = list
	_fill_census()
	list.item_selected.connect(func(i: int) -> void:
		var want: String = list.get_item_metadata(i)
		object_selection.filter = 0
		_selection_filter.select(0)
		object_selection.select_where(editor, func(ob: Dictionary) -> bool: return ob.id == want)
		_after_op("", object_selection.selected.duplicate()))
	box.add_child(list)


var _census: ItemList
var _census_rev := -1

func _fill_census() -> void:
	var list := _census
	_census_rev = editor.revision
	list.clear()
	var counts := {}
	for ob in editor.map.objects:
		counts[ob.id] = int(counts.get(ob.id, 0)) + 1
	var ids: Array = counts.keys()
	ids.sort_custom(func(a, b) -> bool: return counts[a] > counts[b] if counts[a] != counts[b] else String(a) < String(b))
	for id in ids:
		var nm: String = editor.map.object_defs.get(id, {}).get("name", id)
		var i := list.add_item("%s × %d" % [nm, counts[id]])
		list.set_item_metadata(i, id)


func delete_selected() -> void:
	var n := Ops.delete(editor, _sel())
	if n > 0: editor._message("%d 個消しました" % n)
	_after_op("", [])


func copy_selected(cut := false) -> void:
	var sel := _sel()
	if sel.is_empty(): return
	object_clipboard.clear()
	for k in sel: object_clipboard.append(Ops.copy_of(editor.map.objects[k]))
	editor._message("物を %d 個写しました" % sel.size())
	if cut: delete_selected()


func paste_at(c: Vector2i) -> void:
	if object_clipboard.is_empty(): return
	var placed := Ops.paste(editor, object_clipboard, Ops.anchor_of(object_clipboard), c)
	editor._message("物を %d 個貼りました・%d 個見送り" % [placed.size(), object_clipboard.size() - placed.size()])
	_after_op("", placed)


func duplicate_selected() -> void:
	var sel := _sel()
	if sel.is_empty(): return
	var clip: Array = []
	for k in sel: clip.append(Ops.copy_of(editor.map.objects[k]))
	var a := Ops.anchor_of(clip)
	var at: Vector2i = editor._hover if editor.map.in_bounds(editor._hover) else a + Vector2i(1, 1)
	if at == a: at = a + Vector2i(1, 1)
	var placed := Ops.paste(editor, clip, a, at)
	editor._message("複製 %d 個・%d 個見送り" % [placed.size(), clip.size() - placed.size()])
	_after_op("", placed)


func select_same() -> void:
	var ids := {}
	for k in _sel(): ids[editor.map.objects[k].id] = true
	object_selection.select_where(editor, func(ob: Dictionary) -> bool: return ids.has(ob.id))
	_after_op("", object_selection.selected.duplicate())


# 物を選ぶモードのキー。editor_main が地図の写し（範囲）より先に聞く
func selection_key(k: InputEventKey) -> bool:
	if mode != Mode.SELECT or editor.map == null: return false
	if object_selection.is_automatic():
		if not k.ctrl_pressed or k.alt_pressed or k.keycode != KEY_A: return false
		object_selection.select_where(editor, func(_ob: Dictionary) -> bool: return true)
		_update_selection_details()
		editor.queue_redraw()
		return true
	if k.ctrl_pressed and not k.alt_pressed:
		match k.keycode:
			KEY_C: copy_selected(); return true
			KEY_X: copy_selected(true); return true
			KEY_V:
				if object_clipboard.is_empty(): return false
				paste_at(editor._hover); return true
			KEY_D: duplicate_selected(); return true
			KEY_A:
				object_selection.select_where(editor, func(_ob: Dictionary) -> bool: return true)
				_after_op("", object_selection.selected.duplicate()); return true
		return false
	if k.alt_pressed or k.meta_pressed: return false
	var sel := _sel()
	match k.keycode:
		KEY_DELETE, KEY_BACKSPACE:
			if sel.is_empty(): return false
			delete_selected(); return true
		KEY_Q:
			if sel.is_empty(): return false
			_after_op(Ops.rotate(editor, sel, -1 if k.shift_pressed else 1), sel); return true
		KEY_F:
			if sel.is_empty(): return false
			_after_op(Ops.flip(editor, sel), sel); return true
		KEY_R:
			if sel.is_empty(): return false
			_after_op(Ops.rotate_group(editor, sel, -1 if k.shift_pressed else 1), sel); return true
		KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN:
			if sel.is_empty(): return false
			var d := {KEY_LEFT: Vector2i(-1, 0), KEY_RIGHT: Vector2i(1, 0), KEY_UP: Vector2i(0, -1), KEY_DOWN: Vector2i(0, 1)}[k.keycode] as Vector2i
			if k.shift_pressed: _after_op(Ops.nudge(editor, sel, Vector2(d) * 0.125), sel)
			else: _after_op(Ops.move(editor, sel, d), sel)
			return true
	return false


# 選んだ物の向きと高さを引き継ぎ、次のクリックから同じ物を置く。
func _use_selection() -> void:
	var selected := _sel()
	if selected.size() != 1: return
	_place_like(editor.map.objects[selected[0]])


# 一覧の分類も採った物に合わせ、高さと向きの値を維持する。
func _place_like(ob: Dictionary) -> void:
	current = ob.id
	height = int(ob.get("h",-1))
	dir = int(ob.get("dir",0))
	if category != "すべて": category = ob.def.get("category","その他")
	_choose_mode(Mode.PLACE)


# 配置へ渡す前に、選択専用のドラッグと地図からの切り取りを区別する。
func selection_pointer(event: InputEvent) -> bool:
	if mode != Mode.SELECT or editor.map == null: return false
	if object_selection.is_automatic():
		return object_selection.pointer(editor, event) if event is InputEventMouse else false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		if object_selection.hover(editor,event.position):
			_place_like(editor.map.objects[object_selection.current_candidate])
			return true
	# Ctrl を押しながら選んだ物をつかんでドラッグすると、まとめて動かす（ふつうのドラッグは枠で選ぶ）
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and event.ctrl_pressed and not event.shift_pressed and not event.alt_pressed and not editor._ruler_held and not editor._panning:
			if object_selection.hover(editor, event.position) and object_selection.selected.has(object_selection.current_candidate) and editor.map.in_bounds(editor._hover):
				group_drag_from = editor._hover
				return true
		elif not event.pressed and group_drag_from.x >= 0:
			var delta: Vector2i = editor._hover - group_drag_from
			group_drag_from = Vector2i(-1, -1)
			if delta != Vector2i.ZERO and editor.map.in_bounds(editor._hover):
				var sel := _sel()
				_after_op(Ops.move(editor, sel, delta), sel)
			return true
	if event is InputEventMouseMotion and group_drag_from.x >= 0:
		editor.queue_redraw()
		return true
	if event is InputEventMouse: return object_selection.pointer(editor,event)
	return false


# カーソルの所に、置く物の絵を薄く出す
func draw_preview(node: Node2D) -> void:
	draw_projected_preview(node,editor)


# 同じ配置候補を操作中の画面ともう一方の画面に投影する。
func draw_projected_preview(node: Node2D, surface) -> void:
	# 散らす・消すブラシは、物の絵ではなく筆の輪郭（エディターが描く）だけを出す。
	if mode in [Mode.SCATTER, Mode.ERASE]: return
	if mode == Mode.WALL:
		_draw_wall_preview(node, surface)
		return
	if mode == Mode.PREFAB:
		_draw_prefab_preview(node, surface)
		return
	if mode == Mode.BREAK_PREVIEW:
		_draw_break_preview(node,surface)
		return
	if mode == Mode.SELECT:
		object_selection.draw(editor,node,surface)
		_draw_group_drag(node, surface)
		return
	var c: Vector2i = editor._hover
	if not editor.map.in_bounds(c) or not editor.map.object_defs.has(current) or mode == Mode.REMOVE: return
	if mode == Mode.MOVE:
		if not editor._painting or _stairs_start.x < 0: return
		var ob: Dictionary
		if _auto_move:
			ob = editor.map.auto_object_at(editor.map.auto_source_at(_stairs_start))
		elif _moving >= 0 and _moving < editor.map.objects.size():
			ob = editor.map.objects[_moving]
		if ob.is_empty(): return
		var reason := ""
		for cell in editor.map.object_cells(ob):
			if editor.selection_weight(cell) < 0.5: reason = "選択範囲の外"
			if _moving >= 0 and editor._object_at(cell) != _moving: reason = "土台の上に物がある"
		var moved := ob.duplicate()
		moved.x += c.x - _stairs_start.x
		moved.y += c.y - _stairs_start.y
		var index := placement_preview.index_for(editor,ob.id,ob.h,_moving)
		placement_preview.draw_site(editor,node,surface,moved,index,true,false,reason)
		return
	var h := height if bool(_def().get("adjustable",false)) else -1
	if editor._painting and mode in [Mode.LINE,Mode.STAIRS,Mode.ALONG]:
		if _stairs_start.x < 0: return
		if mode in [Mode.LINE, Mode.ALONG]:
			var sites := _line_sites(c) if mode == Mode.LINE else along_sites(_stairs_start, c)
			var index := placement_preview.index_for(editor,current,h,-1).duplicate(true)
			for i in sites.size():
				var ob: Dictionary = editor.make_object(current,sites[i],h,dir)
				placement_preview.draw_site(editor,node,surface,ob,index,i==sites.size()-1,true)
		else:
			var line := _line(_stairs_start,c)
			var up := _stair_direction(c)
			for k in line.size():
				var hk := _stair_height(k,line.size())
				_ghost(node,surface,"stairs_stone",line[k],hk,up,k==line.size()-1)
		return
	_ghost(node,surface,current,c,h,dir,true)


# 両画面は同じ再生時間を参照する。配置や履歴には触れず、クリックするたび最初から試せる。
func process(delta: float) -> void:
	if mode == Mode.BREAK_PREVIEW and not _break_clip.is_empty() and _break_cell.x >= 0:
		_break_elapsed = minf(_break_elapsed+delta,_break_clip.frames.size()/_break_clip.fps)


# 再生前はカーソル、再生中と終了後はクリックしたマスに同じ足元で描く。
func _draw_break_preview(node: Node2D, surface) -> void:
	if _break_clip.is_empty(): return
	var c: Vector2i = editor._hover if _break_cell.x < 0 else _break_cell
	if not editor.map.in_bounds(c): return
	var frame := mini(floori(_break_elapsed*_break_clip.fps),_break_clip.frames.size()-1)
	var tex: Texture2D = _break_clip.frames[frame]
	var anchor: Array = _def().get("anchor",[0.5,0.5])
	var point: Vector2 = surface._g(c.x+anchor[0],c.y+anchor[1])
	var factor: float = 1.0 if surface == editor else surface.zoom_value
	var offset: Vector2 = _break_clip.foot
	if surface.view_mode == "top":
		factor *= float(editor.TOP_CELL) / maxi(tex.get_width(),tex.get_height())
		offset = tex.get_size()*0.5
	node.draw_texture_rect(tex,Rect2(point-offset*factor,tex.get_size()*factor),false)


# 単体の下見では占有表を書き換えない。
func _ghost(node: Node2D, surface, id: String, c: Vector2i, h: int, direction: int, caption: bool) -> void:
	var ob: Dictionary = editor.make_object(id,c,h,direction)
	var index := placement_preview.index_for(editor,id,h,-1)
	placement_preview.draw_site(editor,node,surface,ob,index,caption,false)


# ---- 城壁を引く ----
var _wall_pending := false

# 筆の記録（end_edit）が終わってから、別の記録として作る。
func _build_wall_later() -> void:
	if not _wall_pending: return
	_wall_pending = false
	build_wall(true)


# 置いた角から城壁・塔・門・階段を作る。囲ったときは closed。
func build_wall(closed: bool) -> Dictionary:
	if wall.points.is_empty(): return {}
	if wall.points.size() < 2 and not closed:
		editor._message("角を2つ以上置いてください")
		return {}
	editor.begin_edit()
	var result: Dictionary = wall.build(editor, closed)
	editor._flush()
	editor.end_edit("城壁を引く")
	wall.clear()
	editor._message("壁 %d・塔 %d・門 %d・階段 %d を置きました%s" % [result.walls, result.towers, result.gates, result.stairs, "（%d か所は物があり見送り）" % result.skipped if result.skipped > 0 else ""])
	return result


func _wall_options(box: VBoxContainer) -> void:
	var defs: Dictionary = editor.map.object_defs
	box.add_child(editor.make_note("クリックで角を置き、最初の角をクリックすると囲って作ります。壁の絵は高さに合わせて作るので、角や端も自動でつながります。"))
	var row := HBoxContainer.new()
	row.add_child(editor.make_label("壁"))
	var kinds := OptionButton.new()
	kinds.name = "WallKind"
	var choices: Array = wall.wall_choices(defs)
	for id in choices:
		kinds.add_item(String(defs[id].get("name", id)))
		kinds.set_item_metadata(kinds.item_count - 1, id)
		if id == wall.wall_id: kinds.select(kinds.item_count - 1)
	kinds.item_selected.connect(func(i): wall.wall_id = kinds.get_item_metadata(i))
	row.add_child(kinds)
	box.add_child(row)
	_wall_number(box, "WallHeight", "高さ", wall.height, 1, 120, func(v): wall.height = int(v))
	var tower := CheckBox.new()
	tower.name = "WallTowers"
	tower.text = "角と間隔ごとに塔を立てる"
	tower.button_pressed = wall.towers
	tower.toggled.connect(func(on): wall.towers = on)
	box.add_child(tower)
	_wall_number(box, "WallTowerGap", "塔の間隔（0＝角だけ）", wall.tower_gap, 0, 64, func(v): wall.tower_gap = int(v))
	var stairs_box := CheckBox.new()
	stairs_box.name = "WallStairs"
	stairs_box.text = "囲ったとき、内側に階段を付ける"
	stairs_box.button_pressed = wall.stairs
	stairs_box.toggled.connect(func(on): wall.stairs = on)
	box.add_child(stairs_box)
	_wall_number(box, "WallStairsGap", "階段の間隔", wall.stairs_gap, 2, 64, func(v): wall.stairs_gap = int(v))
	var make := Button.new()
	make.name = "WallBuild"
	make.text = "今の線で作る（Enter）"
	make.pressed.connect(func(): build_wall(false))
	box.add_child(make)


func _wall_number(box: VBoxContainer, node_name: String, caption: String, value: int, lo: int, hi: int, change: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_child(editor.make_label(caption))
	var slider = preload("number_slider.gd").new()
	slider.name = node_name
	slider.min_value = lo
	slider.max_value = hi
	slider.step = 1
	slider.value = value
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(change)
	row.add_child(slider)
	box.add_child(row)


# 置いた角とカーソルまでの線を、置く予定の壁の下見で出す。
func _draw_wall_preview(node: Node2D, surface) -> void:
	var hover: Vector2i = editor._hover
	var extra := hover if editor.map.in_bounds(hover) else Vector2i(-1, -1)
	var run: Array[Vector2i] = wall.cells(extra, false)
	if run.is_empty(): return
	var defs: Dictionary = editor.map.object_defs
	if not defs.has(wall.wall_id): return
	var h := wall.height if bool(defs[wall.wall_id].get("adjustable", false)) else -1
	var index := placement_preview.index_for(editor, wall.wall_id, h, -1).duplicate(true)
	for i in run.size():
		var id := wall.gate_id if wall.gates.has(run[i]) else wall.wall_id
		var ob: Dictionary = editor.make_object(id, run[i], h if id == wall.wall_id else -1, 0)
		placement_preview.draw_site(editor, node, surface, ob, index, i == run.size() - 1, true)



# ---- 組み物（プレハブ） ----
var _prefab_at := Vector2i(-1, -1)
var _prefab_list: ItemList
var _prefab_category := ""   # 一覧の分類の絞り込み（"" はすべて）
var _prefab_words := ""      # 一覧の言葉の絞り込み


func _place_prefab_later() -> void:
	if _prefab_at.x < 0: return
	var at := _prefab_at
	_prefab_at = Vector2i(-1, -1)
	place_prefab(at)


# 組み物を置き、結果を知らせる。戻り値は置いた数
func place_prefab(at: Vector2i) -> int:
	var r: Array = prefab.place(editor, at)
	editor._message("組み物「%s」：%d 個置きました%s" % [String(prefab.prefabs.get(prefab.current, {}).get("name", "")), r[0], "（%d 個は重なるので見送り）" % r[1] if r[1] > 0 else ""])
	return r[0]


func _prefab_options(box: VBoxContainer) -> void:
	prefab.sync(editor)
	box.add_child(editor.make_label("組み物（%s）" % prefab.world))
	if prefab.prefabs.is_empty():
		box.add_child(editor.make_note("まだ組み物がありません。「物を選ぶ」で物を選び、「組み物にする」で作ります。"))
		return
	# 絞り込み：分類と言葉（名前・分類・中の物の ID）
	var filters := HBoxContainer.new()
	var cats := OptionButton.new()
	cats.name = "PrefabCategoryFilter"
	cats.add_item("すべての分類")
	cats.set_item_metadata(0, "")
	for c in prefab.categories():
		cats.add_item(String(c))
		cats.set_item_metadata(cats.item_count - 1, c)
		if c == _prefab_category: cats.select(cats.item_count - 1)
	if cats.selected < 0: cats.select(0)
	cats.item_selected.connect(func(i: int) -> void:
		_prefab_category = String(cats.get_item_metadata(i))
		_fill_prefab_list())
	filters.add_child(cats)
	var search := LineEdit.new()
	search.name = "PrefabSearch"
	search.placeholder_text = "名前・物で探す"
	search.text = _prefab_words
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search.text_changed.connect(func(t: String) -> void:
		_prefab_words = t
		_fill_prefab_list())
	filters.add_child(search)
	box.add_child(filters)
	_prefab_list = ItemList.new()
	_prefab_list.name = "PrefabList"
	_prefab_list.custom_minimum_size = Vector2(0, 220)
	_prefab_list.fixed_icon_size = prefab.THUMB
	_prefab_list.icon_mode = ItemList.ICON_MODE_LEFT
	_prefab_list.item_selected.connect(func(i: int) -> void:
		prefab.choose(String(_prefab_list.get_item_metadata(i)))
		editor._select_tool(editor.tool_i))
	box.add_child(_prefab_list)
	_fill_prefab_list()
	var ids: Array = prefab.ids()
	if prefab.current == "" and not ids.is_empty():
		prefab.choose(ids[0])
		if _prefab_list.item_count > 0: _prefab_list.select(0)
	var cat_row := HBoxContainer.new()
	var cat_edit := LineEdit.new()
	cat_edit.name = "PrefabCategory"
	cat_edit.placeholder_text = "分類（例：露店）"
	cat_edit.text = String(prefab.prefabs.get(prefab.current, {}).get("category", ""))
	cat_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cat_row.add_child(cat_edit)
	var cat_set := Button.new()
	cat_set.name = "PrefabSetCategory"
	cat_set.text = "分類を変える"
	cat_set.pressed.connect(func() -> void:
		if prefab.set_category(prefab.current, cat_edit.text): editor._select_tool(editor.tool_i))
	cat_row.add_child(cat_set)
	box.add_child(cat_row)
	var ground := CheckBox.new()
	ground.name = "PrefabWithGround"
	ground.text = "地面の高さと地形も写す"
	ground.button_pressed = prefab.with_ground
	ground.disabled = not prefab.has_ground()
	ground.tooltip_text = "地面を含めて作った組み物だけ。クリックしたマスの高さを基準にします"
	ground.toggled.connect(func(on: bool) -> void: prefab.with_ground = on)
	box.add_child(ground)
	var row := HBoxContainer.new()
	var rename := LineEdit.new()
	rename.name = "PrefabRename"
	rename.placeholder_text = "新しい名前"
	rename.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(rename)
	var rb := Button.new()
	rb.text = "名前を変える"
	rb.pressed.connect(func() -> void:
		if prefab.rename(prefab.current, rename.text): editor._select_tool(editor.tool_i))
	row.add_child(rb)
	box.add_child(row)
	var del := Button.new()
	del.name = "PrefabDelete"
	del.text = "この組み物を消す"
	del.pressed.connect(func() -> void:
		var name := String(prefab.prefabs.get(prefab.current, {}).get("name", ""))
		if prefab.remove(prefab.current):
			editor._message("組み物「%s」を消しました" % name)
			editor._select_tool(editor.tool_i))
	box.add_child(del)


# 組み物の一覧を、絞り込みに合わせて小さな絵と名前で並べ直す
func _fill_prefab_list() -> void:
	if _prefab_list == null or not is_instance_valid(_prefab_list): return
	_prefab_list.clear()
	var image_of := func(id: String) -> Image: return editor.object_image(id)
	var foot_of := func(id: String) -> Vector2: return editor.object_foot(id)
	for id in prefab.filtered(_prefab_category, _prefab_words):
		var rec: Dictionary = prefab.prefabs[id]
		var label := "%s　［%s］物 %d%s" % [String(rec.get("name", id)), prefab.category_of(id), rec.get("objects", []).size(), "・地面" if rec.has("tiles") else ""]
		var k := _prefab_list.add_item(label, prefab.thumbnail(id, image_of, foot_of))
		_prefab_list.set_item_metadata(k, id)
		if id == prefab.current: _prefab_list.select(k)


# 「物を選ぶ」の欄：選んだ物から組み物を作る
func _prefab_maker(box: VBoxContainer) -> void:
	box.add_child(HSeparator.new())
	box.add_child(editor.make_label("組み物にする"))
	var name := LineEdit.new()
	name.name = "PrefabName"
	name.placeholder_text = "名前（例：見張り台）"
	box.add_child(name)
	var category := LineEdit.new()
	category.name = "PrefabMakeCategory"
	category.placeholder_text = "分類（例：露店。空なら分類なし）"
	box.add_child(category)
	var ground := CheckBox.new()
	ground.name = "PrefabGround"
	ground.text = "地面の高さと地形も含める"
	box.add_child(ground)
	var make := Button.new()
	make.name = "PrefabMake"
	make.text = "選んだ物を組み物にする"
	make.pressed.connect(func() -> void: make_prefab(name.text, ground.button_pressed, category.text))
	box.add_child(make)


func make_prefab(name: String, ground: bool, category := "") -> String:
	var selected := _sel()
	if selected.is_empty():
		editor._message("先に手で置いた物を選んでください")
		return ""
	if name.strip_edges() == "":
		editor._message("組み物の名前を入れてください")
		return ""
	prefab.sync(editor)
	var id: String = prefab.make_from(editor, selected, name, ground, category)
	if id == "":
		editor._message("組み物を保存できませんでした")
		return ""
	prefab.choose(id)
	editor._message("組み物「%s」を作りました（物 %d 個）。「組み物を置く」で置けます" % [name.strip_edges(), prefab.prefabs[id].objects.size()])
	return id


func _draw_prefab_preview(node: Node2D, surface) -> void:
	var c: Vector2i = editor._hover
	if prefab.clip == null or not editor.map.in_bounds(c): return
	var plan: Array[Dictionary] = prefab.placement_plan(editor, c)
	for i in plan.size():
		var site := plan[i]
		placement_preview.draw_site(editor, node, surface, site.object, {},
			i == plan.size() - 1, false, site.reason, true)
