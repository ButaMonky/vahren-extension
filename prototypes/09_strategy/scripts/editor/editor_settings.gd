# エディターの道具箱の表示設定。編集する地図とは別に保存する。
# 試験では storage_path を一時ファイルに変えてから窓を開く。
extends AcceptDialog

const Terms := preload("editor_terms.gd")

signal grouping_changed
signal term_style_changed
var storage_path := "user://editor_settings.json"
const THUMB_SIZES := [48,64,96,128]
signal thumb_changed
var thumb_size := 64
var thumb_picker := OptionButton.new()
var autosave_enabled:=true
var autosave_minutes:=3
var autosave_keep:=5
var history_mb:=512
signal precision_requested
var precision_settings:Dictionary={}
var tool_cursors:=true
var grouped := true
var paint_details := false
var terrain_height_shading := false
const SURFACES := ["effective", "ground", "cover"]
var top_surface := "effective"
var left_panel := "normal"
var right_panel := "normal"
var palette_heights := {}  # パレットごとに見せる段の数（"terrain"・"object"）。#746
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
			precision_settings=prefs.get("precision",{})
			tool_cursors=bool(prefs.get("tool_cursors",true))
			autosave_enabled=bool(prefs.get("autosave_enabled",true))
			autosave_minutes=clampi(int(prefs.get("autosave_minutes",3)),1,120)
			autosave_keep=clampi(int(prefs.get("autosave_keep",5)),1,50)
			history_mb=clampi(int(prefs.get("history_mb",512)),1,4096)
			if prefs.get("thumb_size",64) in THUMB_SIZES: thumb_size=int(prefs.get("thumb_size",64))
			if prefs.get("grouped") is bool: grouped = prefs.grouped
			if prefs.get("paint_details") is bool: paint_details = prefs.paint_details
			if prefs.get("top_surface") in SURFACES: top_surface = prefs.top_surface
			if prefs.get("terrain_height_shading") is bool: terrain_height_shading = prefs.terrain_height_shading
			if prefs.get("left_panel") in ["normal","slim","hidden"]: left_panel = prefs.left_panel
			if prefs.get("right_panel") in ["normal","slim","hidden"]: right_panel = prefs.right_panel
			if prefs.get("palette_heights") is Dictionary:
				for key in prefs.palette_heights:
					if key is String and (prefs.palette_heights[key] is float or prefs.palette_heights[key] is int):
						palette_heights[key] = clampi(int(prefs.palette_heights[key]), 1, 20)
			if not prefs.has("right_panel_v2"):
				if right_panel=="slim":right_panel="normal"
				_save()
	_picker.select(0 if grouped else 1)
	_picker.item_selected.connect(_choose)
	var thumb_label:=Label.new()
	thumb_label.text="レイヤーの絵"
	row.add_child(thumb_label)
	row.add_child(thumb_picker)
	for px in THUMB_SIZES: thumb_picker.add_item("%d px"%px)
	thumb_picker.select(THUMB_SIZES.find(thumb_size))
	thumb_picker.item_selected.connect(func(i): set_thumb_size(THUMB_SIZES[i]))
	var layout:=VBoxContainer.new()
	var precise:=Button.new();precise.text="精密操作とマス目…";layout.add_child(precise);precise.pressed.connect(func():hide();precision_requested.emit())
	var cursors:=CheckBox.new();cursors.text="マウスの形を道具ごとに変える";cursors.button_pressed=tool_cursors
	layout.add_child(cursors);cursors.toggled.connect(func(on):tool_cursors=on;_save())
	remove_child(row);add_child(layout);layout.add_child(row)
	var surface_row := HBoxContainer.new()
	layout.add_child(surface_row)
	var surface_label := Label.new()
	surface_label.text = "真上に表示する地形"
	surface_row.add_child(surface_label)
	var surface_pick := OptionButton.new()
	surface_pick.name = "TopTerrainSurface"
	for caption in ["ゲームで使う地形", "地面だけ", "覆いだけ"]: surface_pick.add_item(caption)
	surface_pick.select(SURFACES.find(top_surface))
	surface_pick.item_selected.connect(func(i): top_surface = SURFACES[i]; _save())
	surface_row.add_child(surface_pick)
	var terms_row := HBoxContainer.new()
	layout.add_child(terms_row)
	var terms_label := Label.new()
	terms_label.text = "画面の言葉"
	terms_row.add_child(terms_label)
	var terms_pick := OptionButton.new()
	terms_pick.name = &"EditorTermStyle"
	terms_row.add_child(terms_pick)
	var styles := Terms.styles()
	var style_ids := styles.keys()
	for id: String in style_ids:
		terms_pick.add_item(styles[id])
	terms_pick.select(style_ids.find(Terms.style()))
	terms_pick.item_selected.connect(func(index: int):
		Terms.set_style(style_ids[index], storage_path)
		term_style_changed.emit()
		get_tree().call_group("cutscene_terms", "_refresh_term_style"))
	var enabled:=CheckButton.new()
	enabled.text="自動保存"
	enabled.button_pressed=autosave_enabled
	layout.add_child(enabled)
	enabled.toggled.connect(func(v): autosave_enabled=v; _save())
	for pair in [["自動保存の間隔（分）","autosave_minutes",120],["地図ごとに残す数","autosave_keep",50],["履歴の上限（MB）","history_mb",4096]]:
		var line:=HBoxContainer.new();layout.add_child(line)
		var caption:=Label.new();caption.text=pair[0];line.add_child(caption)
		var spin:=preload("number_slider.gd").new();spin.min_value=1;spin.max_value=pair[2];spin.value=get(pair[1]);line.add_child(spin)
		spin.value_changed.connect(func(v):set(pair[1],int(v));_save())

func set_thumb_size(px: int) -> void:
	if not px in THUMB_SIZES: return
	thumb_size=px
	thumb_picker.select(THUMB_SIZES.find(px))
	_save()
	thumb_changed.emit()


# 選択した表示方法を次回の起動に引き継ぐ。
func _choose(index: int) -> void:
	grouped = index == 0
	_save()
	grouping_changed.emit()


func set_paint_details(expanded: bool) -> void:
	paint_details = expanded
	_save()


# 地図データとは別に、地形色に高さの陰影を重ねる好みを保存する。
func set_terrain_height_shading(enabled: bool) -> void:
	terrain_height_shading = enabled
	_save()


func set_panel_state(side: String, value: String) -> void:
	if side == "left": left_panel = value
	else: right_panel = value
	_save()


# パレットの高さ（見せる段の数）を覚える。
func set_palette_rows(key: String, rows: int) -> void:
	if palette_heights.get(key, -1) == rows: return
	palette_heights[key] = rows
	_save()


func _save() -> void:
	var file := FileAccess.open(storage_path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify({"precision":precision_settings,"tool_cursors":tool_cursors,"autosave_enabled":autosave_enabled,"autosave_minutes":autosave_minutes,"autosave_keep":autosave_keep,"history_mb":history_mb,"thumb_size":thumb_size,"grouped": grouped, "paint_details": paint_details, "top_surface": top_surface, "terrain_height_shading": terrain_height_shading, "left_panel": left_panel, "right_panel_v2":true,"right_panel": right_panel, "term_style": Terms.style(), "palette_heights": palette_heights}))
