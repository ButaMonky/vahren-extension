# カーブに沿った高さを、円・線分の周囲・線の向きのいずれかに描く地形の道具。
# ドラッグ中は描画だけを行い、離したときに他の道具と同じ地図の履歴へまとめて書き込む。
extends "editor_tool.gd"

const ShapeMath := preload("shape_math.gd")
const ShapePresets := preload("shape_presets.gd")
const HeightShapes := preload("height_shapes.gd")
const CurveEdit := preload("curve_edit.gd")
const KINDS := {"revolve": "回す", "sweep": "沿わせる", "edge": "端から"}
const MODES := {"replace": "置き換え", "add": "足す", "max": "高い方", "min": "低い方"}
const UNSET := Vector2i(-1, -1)

var kind := "revolve"
var radius := 12
var height := 24
var base_from_click := true
var base_h := 0
var mode := "max"
var shape: ShapeCurve = ShapeCurve.preset("hill"):
	set(value):
		shape = value
		if is_instance_valid(_curve_edit):
			_curve_edit.shape = value

var _curve_edit: CurveEdit
var _presets := {}
var _selected_name := ""
var _preset_option: OptionButton
var _kind_option: OptionButton
var _mode_option: OptionButton
var _name_input: LineEdit
var _delete_button: Button
var _radius_spin: SpinBox
var _height_spin: SpinBox
var _start := UNSET
var _base := 0
var _preview_end := UNSET
var _preview_bounds := Rect2i()
var absolute_height:=false
var absolute_target:=64
var _preview_symmetry := []
var _pane_previews:Dictionary={}
var _preview_mesh: ArrayMesh


# F は貼り付け中の左右反転に使うため、道具を選ぶキーには J を使う。
func _init() -> void:
	title = "形を作る"
	key = KEY_J
	hint = "回す：クリックで丘、ドラッグで半径を指定　沿わせる・端から：始点から終点へドラッグ"


# 大きさはこの道具の半径を使う。
func uses_brush() -> bool:
	return false


# 通常のブラシの連続塗りを止め、離したときだけ地図へ書き込む。
func uses_shape() -> bool:
	return true


# 下の窓と道具で同じカーブを編集する。道具を選び直しても点を保つ。
func curve_panel() -> Control:
	if not is_instance_valid(_curve_edit):
		_curve_edit = CurveEdit.new()
		_curve_edit.name = "CurveEdit"
		_curve_edit.shape = shape
	return _curve_edit


# 形の作り方、半径、高さ、混ぜ方を上の帯から直接変えられるようにする。
func build_quick(bar: HBoxContainer) -> void:
	bar.add_child(editor.make_label("形"))
	_preset_option = OptionButton.new()
	_preset_option.fit_to_longest_item = false
	_preset_option.clip_text = true
	_preset_option.custom_minimum_size.x = 150
	_preset_option.allow_reselect = true
	_preset_option.item_selected.connect(func(i: int) -> void: _apply_named(_preset_option.get_item_text(i)))
	bar.add_child(_preset_option)
	_reload_presets()

	_kind_option = _choice(bar, "種類", KINDS, kind, _set_kind)
	bar.add_child(editor.make_label("半径"))
	_radius_spin = editor._spin(1, 256, radius)
	_radius_spin.editable = kind != "edge"
	_radius_spin.value_changed.connect(func(v: float) -> void: radius = int(v))
	bar.add_child(_radius_spin)
	bar.add_child(editor.make_label("高さ"))
	_height_spin = editor._spin(-255, 255, height)
	_height_spin.value_changed.connect(func(v: float) -> void: height = int(v))
	bar.add_child(_height_spin)
	var kind_height:=OptionButton.new()
	kind_height.add_item("相対");kind_height.add_item("絶対");kind_height.select(int(absolute_height))
	bar.add_child(kind_height)
	var absolute_knob:=preload("number_slider.gd").new()
	absolute_knob.max_value=255;absolute_knob.value=absolute_target;absolute_knob.prefix="絶対高度"
	var absolute_input:=absolute_knob.formatted_input()
	absolute_input.custom_minimum_size.x=72
	absolute_input.text="〔%d〕"%absolute_target
	absolute_input.tooltip_text="〔絶対高度〕または海面からの差"
	bar.add_child(absolute_knob)
	absolute_knob.value_changed.connect(func(v): absolute_target=roundi(v);_preview_symmetry=[])
	absolute_knob.visible=absolute_height
	_height_spin.visible=not absolute_height
	absolute_input.text_changed.connect(func(s):
		if s.begins_with("〔") and s.ends_with("〕"):s=s.trim_prefix("〔").trim_suffix("〕")
		elif s.is_valid_int():s=str(editor._height_ui.sea_level()+int(s))
		if s.is_valid_int():absolute_target=clampi(int(s),0,255);_preview_symmetry=[])
	kind_height.item_selected.connect(func(i):absolute_height=bool(i);absolute_knob.visible=absolute_height;_height_spin.visible=not absolute_height;_preview_symmetry=[])
	_mode_option = _choice(bar, "混ぜ方", MODES, mode, func(value: String) -> void: mode = value)


