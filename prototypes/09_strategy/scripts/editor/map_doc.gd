# 地図タブ一枚分の編集状態。地図はメモリー上の写しで保持し、履歴は同じインスタンスを使い続ける。
# モードや道具・クリップボードなど、複数のタブで使う設定はエディター側に残す。
extends RefCounted

const SECTION_MODES := {"横の列": "row", "縦の列": "column", "線を引く": "line"}

var channels:Array=[]
var palette_group := ""
var autosave_id:=str(ResourceUID.create_id())
var quick_mask:=false
var paths: Array=[]
var guides: Array=[]
var map_snapshot: RefCounted
var map_name := ""
var path := ""
var work_path := ""
var game_path := ""
var original_game_text := ""
var original_game_digest := ""
var layer_stack
var dirty := false
var history := preload("history.gd").new()

var camera_position := Vector2.ZERO
var camera_cell := Vector2.ZERO
var camera_view := "iso"
var camera_zoom := Vector2.ONE
var zoom_i := 0
var zoom_alignment := ""
var split_state := {}
var previous_zoom := Vector2.ZERO

var mask := PackedByteArray()
var mask_enabled := true
var selection := Rect2i()
var selection_visible := true
var weighted_selection
var section_mode := "row"
var section_locked := false
var section_row := 0
var section_col := 0
var symmetry_pivot := Vector2(-1, -1)
var line_a := Vector2i(-1, -1)
var line_b := Vector2i(-1, -1)
var picking_endpoint := false

var gimmick_docs: Array = []
var original_docs := {}
var script_index := 0
var track_index := -1
var script_time := 0.0


# タブの表示名を決める。名前のない地図だけファイル名か新規名を使う。
func title() -> String:
	var caption := map_name if not map_name.is_empty() else path.get_file()
	if caption.is_empty():
		caption = "新しい地図"
	return caption + ("＊" if dirty else "")


# 保存・改名・編集のたびに、地図の全マスを写さずタブの表示だけを更新する。
func sync_title(ed) -> void:
	map_name = ed.map.name
	path = ed.current_path
	dirty = ed.dirty


# このタブを離れる直前に呼ぶ。描画プレビューや編集中の一筆は呼び出し元で閉じておく。
func capture(ed) -> void:
	sync_title(ed)
	ed._height_ui.palette.flush_selection()
	palette_group = ed._height_ui.palette.active_group
	map_snapshot = preload("work_archive.gd").map_snapshot(ed.map)
	layer_stack = ed.layer_stack
	history = ed.history
	camera_position = ed.camera.position
	camera_cell = ed.to_map(camera_position)
	camera_view = ed.view_mode
	camera_zoom = ed.camera.zoom
	zoom_i = ed.zoom_i
	zoom_alignment = ed.zoom_alignment
	split_state = ed.split_view.snapshot()
	mask = ed.mask.duplicate()
	mask_enabled = ed.mask_enabled
	selection = ed.selection_tool().rect
	selection_visible = ed.selection_tool().selection_visible
	weighted_selection = ed.selection_mask.copy()
	var section = ed._section
	section_mode = section.line_mode
	section_locked = section.locked
	section_row = section._row
	section_col = section._col
	symmetry_pivot = ed.symmetry_center
	line_a = section.line_a
	line_b = section.line_b
	picking_endpoint = section._picking
	gimmick_docs = ed.gimmick_docs.duplicate(true)
	original_docs = ed._original_docs.duplicate(true)
	var gimmick = ed.tools[ed._tool_numbers["tool_gimmick"]]
	script_index = gimmick.doc_i
	track_index = gimmick.selected
	script_time = gimmick.time


# 地図の描画を作り直してから、その地図専用の履歴・カメラ・台本・選択を戻す。
func restore(ed) -> void:
	ed.split_view.reset()
	var grid_visible: bool = ed.view.show_grid
	ed._load_map(map_snapshot.editor_snapshot())
	ed._height_ui.palette.restore_group(palette_group)
	ed.layer_stack = layer_stack
	ed._bind_layer_panel()
	ed.view.set_grid(grid_visible)
	ed.history = history
	ed.current_path = path
	ed.dirty = dirty
	ed.gimmick_docs = gimmick_docs.duplicate(true)
	ed._original_docs = original_docs.duplicate(true)
	ed.mask = mask.duplicate()
	ed.zoom_i = zoom_i
	ed.zoom_alignment = zoom_alignment
	ed.camera.zoom = camera_zoom
	# 別タブで視点が変わった場合だけ、覚えていたマスを現在の投影で映す。
	ed.camera.position = camera_position if ed.view_mode == camera_view else ed._g(camera_cell.x, camera_cell.y)
	ed.camera.force_update_scroll()
	restore_selection(ed)
	ed.split_view.restore(split_state)


# 範囲・断面とその操作部品・台本の位置を、このタブの値に揃える。新規タブでは初期値になる。
func restore_selection(ed) -> void:
	if symmetry_pivot.x >= 0: ed.symmetry_center = symmetry_pivot
	ed.mask_enabled = mask_enabled
	ed.selection_tool().rect = selection
	ed.selection_tool().selection_visible = selection_visible
	if weighted_selection != null: ed.selection_mask = weighted_selection.copy()
	var section = ed._section
	section.line_mode = section_mode
	section.locked = section_locked
	section._row = section_row
	section._col = section_col
	section.line_a = line_a
	section.line_b = line_b
	section._picking = picking_endpoint
	for button: Button in section.find_children("*", "Button", true, false):
		if button is CheckBox and button.text == "固定":
			button.set_pressed_no_signal(section_locked)
		elif button.button_group != null and SECTION_MODES.has(button.text):
			button.set_pressed_no_signal(SECTION_MODES[button.text] == section_mode)
	section.queue_redraw()
	var gimmick = ed.tools[ed._tool_numbers["tool_gimmick"]]
	gimmick.doc_i = script_index
	gimmick.selected = track_index
	gimmick.time = script_time
	gimmick.picking = ""
