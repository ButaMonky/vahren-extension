# 守りの道具（マスク。TASK-033）：塗ったマスは、地形・高さ・岸の形が他の道具で変わらなくなる。
#   守りは地図ファイルには保存しない（エディターを閉じるか、別の地図を開くと消える）。元に戻すの記録にも入れない（選んだ範囲と同じ扱い）。
#   物の置き換えや、地図の入れ替え・大きさの変更は守らない。
extends "res://scripts/editor/shape_tool.gd"

var mode := 0            # 0 守る 1 外す
var _mask_stroke := {}
var min_h := 20          # 条件「高さ □ 以上を守る」
var max_h := 6           # 条件「高さ □ 以下を守る」
var terrain_id := ""     # 条件「この地形を守る」


func _init() -> void:
	field = "terrain"    # 塗りつぶしは同じ地形のつながりを選ぶ
	title = "守り"
	hint = "[左ドラッグ] 守る（または外す）マスを塗る　[右クリック] その場所の地形を「この地形を守る」に選ぶ"
	key = KEY_V


func activate() -> void:
	editor.display.flags |= editor.display.FLAG_MASK


func build_options(box: VBoxContainer) -> void:
	super(box)
	box.add_child(editor.make_label("塗ると"))
	var group := ButtonGroup.new()
	var row := HBoxContainer.new()
	for i in 2:
		var b := Button.new()
		b.text = ["守る", "外す"][i]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == mode
		b.custom_minimum_size = Vector2(110, 32)
		b.pressed.connect(func() -> void: mode = i)
		row.add_child(b)
	box.add_child(row)
	var on := CheckBox.new()
	on.text = "守りを効かせる（外すと、守った所も変えられる）"
	on.button_pressed = editor.mask_enabled
	on.toggled.connect(func(v: bool) -> void: editor.mask_enabled = v)
	box.add_child(on)
	box.add_child(editor.make_label("条件でまとめて守る"))
	var r1 := HBoxContainer.new()
	var s1: SpinBox = editor._spin(0, 255, min_h)
	s1.value_changed.connect(func(v: float) -> void: min_h = int(v))
	r1.add_child(s1)
	r1.add_child(editor._button("以上の高さを守る", func() -> void: protect_height(min_h, 255)))
	box.add_child(r1)
	var r2 := HBoxContainer.new()
	var s2: SpinBox = editor._spin(0, 255, max_h)
	s2.value_changed.connect(func(v: float) -> void: max_h = int(v))
	r2.add_child(s2)
	r2.add_child(editor._button("以下の高さを守る", func() -> void: protect_height(0, max_h)))
	box.add_child(r2)
	var r3 := HBoxContainer.new()
	var ob := OptionButton.new()
	var ids: Array[String] = editor.terrain_ids()
	for k in ids.size():
		ob.add_item(String(editor.data["terrains"][ids[k]].get("name", ids[k])))
		if ids[k] == terrain_id:
			ob.selected = k
	if terrain_id == "" and not ids.is_empty():
		terrain_id = ids[0]
	ob.item_selected.connect(func(k: int) -> void: terrain_id = ids[k])
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r3.add_child(ob)
	r3.add_child(editor._button("を守る", func() -> void: protect_terrain(terrain_id)))
	box.add_child(r3)
	var r4 := HBoxContainer.new()
	r4.add_child(editor._button("反転", func() -> void: invert()))
	r4.add_child(editor._button("全部外す", func() -> void: clear()))
	box.add_child(r4)
	box.add_child(editor.make_note("守った所は青く表示します（表示 →「守った所」）。地形・高さ・岸の形を守ります。物は守りません"))


func status_text() -> String:
	return "守っているマス %d" % editor.mask_count()


# 対称を使った一筆については、実際に変えたマスだけを記録する。
func begin_stroke(c: Vector2i) -> void:
	super(c)
	_mask_stroke.clear()


# 同じマスを二度通っても、押した時の守りを一度だけ覚える。
func apply(cells: Array[Vector2i]) -> void:
	var sites: Array[Vector2i] = editor.symmetry_cells(cells)
	var protect := mode == 0
	if editor.symmetry_mode != "none" and editor._painting:
		for c in sites:
			if editor.is_masked(c) != protect: _mask_stroke[c] = true
	editor.mask_set(sites, protect)


# 元から守られていた場所はそのままに、鏡像と元を一緒に取り消せるようにする。
func end_stroke() -> void:
	super()
	if _mask_stroke.is_empty(): return
	var sites: Array[Vector2i] = []
	sites.assign(_mask_stroke.keys())
	editor.history.push("守りを対称に描く", editor.mask_set.bind(sites, mode != 0), editor.mask_set.bind(sites, mode == 0))
	_mask_stroke.clear()


func protect_height(lo: int, hi: int) -> void:
	editor.mask_where(func(i: int) -> bool: return editor.map.heights[i] >= lo and editor.map.heights[i] <= hi, true)


func protect_terrain(id: String) -> void:
	editor.mask_where(func(i: int) -> bool: return editor.map.terrain[i] == id, true)


func invert() -> void:
	editor.mask_where(func(_i: int) -> bool: return true, null)


func clear() -> void:
	editor.mask_where(func(_i: int) -> bool: return true, false)


func pick(c: Vector2i) -> void:
	terrain_id = editor.map.terrain[editor.map.idx(c)]
	editor._select_tool(editor.tool_i)
