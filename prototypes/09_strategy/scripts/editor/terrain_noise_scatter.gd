# 選んだ地形を連続したノイズの山にだけ置く。下見は元レイヤーから毎回作り、
# 確定では表示済みの地形をそのまま履歴に登録する。
extends ConfirmationDialog

const TITLE := "ノイズで地形を散らす"

var ed
var terrain: String
var original: Array[Dictionary]
var index: int
var region: Rect2i
var seed_input: SpinBox
var scale_input: SpinBox
var threshold_input: SpinBox
var field := PackedFloat32Array()
var field_key := Vector2i(-1, -1)
var queued := false
var changed_cells := 0
var finished := false


static func open(editor) -> void:
	if editor.doc_i < 0 or editor.mode != "terrain" or editor.layer_stack.locked(editor): return
	var stack = editor.layer_stack
	if stack.layers.is_empty(): return
	if not stack.groups.group_id(stack.layers[stack.selected]).is_empty() or not stack.groups.editing.is_empty():
		editor._message("地形を塗るレイヤーの中身を選んでください")
		return
	var id: String = editor._height_ui.palette.selected
	if id.is_empty():
		editor._message("パレットで塗る地形を選んでください")
		return
	if editor.has_node("TerrainNoiseScatter"): return
	var dialog = load("res://scripts/editor/terrain_noise_scatter.gd").new()
	dialog.name = "TerrainNoiseScatter"
	editor.add_child(dialog)
	dialog.setup(editor, id)


func setup(editor, id: String) -> void:
	ed = editor
	terrain = id
	var stack = ed.layer_stack
	stack.sync_background()
	original = stack.layers.duplicate()
	index = stack.selected
	region = stack.area(original[index]).intersection(Rect2i(0, 0, ed.map.width, ed.map.height))
	if ed.selection_mask.active: region = region.intersection(ed.selection_mask.bounds())
	title = TITLE
	exclusive = true
	ok_button_text = "適用"
	cancel_button_text = "キャンセル"
	var panel := VBoxContainer.new()
	add_child(panel)
	panel.add_child(ed.make_label("塗る地形　" + str(ed.data.terrains[id].get("name", id))))
	threshold_input = control(panel, "しきい値（%）", 0, 100, 55)
	scale_input = control(panel, "模様の大きさ（マス）", 1, 256, 16)
	seed_input = control(panel, "種", 0, 2147483647, 1)
	panel.add_child(ed.make_note("しきい値を上げると、塗る場所が減ります。"))
	confirmed.connect(finish.bind(true))
	canceled.connect(finish.bind(false))
	close_requested.connect(finish.bind(false))
	var parent := ed.get_window() as Window
	var origin := Vector2i.ZERO if parent.gui_embed_subwindows else parent.position
	popup(Rect2i(origin + Vector2i(12, maxi(40, parent.size.y / 3)), Vector2i(320, 230)))
	refresh()


func control(panel: Container, label_text: String, low: int, high: int, initial: int) -> SpinBox:
	var row := HBoxContainer.new()
	panel.add_child(row)
	row.add_child(ed.make_label(label_text))
	var input: SpinBox = ed._spin(low, high, initial)
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(input)
	input.value_changed.connect(schedule)
	return input


func schedule(_value: float) -> void:
	if queued: return
	queued = true
	refresh.call_deferred()


func refresh() -> void:
	if finished: return
	queued = false
	var previous_count := changed_cells
	changed_cells = 0
	if region.has_area():
		var key := Vector2i(int(seed_input.value), int(scale_input.value))
		if key != field_key:
			field = ed.layer_stack.compositor().noise_field(region, {"seed": key.x, "scale": key.y})
			field_key = key
		var layer := original[index]
		var tiles: Array[String] = layer.terrain.duplicate()
		var threshold := threshold_input.value / 100.0
		for y in region.size.y:
			for x in region.size.x:
				if field[y * region.size.x + x] <= threshold: continue
				var p := region.position + Vector2i(x, y)
				if ed.map.is_void(p) or (ed.mask_enabled and ed.is_masked(p)) or ed.selection_weight(p) < 0.5: continue
				var local: Vector2i = p - layer.offset
				var i: int = local.y * layer.size.x + local.x
				if tiles[i] == terrain: continue
				tiles[i] = terrain
				changed_cells += 1
		if changed_cells > 0:
			var next := original.duplicate()
			next[index] = layer.duplicate()
			next[index].terrain = tiles
			next[index].has_terrain = true
			ed.layer_stack._structure(ed, next, index, region)
	if changed_cells == 0 and previous_count > 0:
		ed.layer_stack._structure(ed, original, index, region)


func finish(apply: bool) -> void:
	if finished: return
	if apply and queued: refresh()
	finished = true
	if changed_cells > 0:
		if apply:
			ed.layer_stack.record_preview(ed, original, index, region, true, TITLE)
		else:
			ed.layer_stack._structure(ed, original, index, region)
	queue_free()
