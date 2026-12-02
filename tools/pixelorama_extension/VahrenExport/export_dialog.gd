# 「迫真戦記へ書き出す」の窓。設定を作品に残し、書き出す
extends ConfirmationDialog

const Exporter := preload("res://src/Extensions/VahrenExport/exporter.gd")

var api
var _root := LineEdit.new()
var _world := LineEdit.new()
var _id := LineEdit.new()
var _name := LineEdit.new()
var _foot_x := SpinBox.new()
var _foot_y := SpinBox.new()
var _tags := CheckBox.new()
var _browse := FileDialog.new()


func _ready() -> void:
	title = "迫真戦記の素材ライブラリへ書き出す"
	ok_button_text = "書き出す"
	min_size = Vector2i(520, 0)
	var box := VBoxContainer.new()
	add_child(box)
	var rootrow := HBoxContainer.new()
	_root.placeholder_text = "例：…/vahren-extension/prototypes/09_strategy/library"
	_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rootrow.add_child(_root)
	var b := Button.new()
	b.text = "選ぶ…"
	b.pressed.connect(func(): _browse.popup_centered_ratio(0.6))
	rootrow.add_child(b)
	_row(box, "素材ライブラリ", rootrow)
	_row(box, "世界", _world)
	_row(box, "ID（英小文字・数字・_）", _id)
	_row(box, "名前", _name)
	var foot := HBoxContainer.new()
	for sp in [_foot_x, _foot_y]:
		sp.min_value = -4096
		sp.max_value = 4096
		sp.value_changed.connect(func(_v): _store())
		foot.add_child(sp)
	_row(box, "足元の点（x, y）", foot)
	_tags.text = "タグを区切り（待機・攻撃など）として書く"
	box.add_child(_tags)
	var note := Label.new()
	note.text = "足元の点は、表示メニューの「ひし形の格子と足元の点」で確かめられます。"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(note)
	_browse.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	_browse.access = FileDialog.ACCESS_FILESYSTEM
	_browse.dir_selected.connect(func(d): _root.text = d)
	add_child(_browse)
	confirmed.connect(_export)
	visibility_changed.connect(func(): api.dialog.dialog_open(visible))


func _row(box: VBoxContainer, caption: String, field: Control) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = caption
	l.custom_minimum_size = Vector2(170, 0)
	row.add_child(l)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(field)
	box.add_child(row)


# メニューから開かれたとき
func menu_item_clicked() -> void:
	var project = api.project.current_project
	var s: Dictionary = Exporter.settings(project)
	_root.text = String(s.root)
	_world.text = String(s.world)
	_id.text = String(s.id)
	_name.text = String(s.name)
	_foot_x.value = float(s.foot[0])
	_foot_y.value = float(s.foot[1])
	_tags.button_pressed = bool(s.tags)
	popup_centered()


func _collect() -> Dictionary:
	return {"root": _root.text.strip_edges(), "world": _world.text.strip_edges(), "id": _id.text.strip_edges(),
		"name": _name.text.strip_edges(), "foot": [int(_foot_x.value), int(_foot_y.value)], "tags": _tags.button_pressed}


func _store() -> void:
	if api != null and api.project.current_project != null and visible:
		Exporter.save_settings(api.project.current_project, _collect())


func _export() -> void:
	var project = api.project.current_project
	var s := _collect()
	Exporter.save_settings(project, s)
	var r: Dictionary = Exporter.export_project(project, s)
	api.dialog.show_error(String(r.message))
