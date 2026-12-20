# 地形の描画道具に共通する「まばら」「塗る先」と道具固有の設定を表示する。
# 地形が何割ずつ混ざるかは高さのグラデーションと同じ見本・曲線で指定する。
extends RefCounted

const RangeOptions := preload("selection_range_options.gd")
const GradientMaps := preload("gradient_maps.gd")
const CurveEditor := preload("curve_editor.gd")
const RepeatCurve := preload("repeat_curve.gd")
const TOOLS := ["brush", "pencil", "airbrush", "fill", "gradient", "eraser", "stamp"]
const TARGETS := ["all", "unset", "only", "except"]
const FILLS := ["selection", "similar"]
const SHAPES := ["linear", "bilinear", "radial", "square"]


# 描く道具を切り替えても、割合や対象地形は同じ設定を使う。
static func build(ed, wb, box: VBoxContainer, config: Dictionary, changed: Callable) -> void:
	var kind: OptionButton = wb._choice(["ブラシ", "鉛筆", "エアブラシ", "塗りつぶし", "グラデーション", "消しゴム", "スタンプ"])
	kind.name = "TerrainPaintKind"
	kind.select(maxi(0, TOOLS.find(config.get("tool", "brush"))))
	wb._row(box, "描く道具", kind)
	var scatter: SpinBox = wb._number(config.get("scatter", 100), 0, 100, "%")
	scatter.name = "TerrainScatter"
	scatter.value_changed.connect(func(value: float): _set_option(roundi(value), "scatter", config, changed))
	wb._row(box, "まばら", scatter)
	var seed_field: SpinBox = wb._number(config.get("seed", 1), 0, 2147483647)
	seed_field.name = "TerrainSeed"
	seed_field.value_changed.connect(func(value: float): _set_option(roundi(value), "seed", config, changed))
	wb._row(box, "種", seed_field)
	var dice: Button = ed._button("さいころ", func(): seed_field.value = randi_range(0, 2147483647))
	dice.name = "TerrainSeedDice"
	dice.tooltip_text = "新しい種でまばらな模様を変える"
	seed_field.get_parent().add_child(dice)
	var accumulate := CheckBox.new()
	accumulate.name = "TerrainAccumulate"
	accumulate.text = "重ねるたびに増やす"
	accumulate.button_pressed = config.get("accumulate", false)
	accumulate.toggled.connect(_set_option.bind("accumulate", config, changed))
	box.add_child(accumulate)
	# #811：水などの液体を塗るとき、塗った所をまわりより少し低くして岸を作る。
	var dig := CheckBox.new()
	dig.name = "TerrainDigWater"
	dig.text = "水を塗ると少し掘る（岸を作る）"
	dig.tooltip_text = "水・浅瀬・マグマ・毒沼などを塗ると、一筆で塗った所を同じ水面にそろえ、まわりより「掘る深さ」だけ低くします。\nすでに水だった所はその水面に合わせます。"
	dig.button_pressed = config.get("dig_water", true)
	dig.toggled.connect(_set_option.bind("dig_water", config, changed))
	box.add_child(dig)
	var depth: SpinBox = wb._number(config.get("dig_depth", 2), 1, 64)
	depth.name = "TerrainDigDepth"
	depth.value_changed.connect(func(value: float): _set_option(roundi(value), "dig_depth", config, changed))
	wb._row(box, "掘る深さ", depth)
	var target: OptionButton = wb._choice(["すべて", "未設定の所だけ", "この地形の上だけ", "この地形以外"])
	target.name = "TerrainTarget"
	target.select(maxi(0, TARGETS.find(config.get("target", "all"))))
	wb._row(box, "モード", target)
	var restricted := VBoxContainer.new()
	box.add_child(restricted)
	RangeOptions._terrain_menu(ed, wb, restricted, "対象の地形", "TerrainTargetIds", "ids", config, changed)
	restricted.visible = target.selected >= 2
	target.item_selected.connect(func(index: int):
		restricted.visible = index >= 2
		_set_option(TARGETS[index], "target", config, changed))
	var details := VBoxContainer.new()
	box.add_child(details)
	_draw_details(ed, wb, details, config, changed)
	var stroke: Button = ed._button("選んだパスをなぞる", ed.path_tool.use_path.bind("なぞって描く"))
	stroke.name = "TerrainStrokePath"
	box.add_child(stroke)
	kind.item_selected.connect(func(index: int):
		config.tool = TOOLS[index]
		_draw_details(ed, wb, details, config, changed)
		changed.call())


# 変更前に作った設定欄を取り除き、使う道具の項目だけ表示する。
static func _draw_details(ed, wb, box: VBoxContainer, config: Dictionary, changed: Callable) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
	match config.get("tool", "brush"):
		"gradient": _gradient(wb, box, config, changed)
		"fill": _fill(ed, wb, box, config, changed)
		"stamp": box.add_child(ed.make_note("Ctrl＋クリックで地形とコピー元を拾い、描きたい場所をドラッグします。"))
		"airbrush": box.add_child(ed.make_note("押し続けると、塗られるマスが少しずつ増えます。"))


