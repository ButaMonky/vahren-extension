# カーブに沿った高さを、円・線分の周囲・線の向きのいずれかに描く地形の道具。
# ドラッグ中は描画だけを行い、離したときに他の道具と同じ地図の履歴へまとめて書き込む。
extends "editor_tool.gd"

const ShapeMath := preload("shape_math.gd")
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
var _radius_spin: SpinBox
var _start := UNSET
var _base := 0
var _preview_end := UNSET
var _preview_bounds := Rect2i()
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
	_choice(bar, "種類", KINDS, kind, _set_kind)
	bar.add_child(editor.make_label("半径"))
	_radius_spin = editor._spin(1, 256, radius)
	_radius_spin.editable = kind != "edge"
	_radius_spin.value_changed.connect(func(v: float) -> void: radius = int(v))
	bar.add_child(_radius_spin)
	bar.add_child(editor.make_label("高さ"))
	var height_spin: SpinBox = editor._spin(-255, 255, height)
	height_spin.value_changed.connect(func(v: float) -> void: height = int(v))
	bar.add_child(height_spin)
	_choice(bar, "混ぜ方", MODES, mode, func(value: String) -> void: mode = value)


# 選択肢の表示名と設定値を対応させる。
func _choice(bar: HBoxContainer, caption: String, names: Dictionary, current: String, select: Callable) -> void:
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


# 端からの斜面は地図いっぱいに届くため、半径の入力を休止する。
func _set_kind(value: String) -> void:
	kind = value
	_radius_spin.editable = kind != "edge"


# 詳細欄に基準の高さと操作の説明を出す。
func sections() -> Array:
	return [["下の高さ", _build_base], ["説明", _build_help]]


# 地図から採る場合と、数値で決める場合を切り替える。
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
		var plan := ShapeMath.compute(editor.map, kind, _start, end, radius, _base, height, shape, mode)
		var step: int = editor.tools[1].snap_step
		for cell in plan:
			editor.set_cell(cell, "", HeightShapes.snap(plan[cell], step), -1)
	deactivate()


# 次の一筆に古い下書きが出ないようにする。
func deactivate() -> void:
	_start = UNSET
	_preview_end = UNSET
	_preview_mesh = null


# 下の帯に、今の形と地図に加える高さを示す。
func status_text() -> String:
	var settings := "高さ %+d、混ぜ方 %s" % [height, MODES[mode]]
	if kind != "edge":
		settings = "半径 %d、%s" % [_radius_at(editor._hover), settings]
	return "%s：%s" % [KINDS[kind], settings]


# 表示内の変わるマスだけに薄い色を重ねる。終点と表示範囲が同じ間は面を再利用する。
func draw_preview(node: Node2D) -> void:
	var end: Vector2i = editor._hover
	if not _can_draw(end):
		return
	var bounds: Rect2i = editor.display._bounds(editor)
	if end != _preview_end or bounds != _preview_bounds:
		_preview_end = end
		_preview_bounds = bounds
		_preview_mesh = _make_preview(end, bounds)
	if _preview_mesh != null:
		node.draw_mesh(_preview_mesh, null, Transform2D.IDENTITY, Color(0.55, 0.86, 1.0, 0.35))


# 確定と同じ高さ・刻み・守りを使い、地面に沿う四角をまとめて一枚の下書きにする。
func _make_preview(end: Vector2i, bounds: Rect2i) -> ArrayMesh:
	var plan := ShapeMath.compute(editor.map, kind, _start, end, _radius_at(end), _base, height, shape, mode, bounds)
	var step: int = editor.tools[1].snap_step
	var vertices := PackedVector2Array()
	var indices := PackedInt32Array()
	for cell: Vector2i in plan:
		if editor.mask_enabled and editor.is_masked(cell):
			continue
		if HeightShapes.snap(plan[cell], step) == editor.map.h_at(cell):
			continue
		var hs: PackedFloat32Array = editor.corners(cell)
		var first := vertices.size()
		vertices.append(editor.to_screen(cell.x, cell.y, hs[0]))
		vertices.append(editor.to_screen(cell.x + 1, cell.y, hs[1]))
		vertices.append(editor.to_screen(cell.x + 1, cell.y + 1, hs[2]))
		vertices.append(editor.to_screen(cell.x, cell.y + 1, hs[3]))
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