# 保存や削除の直後にも、名前順の一覧と現在の選択をそろえる。
func _reload_presets() -> void:
	_presets = ShapePresets.load_all()
	if not _presets.has(_selected_name):
		_selected_name = ""
	_preset_option.clear()
	for preset_name: String in _presets:
		_preset_option.add_item(preset_name)
	_preset_option.select(_presets.keys().find(_selected_name))
	if _selected_name.is_empty():
		_preset_option.text = "形を選ぶ"


# 選択した形を道具と下のカーブに適用し、上の帯に同じ値を示す。
func _apply_named(preset_name: String) -> void:
	_selected_name = preset_name
	ShapePresets.apply(self, _presets[preset_name])
	_kind_option.select(KINDS.keys().find(kind))
	_mode_option.select(MODES.keys().find(mode))
	_radius_spin.set_value_no_signal(radius)
	_radius_spin.editable = kind != "edge"
	_height_spin.set_value_no_signal(height)
	_preview_end = UNSET
	_show_save_name()


# 選択肢の表示名と設定値を対応させる。
func _choice(bar: HBoxContainer, caption: String, names: Dictionary, current: String, select: Callable) -> OptionButton:
	bar.add_child(editor.make_label(caption))
	var options := OptionButton.new()
	for id in names:
		options.add_item(names[id])
		var index := options.item_count - 1
		options.set_item_metadata(index, id)
		if id == current:
			options.select(index)
	options.item_selected.connect(func(i: int) -> void: select.call(options.get_item_metadata(i)))
	bar.add_child(options)
	return options


# 端からの斜面は地図いっぱいに届くため、半径の入力を休止する。
func _set_kind(value: String) -> void:
	kind = value
	_radius_spin.editable = kind != "edge"


# 詳細欄で基準の高さを決め、形の保存と操作の説明を開けるようにする。
func sections() -> Array:
	return [["下の高さ", _build_base], ["形の保存", _build_save], ["説明", _build_help]]


# 地図から採る場合と、数値で決める場合を切り替える。
func sample_cell(c: Vector2i) -> void:
	base_h = editor.map.h_at(c)
	base_from_click = false
	editor._select_tool(editor.tool_i)


# 固定した下の高さとその切り替えを詳細欄に出す。
func _build_base(box: VBoxContainer) -> void:
	var check := CheckBox.new()
	check.text = "始点の地面の高さを使う"
	check.button_pressed = base_from_click
	box.add_child(check)
	var spin: SpinBox = editor._spin(0, 255, base_h)
	spin.editable = not base_from_click
	spin.value_changed.connect(func(v: float) -> void: base_h = int(v))
	box.add_child(spin)
	check.toggled.connect(func(on: bool) -> void:
		base_from_click = on
		spin.editable = not on)


# 名前を付けた保存と、ユーザーが保存した形の削除を受け付ける。
func _build_save(box: VBoxContainer) -> void:
	_name_input = LineEdit.new()
	_name_input.placeholder_text = "形の名前"
	_name_input.text_changed.connect(_update_delete_button)
	box.add_child(_name_input)
	box.add_child(editor._button("今の設定を保存", _save_named))
	_delete_button = editor._button("消す（自分の形だけ）", _remove_named)
	box.add_child(_delete_button)
	_show_save_name()


# 名前欄には選んだ形を表示し、同じ名前で上書きできるようにする。
func _show_save_name() -> void:
	if is_instance_valid(_name_input):
		_name_input.text = _selected_name
		_update_delete_button(_selected_name)


# 組み込みと同名の形は、自分で保存した方だけ消せる。
func _update_delete_button(value: String) -> void:
	if is_instance_valid(_delete_button):
		_delete_button.disabled = not ShapePresets.has_user(value.strip_edges())


# 画面のカーブと刻みを含めて保存し、上の帯からすぐに選べるようにする。
func _save_named() -> void:
	var preset_name := _name_input.text.strip_edges()
	var reason := ShapePresets.save_user(preset_name, ShapePresets.from_tool(self))
	if not reason.is_empty():
		editor._message(reason)
		return
	_selected_name = preset_name
	_reload_presets()
	_show_save_name()
	editor._message("「%s」を保存しました" % preset_name)


# 選択中の上書きを消したら、元の組み込みの設定を画面にも戻す。
func _remove_named() -> void:
	var preset_name := _name_input.text.strip_edges()
	var reason := ShapePresets.remove_user(preset_name)
	if not reason.is_empty():
		editor._message(reason)
		return
	_reload_presets()
	if _selected_name == preset_name:
		_apply_named(preset_name)
	else:
		_show_save_name()
	editor._message("「%s」の保存を消しました" % preset_name)


# 3種類の高さの付け方と、下のカーブの読み方を示す。
func _build_help(box: VBoxContainer) -> void:
	box.add_child(editor.make_note("回す：中心から外側へ。沿わせる：引いた線から両側へ。端から：始点から終点の向きへ高さを変えます。"))
	box.add_child(editor.make_note("下のカーブは、左が基準、右が端です。点をドラッグして形を変え、空いた所をダブルクリックして追加、右クリックで削除、Ctrl＋クリックで角を切り替えます。"))


