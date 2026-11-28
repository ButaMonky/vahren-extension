# エディターの道具箱の表示設定。編集する地図とは別に保存する。
# 試験では storage_path を一時ファイルに変えてから窓を開く。
extends AcceptDialog

signal grouping_changed
var storage_path := "user://editor_settings.json"
var grouped := true
var paint_details := false
var left_panel := "normal"
var right_panel := "slim"
var _picker: OptionButton


# 保存していた表示方法を読み、窓の選択と道具箱の初期状態をそろえる。
func _ready() -> void:
	name = "EditorSettings"
	title = "エディターの設定"
	var row := HBoxContainer.new()
	add_child(row)
	var label := Label.new()
	label.text = "道具のアイコンの表示"
	row.add_child(label)
	_picker = OptionButton.new()
	_picker.name = "ToolIconDisplay"
	_picker.add_item("グループごと")
	_picker.add_item("全部表示")
	row.add_child(_picker)
	if FileAccess.file_exists(storage_path):
		var prefs = JSON.parse_string(FileAccess.get_file_as_string(storage_path))
		if prefs is Dictionary:
			if prefs.get("grouped") is bool: grouped = prefs.grouped
			if prefs.get("paint_details") is bool: paint_details = prefs.paint_details
			if prefs.get("left_panel") in ["normal","slim","hidden"]: left_panel = prefs.left_panel
			if prefs.get("right_panel") in ["normal","slim","hidden"]: right_panel = prefs.right_panel
	_picker.select(0 if grouped else 1)
	_picker.item_selected.connect(_choose)


# 選択した表示方法を次回の起動に引き継ぐ。
func _choose(index: int) -> void:
	grouped = index == 0
	_save()
	grouping_changed.emit()


func set_paint_details(expanded: bool) -> void:
	paint_details = expanded
	_save()


func set_panel_state(side: String, value: String) -> void:
	if side == "left": left_panel = value
	else: right_panel = value
	_save()


func _save() -> void:
	var file := FileAccess.open(storage_path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify({"grouped": grouped, "paint_details": paint_details, "left_panel": left_panel, "right_panel": right_panel}))
