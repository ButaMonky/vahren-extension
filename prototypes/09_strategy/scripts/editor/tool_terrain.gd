# 地形を塗る道具
extends "res://scripts/editor/shape_tool.gd"

var current := "grass"
var _buttons := {}
var _categories: OptionButton
var _grid: GridContainer
const ORIGINAL := "従来の地形"


func _init() -> void:
	field = "terrain"
	title = "地形を塗る"
	hint = "[左ドラッグ] 塗る　[右クリック] その場所の地形を拾う"
	key = KEY_T


func build_options(box: VBoxContainer) -> void:
	super(box)
	_buttons.clear()
	box.add_child(editor._button("選択地形のスクリプト…", _edit_script))
	box.add_child(editor.make_label("塗る地形"))
	_categories = OptionButton.new()
	box.add_child(_categories)
	for id in editor.terrain_ids():
		var category := _category_of(id)
		if _category_index(category) == -1:
			_categories.add_item(category)
	_categories.select(_category_index(_category_of(current)))
	_categories.item_selected.connect(_show_category)
	_grid = GridContainer.new()
	box.add_child(_grid)
	_show_category(_categories.selected)


# 地形定義からパレットの分類を引く。
func _category_of(id: String) -> String:
	return String(editor.data.terrains.get(id, {}).get("category", ORIGINAL))


func _category_index(category: String) -> int:
	for i in _categories.item_count:
		if _categories.get_item_text(i) == category:
			return i
	return -1


# 選んだ分類の地形を実際のチップで表示する。
func _show_category(index: int) -> void:
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	_buttons.clear()
	_grid.columns = 2 if _categories.get_item_text(index) == ORIGINAL else 1
	var group := ButtonGroup.new()
	for id in editor.terrain_ids():
		if _category_of(id) != _categories.get_item_text(index):
			continue
		var def: Dictionary = editor.data.terrains[id]
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.text = String(def.get("name", id))
		b.icon = ImageTexture.create_from_image(editor.tileset.layer_tiles[editor.tileset.layer_of(id)][15])
		b.tooltip_text = b.text
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(118 if _grid.columns == 2 else 240, 30)
		b.button_pressed = id == current
		b.pressed.connect(func() -> void: current = id)
		_grid.add_child(b)
		_buttons[id] = b


# 選択した地形の台本を下書きし、検査を通ったときだけ履歴に加える。
func _edit_script() -> void:
	var id := current
	var program := preload("res://scripts/terrain_program.gd")
	var dialog := ConfirmationDialog.new()
	dialog.title = "%s の地形スクリプト" % editor.data.terrains[id].name
	dialog.dialog_hide_on_ok = false
	dialog.ok_button_text = "適用"
	dialog.cancel_button_text = "取り消す"
	var box := VBoxContainer.new()
	dialog.add_child(box)
	box.add_child(editor.make_note("この地図の同じ地形すべてに適用。地図切替からの経過秒で周期を数え、地上の兵が対象です。# から行末はコメント。空欄で解除します。"))
	var code := CodeEdit.new()
	code.custom_minimum_size = Vector2(480, 155)
	code.gutters_draw_line_numbers = true
	code.text = editor.map.terrain_scripts.get(id, "")
	var row := HBoxContainer.new()
	box.add_child(row)
	for example in [["毒の蓄積例", program.POISON_EXAMPLE], ["火ダメージ例", program.FIRE_EXAMPLE]]:
		row.add_child(editor._button(example[0], func():
			code.text = (code.text.strip_edges() + "\n" + example[1]).strip_edges()))
	box.add_child(code)
	var result: Label = editor.make_note("")
	box.add_child(result)
	row.add_child(editor._button("歩兵で5秒試す", func():
		var parsed := program.parse(code.text)
		if not parsed.error.is_empty():
			result.text = parsed.error
		else:
			result.text = _try_script(id, code.text)))
	dialog.confirmed.connect(func():
		var parsed := program.parse(code.text)
		if not parsed.error.is_empty():
			result.text = parsed.error
			return
		var source := code.text.strip_edges()
		if source != editor.map.terrain_scripts.get(id, ""):
			editor.begin_meta_edit()
			if source.is_empty():
				editor.map.terrain_scripts.erase(id)
			else:
				editor.map.terrain_scripts[id] = source
			editor.map.refresh_terrain_scripts()
			editor.display.clear()
			editor.end_meta_edit()
		dialog.hide())
	dialog.visibility_changed.connect(func():
		if not dialog.visible: dialog.queue_free())
	editor._ui.add_child(dialog)
	dialog.popup_centered()
	code.grab_focus()


# 未確定の台本を小さな独立した戦場で試し、実際のHPと蓄積量を表示する。
func _try_script(id: String, source: String) -> String:
	var data: Dictionary = editor.BattleMap.blank_dict(12, 12)
	data.terrain_palette.g = id
	data.terrain_scripts = {id: source}
	var field_map = editor.BattleMap.new()
	field_map.setup(data, editor.data.terrains, editor.data.rules, editor.data.objects)
	var sim = editor.BattleSim.new()
	var squads := []
	for side in 2:
		squads.append({"team": side, "leader": "soldier", "x": 2 + side * 7, "y": 2 + side * 7, "facing": [1, 0], "hold": true, "troops": []})
	sim.setup(field_map, {"squads": squads}, editor.data.units, editor.data.rules, 1)
	for side in 2:
		sim.set_auto(side, false)
	for tick in 5 * sim.rate():
		if sim.winner != -1: break
		sim.step()
	var message := "地上の歩兵　%.1f 秒後：HP %.0f → %.0f、毒 %d" % [sim.tick * sim.dt, sim.max_hp[0], maxf(0, sim.hp[0]), sim.terrain_program.poison[0]]
	return message


func apply(cells: Array[Vector2i]) -> void:
	for c in cells:
		editor.set_cell(c, current, -1, -1)


func pick(c: Vector2i) -> void:
	current = editor.map.terrain[editor.map.idx(c)]
	if not _buttons.has(current):
		var index := _category_index(_category_of(current))
		_categories.select(index)
		_show_category(index)
	if _buttons.has(current):
		_buttons[current].button_pressed = true