# 下書きの基準となるマスと高さを、地図が変わる前に覚える。
func begin_stroke(c: Vector2i) -> void:
	_start = c
	_base = editor.map.h_at(c) if base_from_click else base_h
	_preview_end = UNSET


# 中心だけのクリックは設定した半径、ドラッグは中心から終点までの距離を使う。
func _radius_at(end: Vector2i) -> int:
	if kind == "revolve" and _start != UNSET and end != _start and editor.map.in_bounds(end):
		return clampi(roundi(Vector2(_start).distance_to(Vector2(end))), 1, 256)
	return radius


# 線を使う形は向きが決まってから確定する。点で作れるのは「回す」だけ。
func _can_draw(end: Vector2i) -> bool:
	return _start != UNSET and editor.map.in_bounds(end) and (kind == "revolve" or _start != end)


# 確定前に地図を離したときは変更せず、地図上で離したときは一筆として編集する。
func end_stroke() -> void:
	var end: Vector2i = editor._hover
	if _can_draw(end):
		radius = _radius_at(end)
		if is_instance_valid(_radius_spin):
			_radius_spin.set_value_no_signal(radius)
		var plan := _height_plan(end, ShapeMath.WHOLE_MAP)
		var step: int = editor.tools[1].snap_step
		for cell in plan:
			editor.set_cell(cell, "", HeightShapes.snap(plan[cell], step), -1)
	deactivate()


# 次の一筆に古い下書きが出ないようにする。
func deactivate() -> void:
	_start = UNSET
	_preview_end = UNSET
	_preview_mesh = null
	_pane_previews.clear()


# 下の帯に、今の形と地図に加える高さを示す。
func status_text() -> String:
	var settings := "高さ %+d、混ぜ方 %s" % [height, MODES[mode]]
	if kind != "edge":
		settings = "半径 %d、%s" % [_radius_at(editor._hover), settings]
	return "%s：%s" % [KINDS[kind], settings]


# 表示内の変わるマスだけに薄い色を重ねる。終点と表示範囲が同じ間は面を再利用する。
func _height_plan(end: Vector2i, bounds: Rect2i) -> Dictionary:
	var mirror: Callable = editor.symmetry_sources if editor.symmetry_mode != "none" else Callable()
	return ShapeMath.compute(editor.map, kind, _start, end, _radius_at(end), _base, absolute_target-_base if absolute_height else height, shape, "replace" if absolute_height else mode, bounds, mirror)


# 下書きと確定で同じ対称の形を使う。
func draw_preview(node: Node2D) -> void:
	var end: Vector2i = editor._hover
	if not _can_draw(end):
		return
	var bounds: Rect2i = editor.display._bounds(editor)
	var symmetry := [editor.symmetry_mode, editor.symmetry_center]
	if end != _preview_end or bounds != _preview_bounds or symmetry != _preview_symmetry:
		_preview_end = end
		_preview_bounds = bounds
		_preview_symmetry = symmetry
		_preview_mesh = _make_preview(end, bounds)
	if _preview_mesh != null:
		node.draw_mesh(_preview_mesh, null, Transform2D.IDENTITY, Color(0.55, 0.86, 1.0, 0.35))


# 確定と同じ高さ・刻み・守りを使い、地面に沿う四角をまとめて一枚の下書きにする。
func draw_projected_preview(node:Node2D,pane) -> void:
	var end:Vector2i=editor._hover
	if not _can_draw(end):return
	var key:=[end,pane._area,pane.map_center,pane.zoom_value,pane.size,editor.revision,editor.symmetry_mode,editor.symmetry_center,kind,radius,height,absolute_target,absolute_height,mode]
	var cached:Array=_pane_previews.get(pane.projection,[])
	if cached.is_empty() or cached[0]!=key:
		cached=[key,_make_preview(end,pane._area,pane)]
		_pane_previews[pane.projection]=cached
	if cached[1]!=null:node.draw_mesh(cached[1],null,Transform2D.IDENTITY,Color(0.55,0.86,1.0,0.35))

func _make_preview(end: Vector2i, bounds: Rect2i,surface=null) -> ArrayMesh:
	if surface==null:surface=editor
	var plan := _height_plan(end, bounds)
	var step: int = editor.tools[1].snap_step
	var vertices := PackedVector2Array()
	var indices := PackedInt32Array()
	for cell: Vector2i in plan:
		if editor.mask_enabled and editor.is_masked(cell):
			continue
		if HeightShapes.snap(plan[cell], step) == editor.map.h_at(cell):
			continue
		var hs: PackedFloat32Array = surface.corners(cell)
		var first := vertices.size()
		vertices.append(surface.to_screen(cell.x, cell.y, hs[0]))
		vertices.append(surface.to_screen(cell.x + 1, cell.y, hs[1]))
		vertices.append(surface.to_screen(cell.x + 1, cell.y + 1, hs[2]))
		vertices.append(surface.to_screen(cell.x, cell.y + 1, hs[3]))
		indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
	if vertices.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