# 同じ辞書を描画処理へ渡し、操作直後から新しい値を使えるようにする。
static func _set_option(value, key: String, config: Dictionary, changed: Callable) -> void:
	config[key] = value
	changed.call()


# 高さ側の40種の見本と点を動かせる曲線を、地形の混ざり具合に使う。
static func _gradient(wb, box: VBoxContainer, config: Dictionary, changed: Callable) -> void:
	var row:=HBoxContainer.new()
	var end:=GradientEnd.new()
	row.add_child(end)
	end.setup(wb)
	var swap:=Button.new()
	swap.name="TerrainGradientSwap"
	swap.text="⇄"
	swap.tooltip_text="始まりと終わりの地形を入れ替える"
	swap.pressed.connect(wb.palette.swap_gradient)
	row.add_child(swap)
	wb._row(box,"終わりの地形",row)
	var shape: OptionButton = wb._choice(["直線", "両方向", "円", "四角"])
	shape.name = "TerrainGradientShape"
	shape.select(maxi(0, SHAPES.find(config.get("gradient_shape", "linear"))))
	shape.item_selected.connect(func(index: int): _set_option(SHAPES[index], "gradient_shape", config, changed))
	wb._row(box, "形", shape)
	var picker := OptionButton.new()
	picker.name = "TerrainGradientMap"
	picker.fit_to_longest_item = false
	picker.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	picker.add_item("選んだ地形 → 終わりの地形")
	for i in GradientMaps.MAPS.size():
		var values := GradientMaps.height_bytes(GradientMaps.table(i + 1))
		picker.add_icon_item(GradientMaps.strip(values), GradientMaps.MAPS[i][0])
	picker.get_popup().max_size.y = 520
	picker.select(clampi(int(config.get("gradient_map", 0)), 0, picker.item_count - 1))
	picker.item_selected.connect(_set_option.bind("gradient_map", config, changed))
	wb._row(box, "高さマップ", picker)
	var curve_mode: OptionButton = wb._choice(["直線", "曲線"])
	curve_mode.name = "TerrainGradientCurveMode"
	curve_mode.select(int(config.get("gradient_curved", false)))
	wb._row(box, "変わり方", curve_mode)
	if not config.get("gradient_curve"): config.gradient_curve = RepeatCurve.new()
	var curve_box := CurveEditor.new()
	curve_box.name = "TerrainGradientCurve"
	curve_box.show_point_cursor = true
	curve_box.curve = config.gradient_curve
	curve_box.visible = curve_mode.selected == 1
	curve_box.changed.connect(changed)
	box.add_child(curve_box)
	curve_mode.item_selected.connect(func(index: int):
		curve_box.visible = index == 1
		_set_option(index == 1, "gradient_curved", config, changed))


# 「似た所」ではファジー選択と同じ比較条件を開き、塗るための範囲を下見する。
static func _fill(ed, wb, box: VBoxContainer, config: Dictionary, changed: Callable) -> void:
	var fill: OptionButton = wb._choice(["選択範囲の中を全部", "似た所"])
	fill.name = "TerrainFillMode"
	fill.select(maxi(0, FILLS.find(config.get("fill", "selection"))))
	wb._row(box, "塗りつぶし", fill)
	var similar := VBoxContainer.new()
	box.add_child(similar)
	similar.visibility_changed.connect(ed._overlay.queue_redraw)
	_show_comparison(ed, wb, similar, fill.selected == 1)
	fill.item_selected.connect(func(index: int):
		_show_comparison(ed, wb, similar, index == 1)
		_set_option(FILLS[index], "fill", config, changed))


# 比べ方の入力は選択道具と共有し、塗りつぶしの確定は地図上で行う。
static func _show_comparison(ed, wb, box: VBoxContainer, active: bool) -> void:
	box.visible = active
	if not active: return
	if box.get_child_count() == 0:
		ed.selection_ui.build_range_options(ed, wb, box, "fuzzy")
		box.find_child("RangeChoose", true, false).hide()
	else: ed.selection_ui.queue_range()

# 組やスポイトで選択が変わっても、現在の組の終点を表示する。
class GradientEnd extends Button:
	var workbench

	func setup(wb) -> void:
		workbench=wb
		name="TerrainGradientEnd"
		custom_minimum_size=Vector2(38,30)
		expand_icon=true
		icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
		wb.palette.changed.connect(refresh)
		pressed.connect(_choose)
		refresh()

	func refresh() -> void:
		var id:String=workbench.palette.gradient_end
		disabled=id.is_empty()
		icon=null if disabled else workbench.palette_view.tile_texture(id)
		tooltip_text="パレットに地形を追加してください" if disabled else str(workbench.editor.data.terrains.get(id,{}).get("name",id))

	func _choose() -> void:
		workbench.palette_view.choose_endpoint(self,workbench.palette.gradient_end,workbench.palette.set_gradient_end)
