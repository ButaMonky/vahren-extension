# 時間制御のリスト。作品には選択した曲線の値だけが入る。
extends MenuButton

const Settings := preload("cutscene_curve_menu_settings.gd")
var settings: Settings

const FILE := "user://cutscene_curve_presets.cfg"
# 開始の速度は始点から、終了の速度は終点からの差分。
const BUILTIN := {
	"等速移動": [0.0, 0.0, 1.0, 1.0],
	"加速移動": [0.5, 0.0, 1.0, 1.0],
	"減速移動": [0.0, 0.0, 0.5, 1.0],
	"加減速移動": [0.5, 0.0, 0.5, 1.0],
}

var panel: Variant
var file := FILE
var custom := {}
var dialog: ConfirmationDialog
var field: LineEdit
var warning: Label
var _target := []
var _snapshot := {}


func _init() -> void:
	name = &"StoryCurvePresets"
	custom_minimum_size = Vector2(23, 23)
	flat = true
	accessibility_name = "時間制御のプリセット"
	tooltip_text = accessibility_name
	about_to_popup.connect(_list)
	get_popup().index_pressed.connect(_choose)


func _draw() -> void:
	var ink := Color("868686") if disabled else Color.WHITE
	var center := size * 0.5
	for i in [-5, 0, 5]:
		draw_circle(center + Vector2(-6, i), 1.6, ink, true, -1, true)
		draw_line(center + Vector2(-2, i), center + Vector2(8, i), ink, 1.5, true)


func bind_target() -> void:
	get_popup().hide()
	_target.clear()
	if is_instance_valid(dialog):
		dialog.hide()
	disabled = _identity().is_empty()
	queue_redraw()


func _identity() -> Array:
	if not is_instance_valid(panel.source):
		return []
	var board: Variant = panel.board
	var track: Dictionary = board._current()
	if track.is_empty() or track.get("locked", false):
		return []
	var keys: Array = track.get("keys", {}).get(board.channel, [])
	var i: int = board.selected_key
	if i < 0 or i + 1 >= keys.size() or keys[i].size() < 3 or keys[i][2] not in ["curve", "in", "out", "inout"]:
		return []
	return [panel.source.get_instance_id(), track.id, board.channel, i, keys[i][0], keys[i + 1][0]]


func _read() -> bool:
	custom.clear()
	var config := ConfigFile.new()
	if not FileAccess.file_exists(file):
		return true
	if config.load(file) != OK:
		return false
	var saved: Variant = config.get_value("time", "presets", null)
	if not saved is Dictionary:
		return false
	for label in saved:
		var preset: Variant = saved[label]
		if not preset is Dictionary or preset.get("kind") not in ["curve", "in", "out", "inout"]:
			continue
		var data: Variant = preset.get("handles")
		if label is String and not label.is_empty() and not BUILTIN.has(label) and data is Array and data.size() == 4:
			if data.all(func(n: Variant): return (n is float or n is int) and n >= 0 and n <= 1):
				custom[label] = preset
	return custom.size() == saved.size()


func _list() -> void:
	var menu := get_popup()
	menu.clear(true)
	_target = _identity()
	if _target.is_empty():
		return
	_read()
	_snapshot = {"kind": panel.graph._kind, "handles": panel.graph._handles.duplicate()}
	var folders := {}
	var defaults := not FileAccess.file_exists(file + ".menu")
	for item in Settings.entries(file + ".menu", BUILTIN.keys() + custom.keys()):
		if not item.shown:
			continue
		var label: String = item.name
		var parent := menu
		var path := ""
		for part in item.folder.split("\\", false):
			path += "\\" + part
			if not folders.has(path):
				var child := PopupMenu.new()
				parent.add_submenu_node_item(part, child)
				child.index_pressed.connect(_choose.bind(child))
				folders[path] = child
			parent = folders[path]
		if defaults and menu.item_count == BUILTIN.size():
			menu.add_separator()
		parent.add_item(label)
		parent.set_item_metadata(parent.item_count - 1, {"kind": "curve", "handles": BUILTIN[label]} if BUILTIN.has(label) else custom[label])
	if menu.item_count:
		menu.add_separator()
	menu.add_item("プリセットを作成")


func open_settings() -> void:
	if not is_instance_valid(settings):
		settings = Settings.new()
		panel.board.add_child(settings)
	_read()
	settings.edit(file + ".menu", BUILTIN.keys() + custom.keys())


func _choose(index: int, submenu: PopupMenu = null) -> void:
	var menu := submenu if submenu else get_popup()
	if _target.is_empty() or _target != _identity() or index < 0 or index >= menu.item_count or menu.is_item_separator(index):
		return
	if not submenu and index == menu.item_count - 1:
		_create()
		return
	if menu.get_item_metadata(index) == null:
		return
	var preset: Dictionary = menu.get_item_metadata(index)
	var kind: String = preset.kind
	var handles: Array = preset.handles.duplicate() if kind == "curve" else []
	var graph: Control = panel.graph
	if graph._kind == kind and (kind != "curve" or graph._handles == handles):
		return
	graph.set_segment(kind, handles)
	graph.edit_started.emit()
	graph.changed.emit(kind, handles.duplicate())
	graph.edit_finished.emit()


func _create() -> void:
	if not is_instance_valid(dialog):
		dialog = ConfirmationDialog.new()
		dialog.title = "時間制御のプリセットを作成"
		dialog.dialog_hide_on_ok = false
		dialog.ok_button_text = "作成"
		dialog.cancel_button_text = "キャンセル"
		add_child(dialog)
		var column := VBoxContainer.new()
		dialog.add_child(column)
		field = LineEdit.new()
		field.placeholder_text = "プリセット名"
		column.add_child(field)
		warning = Label.new()
		warning.add_theme_color_override("font_color", Color("ffad91"))
		column.add_child(warning)
		field.text_submitted.connect(func(_value: String): _save())
		dialog.confirmed.connect(_save)
	field.clear()
	warning.text = ""
	dialog.popup_centered(Vector2i(340, 126))
	field.grab_focus()


func _save() -> void:
	if not dialog.visible or _target.is_empty() or _target != _identity():
		return
	var label := field.text.strip_edges()
	if not _read():
		warning.text = "既存のプリセットを読み込めません。"
		return
	if label.is_empty() or BUILTIN.has(label) or custom.has(label):
		warning.text = "未使用のプリセット名を入力してください。"
		return
	custom[label] = _snapshot.duplicate()
	var config := ConfigFile.new()
	config.set_value("time", "presets", custom)
	var temp := file + ".tmp"
	if config.save(temp) != OK or DirAccess.rename_absolute(ProjectSettings.globalize_path(temp), ProjectSettings.globalize_path(file)) != OK:
		warning.text = "保存できませんでした。"
		return
	dialog.hide()
