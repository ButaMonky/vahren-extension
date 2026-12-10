# 高さモードの画面試作。道具を選んで設定と見本を比較する。
# 既存の高さ編集は元の道具に渡し、これから作る操作は地図に書き込まない。
extends RefCounted

signal tool_groups_changed
signal terrain_target_changed
var terrain_target := preload("terrain_target.gd").new()
var surface_preview := preload("terrain_face_preview.gd").new()
const TargetCube := preload("paint_target_cube.gd")
var _target_row: TargetCube

const Catalog := preload("height_workbench_catalog.gd")
const ACCENT := Color("#8edcc9")
const ICON_DIR := "res://assets/editor_icons/proposals/"
var editor
const SEA_HEIGHT := 64
const PaintInput := preload("height_paint_input.gd")
var background_height := SEA_HEIGHT
var foreground_height: int:
	get:
		if editor == null: return SEA_HEIGHT + 16
		return editor.tools[editor._tool_numbers.tool_height]._flat_h
var palette := preload("terrain_palette.gd").new()
var palette_view := preload("terrain_palette_view.gd").new()
var object_palette := preload("object_palette.gd").new()
var object_palette_view := preload("object_palette_view.gd").new()
const PaintSwatches := preload("paint_swatches.gd")
var _swatches: PaintSwatches
var settings := preload("editor_settings.gd").new()
var panels := preload("slim_panels.gd").new()
const LayerPanel := preload("layer_panel.gd")
var history_panel: VBoxContainer
var layer_panel: LayerPanel
var dock_tabs: TabContainer
var _groups: Array = []
var selected_id := "brush"
var gimp_selection_active := false
var menu_bar: HBoxContainer
var grid: GridContainer
var options: VBoxContainer
var resources: VBoxContainer
var _display_title: Label
var _menu_mode := ""
var _choosing_terrain := false
var display_picker: OptionButton
var _left: VBoxContainer
var _preview: VBoxContainer
var _terrain_quick := VBoxContainer.new()
var _terrain_size := HBoxContainer.new()
var _terrain_buttons := HBoxContainer.new()
var _terrain_actions := HFlowContainer.new()
var _old_scroll: ScrollContainer
var _left_panel: PanelContainer
var _tab_back: Node2D
var _tools: Array[Button] = []
var _current: Array[String] = []
var _title: Label
var _paint := {
	"mode": "normal", "opacity": 1.0, "hardness": 1.0, "aspect": 1.0, "angle": 0.0,
	"air_incremental": true, "spacing": 10.0, "step_limit": 2.0, "incremental": false, "factor": 0.5, "smoothing": false, "smooth_strength": 0.5,
}
# #810：高さを描く道具で、水などの液体のマスの高さを変えない（既定オン）。
var protect_water := true
var gradient_curve := preload("repeat_curve.gd").new()
var gradient_curved := false
var _extra := {
	"rate": 0.8, "flow": 0.1, "fill_scope": "selection", "threshold": 4, "diagonal": false,
	"gradient_shape": "linear", "reverse": false, "repeat_mode": "none", "blur_strength": 0.5,
}
var _brush_choice := 0
var _brush_buttons: Array[Button] = []


# 普段のモードと試作のモードで、同じ編集道具と同じ折りたたみ設定を使う。
func setup(ed, layout: VBoxContainer) -> void:
	editor = ed
	menu_bar = HBoxContainer.new()
	grid = GridContainer.new()
	options = VBoxContainer.new()
	resources = VBoxContainer.new()
	display_picker = OptionButton.new()
	_left = VBoxContainer.new()
	_preview = VBoxContainer.new()
	_left_panel = editor._tool_strip.get_parent()
	_old_scroll = editor._options.get_parent()
	menu_bar.name = "HeightMenuBar"
	layout.add_child(menu_bar)
	layout.move_child(menu_bar, 1)
	_add_band_background(menu_bar)
	_tab_back = _add_band_background(editor._map_tabs)
	menu_bar.add_child(editor._button("試験戦闘",editor._test_battle))
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_bar.add_child(gap)
	_display_title = editor.make_label("真上の表示")
	menu_bar.add_child(_display_title)
	display_picker.name = "HeightDisplay"
	for label: String in Catalog.VIEWS: display_picker.add_item(label)
	display_picker.item_selected.connect(_choose_view)
	menu_bar.add_child(display_picker)
	_left_panel.add_child(_left)
	_left.add_theme_constant_override("separation", 6)
	_left.add_child(_heading("道具箱"))
	grid.name = "HeightToolGrid"
	grid.columns = 6
	_left.add_child(grid)
	editor.add_child(settings)
	settings.grouping_changed.connect(_make_groups)
	_make_groups()
	_swatches = PaintSwatches.new()
	_left.add_child(_swatches)
	_swatches.setup(self)
	_left.add_child(palette_view)
	palette_view.setup(self)
	_left.add_child(object_palette_view)
	object_palette_view.setup(self)
	palette.changed.connect(_palette_changed)
	_left.add_child(HSeparator.new())
	_title = _heading("道具の設定")
	_left.add_child(_title)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_left.add_child(scroll)
	options.name = "HeightOptions"
	options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(options)
	_terrain_quick.name = "TerrainQuickSettings"
	_target_row = add_target_cube(options)
	options.add_child(_terrain_quick)
	_terrain_quick.add_child(_terrain_size)
	_terrain_size.add_child(editor.make_label("筆の直径"))
	_terrain_quick.add_child(_terrain_buttons)
	_terrain_quick.add_child(_terrain_actions)
	options.add_child(_preview)
	resources.name = "HeightResources"
	editor._inspector.add_child(resources)
	_build_resources()
	panels.setup(self)
	activate(false)


# 試作を出すモードだけ、詳細の折りたたみを左の設定欄へ移す。
func activate(on: bool) -> void:
	var menu_mode := String(editor.mode) if editor.mode in ["terrain","object"] else ("map" if editor.mode in MAP_MENU_MODES else "height")
	if _menu_mode != menu_mode:
		_menu_mode = menu_mode
		_rebuild_menus()
		_make_groups()
	_display_title.visible = editor.mode == "height"
	display_picker.visible = editor.mode == "height"
	var terrain: bool = on and editor.mode=="terrain"
	# 地形と物では、筆の直径を左の道具の設定に置く。
	var left_brush: bool = on and editor.mode in ["terrain","object"]
	var brush_parent: Container = _terrain_size if left_brush else editor._quick_bar
	if editor._brush_number.get_parent() != brush_parent:
		editor._brush_number.reparent(brush_parent,false)
		if not left_brush: brush_parent.move_child(editor._brush_number,2)
	_terrain_quick.visible = terrain
	_target_row.visible = terrain and is_surface_tool()
	# 地図のタブの帯は、どのモードでも不透明にする（後ろの地図が透けないように。#770）。
	_tab_back.visible = true
	# 区域・配置・ギミック・素材でも同じメニューの帯を出す（#755）。中身はそのモードで使える物に絞る。
	menu_bar.visible = on or editor.mode in MAP_MENU_MODES
	_left.visible = on
	resources.visible = on
	_old_scroll.visible = not on
	editor._tool_strip.visible = not on
	_left_panel.custom_minimum_size.x = 368 if on else editor.TOOL_STRIP_W
	var target: Control = options if on else _old_scroll
	if editor._options.get_parent() != target:
		editor._options.reparent(target, false)
	if not on:
		editor._options.show()
		editor._quick_bar.get_parent().show()
	panels.activate(on)


# 地形の筆径は位置と直接入力を兼ねる一つの欄にまとめ、対称・貼付の項目は左列の幅で折り返す。
func build_terrain_quick(tool, selection) -> void:
	for row in [_terrain_buttons,_terrain_actions]:
		for child in row.get_children():
			row.remove_child(child)
			child.queue_free()
	_terrain_quick.visible = selection.pasting or selected_id in Catalog.TERRAIN_PAINT or selected_id in ["edge","mask","legacy_select"]
	sync_terrain_size(tool)
	if selection.pasting:
		selection.build_paste_quick(_terrain_actions)
	else:
		tool.build_quick(_terrain_buttons)
		if editor._uses_symmetry() and not (tool==editor.tools[editor._tool_numbers.tool_terrain] and tool.paint_kind in ["fill","gradient"]):
			editor._build_symmetry_bar(_terrain_actions)
	_terrain_buttons.visible = _terrain_buttons.get_child_count()>0
	_terrain_actions.visible = _terrain_actions.get_child_count()>0


# 線やブラシなど、実際に筆幅を使う形にだけ直径を表示する。
func sync_terrain_size(tool) -> void:
	_terrain_size.visible = tool.uses_brush() and not editor.selection_tool().pasting and (not tool.uses_shape() or tool.get("shape")==2)


# 明るい地図の上でもメニューと地図タブの文字が読めるよう、帯の背面だけを塗る。
func _add_band_background(strip: Control) -> Node2D:
	var background := Node2D.new()
	background.show_behind_parent = true
	strip.add_child(background, false, Node.INTERNAL_MODE_BACK)
	background.draw.connect(func() -> void:
		background.draw_rect(Rect2(Vector2.ZERO, strip.size), Color("#202329")))
	strip.resized.connect(background.queue_redraw)
	return background


# スクロール中でも道具や材料のまとまりを識別できる見出し。
func _heading(caption: String) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", 17)
	label.add_theme_color_override("font_color", ACCENT)
	return label


# タブを替えたら、その地図で実行できる項目を持つメニューに入れ替える。
# 高さ・地形・物のほかに、同じメニューの帯を出すモード（#755）。
const MAP_MENU_MODES := ["region", "gimmick", "assets"]
const MAP_MENU_CATEGORIES := ["ファイル", "編集", "表示", "地図", "ウィンドウ", "ヘルプ"]


func _rebuild_menus() -> void:
	for child in menu_bar.get_children():
		if child is MenuButton:
			menu_bar.remove_child(child)
			child.queue_free()
	var at := 0
	for category: String in Catalog.MENUS:
		if editor.mode == "terrain" and category == "色": continue
		if editor.mode == "object" and category in ["選択","レイヤー","色","フィルター"]: continue
		if editor.mode in MAP_MENU_MODES and category not in MAP_MENU_CATEGORIES: continue
		var menu := MenuButton.new()
		menu.text = category
		menu.switch_on_hover = true
		# キーは文字入力や道具の状態を確認するエディター側で一度だけ処理する。
		menu.set_disable_shortcuts(true)
		menu_bar.add_child(menu)
		menu_bar.move_child(menu,at)
		at += 1
		_build_menu(menu.get_popup(),category)
		menu.get_popup().id_pressed.connect(_menu_choice.bind(category))


# 高さの値を編集する操作は地形に出さず、既存の地形タイルと画像取り込みをまとめる。
func _menu_items(category: String) -> Array:
	var result: Array = Catalog.MENUS[category].duplicate()
	if editor.mode == "object": return _object_menu_items(category, result)
	if editor.mode in MAP_MENU_MODES: return _map_menu_items(category)
	if editor.mode != "terrain": return result
	match category:
		"ファイル":
			result.erase("高さを画像に書き出す")
			result.erase("レイヤーとして開く")
			result.append("画像から地形を作る")
		"選択":
			result.erase("坂/崖")
			result.erase("境界をぼかす")
		"レイヤー": result.erase("ノイズを直す")
		"表示":
			for label in Catalog.VIEWS + ["高さの色分け","坂/崖の指定","基準の高さの線"]: result.erase(label)
		"地図": result.append("地形タイル")
		"フィルター": return ["ノイズで地形を散らす", "選択範囲を歪める"]
		"ウィンドウ": result.erase("断面の窓")
	return result


# 仕様書どおりの順序。長い道具一覧は道具箱と同じ仲間ごとに区切る。
func _build_menu(popup: PopupMenu, category: String) -> void:
	if category == "ツール":
		for members: Array in Catalog.groups_for(editor.mode):
			for id: String in members:
				popup.add_item(Catalog.NAMES[id])
				popup.set_item_metadata(popup.item_count - 1, id)
				Catalog.menu_hint(popup, popup.item_count - 1, Catalog.tool_key(id))
		if editor.mode == "terrain":
			popup.add_separator()
			for id: String in ["edge","mask","legacy_select"]:
				popup.add_item(Catalog.NAMES[id])
				popup.set_item_metadata(popup.item_count-1,id)
		return
	if category == "レイヤー":
		popup.about_to_popup.connect(editor.layer_ops.SizeTools.refresh_menu.bind(editor,popup))
	for caption: String in _menu_items(category):
		if category == "ウィンドウ" and caption in ["左のパネル", "右のパネル"]:
			panels.add_menu(popup, caption, "left" if caption == "左のパネル" else "right")
		elif category=="フィルター" and caption=="パス":
			var sub:=PopupMenu.new();sub.add_item("パスで高さを決める")
			sub.index_pressed.connect(func(_i):editor.path_tool.use_path("高さを決める"))
			popup.add_submenu_node_item(caption,sub)
		elif category=="表示" and caption=="吸着":
			var sub:=PopupMenu.new();editor.precision.menu(sub);popup.add_submenu_node_item(caption,sub)
		elif category=="選択" and caption=="坂/崖":
			var sub:=PopupMenu.new()
			for region in ["中の境目","縁の境目"]:
				for type in editor.edge_slope.LABELS:sub.add_item(region+"を"+type+"に")
			sub.index_pressed.connect(func(i):editor.edge_slope.selection_bulk(editor,i>=3,i%3))
			popup.add_submenu_node_item(caption,sub)
		elif caption in ["最近開いたファイル", "等高線の間隔"]:
			var sub := PopupMenu.new()
			sub.name = "RecentFiles" if caption == "最近開いたファイル" else "ContourSteps"
			popup.add_submenu_node_item(caption, sub)
			if caption == "最近開いたファイル":
				popup.about_to_popup.connect(_refresh_recent.bind(sub))
				sub.id_pressed.connect(_open_recent)
			else:
				for step_value: int in editor.display.Contours.STEPS:
					sub.add_radio_check_item("高さ %d ごと" % step_value, step_value)
				sub.about_to_popup.connect(_refresh_steps.bind(sub))
				sub.id_pressed.connect(_set_contour_step)
		elif caption in ["選択範囲", "選択の表示の切り替え"] or (editor.mode=="terrain" and caption=="陰影を重ねる"):
			popup.add_check_item(caption)
		elif category == "表示" and caption in ["1 画面","2 画面（左に真上・右に斜め）"]:
			popup.add_radio_check_item(caption)
		elif category == "表示" and (caption in Catalog.OVERLAYS or caption in ["境目のなじませ","マス目","見ている所を合わせる","定規","ガイドの表示","ガイドに吸着"]):
			popup.add_check_item(caption)
		else:
			popup.add_item(caption)
		Catalog.menu_hint(popup, popup.item_count - 1, Catalog.menu_key(caption, editor.mode))
		if caption in ["1 画面","2 画面（左に真上・右に斜め）"]:
			popup.set_item_tooltip(popup.item_count - 1, "1画面と2画面を切り替える（Shift+F2）")
	if category == "地図":
		popup.add_item("試験戦闘の編成…")
	if category in ["選択", "表示"]:
		popup.about_to_popup.connect(_refresh_display.bind(popup))


# メニューを開くたびに現在の重ね表示と方眼の状態を反映する。
func _refresh_display(popup: PopupMenu) -> void:
	for i in popup.item_count:
		var caption := popup.get_item_text(i)
		if editor.mode=="terrain" and caption=="陰影を重ねる":
			popup.set_item_checked(i,settings.terrain_height_shading)
			continue
		var flag_index := Catalog.OVERLAYS.find(caption)
		if flag_index >= 0:
			popup.set_item_checked(i, (editor.display.flags & (1 << flag_index)) != 0)
		elif caption in ["1 画面","2 画面（左に真上・右に斜め）"]:
			var current: bool = editor.split_view.enabled == (caption != "1 画面")
			popup.set_item_checked(i,current)
			popup.set_item_accelerator(i,0 if current else KEY_MASK_SHIFT | KEY_F2)
		elif caption == "見ている所を合わせる":
			popup.set_item_checked(i,editor.split_view.linked)
		elif caption in ["定規","ガイドの表示","ガイドに吸着"]:
			popup.set_item_checked(i,editor.guides.get({"定規":"rulers","ガイドの表示":"shown","ガイドに吸着":"snap_enabled"}[caption]))
		elif caption == "境目のなじませ":
			popup.set_item_checked(i, editor.terrain_blend_enabled)
		elif caption == "マス目":
			popup.set_item_checked(i, editor.view.show_grid)
		elif caption in ["選択範囲", "選択の表示の切り替え"]:
			popup.set_item_checked(i, editor.selection_tool().selection_visible)


# 最近使った順に、ファイル名と対応する番号を並べる。
func _refresh_recent(popup: PopupMenu) -> void:
	popup.clear()
	var shown: Array = editor.files.paths.slice(0, mini(9, editor.files.paths.size()))
	var labels := recent_labels(shown)
	for i in shown.size():
		var path: String = shown[i]
		popup.add_item(labels[i], i)
		Catalog.menu_hint(popup, i, KEY_MASK_CTRL | (KEY_1 + i), ProjectSettings.globalize_path(path))
	if popup.item_count > 0:
		popup.add_separator()
	popup.add_item("バックアップを開く…", 100)


# #1181：同じファイル名が複数あるときだけ、見分けがつくまで上のフォルダー名を足して表示する。
static func recent_labels(paths: Array) -> Array[String]:
	var labels: Array[String] = []
	var parts: Array = []
	for path: String in paths:
		var folders := ProjectSettings.globalize_path(path).replace("\\", "/").get_base_dir().split("/", false)
		folders.reverse()
		parts.append(folders)
		labels.append(path.get_file())
	for i in paths.size():
		var name: String = String(paths[i]).get_file()
		var same: Array[int] = []
		for j in paths.size():
			if String(paths[j]).get_file() == name: same.append(j)
		if same.size() < 2:
			continue
		var depth := 1
		while depth < 6:
			var tails := {}
			for j in same:
				var folders: PackedStringArray = parts[j]
				tails["/".join(_reversed(folders.slice(0, depth)))] = true
			if tails.size() == same.size():
				break
			depth += 1
		var mine: PackedStringArray = parts[i]
		var tail := "/".join(_reversed(mine.slice(0, depth)))
		if mine.size() > depth: tail = "…/" + tail
		labels[i] = "%s　（%s）" % [name, tail]
	return labels


static func _reversed(items: PackedStringArray) -> PackedStringArray:
	var out := items.duplicate()
	out.reverse()
	return out


# 最近のファイルを開く操作とバックアップ復元を同じ入口に送る。
func _open_recent(item: int) -> void:
	if item == 100:
		editor.height_command("backup")
	else:
		editor.height_command("recent", item)


# 選択中の間隔に印を付ける。
func _refresh_steps(popup: PopupMenu) -> void:
	for i in popup.item_count:
		popup.set_item_checked(i, popup.get_item_id(i) == editor.display.contour_step)


# 等高線の間隔は表示メニューと同じ値を使う。
func _set_contour_step(value: int) -> void:
	editor.height_command("contour_step", value)


# メニューを既存の編集操作につなぎ、未実装の項目は下の帯に表示する。
func _menu_choice(item: int, category: String) -> void:
	var popup: PopupMenu
	for child in menu_bar.get_children():
		if child is MenuButton and child.text == category:
			popup = child.get_popup()
			break
	if popup == null: return
	var index := popup.get_item_index(item)
	var caption := popup.get_item_text(index)
	if caption == "試験戦闘の編成…":
		editor._open_test_battle_setup()
	elif editor.mode=="terrain" and caption=="陰影を重ねる":
		settings.set_terrain_height_shading(not settings.terrain_height_shading)
	elif editor.mode=="terrain" and caption=="境界線を描く":
		editor.height_command("stroke_selection")
	elif caption == "地形タイル":
		editor.tools[editor._tool_numbers.tool_assets].tab = 3
		editor.set_mode("assets")
	elif caption == "画像から地形を作る":
		preload("image_layer_dialog.gd").choose(editor,true)
	elif caption == "ノイズで地形を散らす":
		preload("terrain_noise_scatter.gd").open(editor)
	elif caption == "ノイズで描く":
		preload("height_noise.gd").show_noise(editor)
	elif category == "色":
		preload("height_adjust.gd").open(editor,caption)
	elif caption == "レイヤーとして開く":
		preload("image_layer_dialog.gd").choose(editor)
	elif caption == "高さを画像に書き出す":
		preload("image_layer_export.gd").choose(editor)
	elif category == "レイヤー" and caption in editor.layer_ops.MENU:
		editor.layer_ops.command(editor,caption)
	elif category=="フィルター" and caption in preload("terrain_filters.gd").CATEGORIES:
		preload("terrain_filters.gd").submenu(editor,caption)
	elif category == "ツール":
		select_tool(popup.get_item_metadata(index))
	elif category == "選択" and caption == "色域の選択":
		select_tool("by_color")
	elif category == "表示" and caption in ["1 画面","2 画面（左に真上・右に斜め）"]:
		editor.split_view.set_enabled(caption != "1 画面")
	elif category == "表示" and caption == "見ている所を合わせる":
		editor.split_view.set_linked(not editor.split_view.linked)
	elif category == "表示" and caption in Catalog.VIEWS:
		_choose_view(Catalog.VIEWS.find(caption))
	elif category == "表示" and caption in Catalog.OVERLAYS:
		editor.height_command("overlay", Catalog.OVERLAYS.find(caption))
	elif category == "ウィンドウ" and caption == "データ":
		editor.open_data_window()
	elif caption == "エディターの設定":
		settings.popup_centered()
	elif caption == "履歴":
		editor._inspector.show()
		dock_tabs.current_tab = 3
		history_panel.refresh()
	elif category == "ウィンドウ" and caption == "道具の設定":
		_left_panel.show()
	elif category == "ウィンドウ" and caption == "レイヤー":
		editor._inspector.show()
		dock_tabs.current_tab = 0
	elif category == "ウィンドウ" and caption == "ブラシ":
		_left_panel.show()
		select_tool("brush")
		if editor.mode == "height": _toggle_brushes()
	elif Catalog.COMMANDS.has(caption):
		editor.height_command(Catalog.COMMANDS[caption])
	else:
		_unavailable(caption)


# ダミーの操作は下の帯に対象と予定を知らせる。
func _unavailable(caption: String) -> void:
	editor._message(caption + "　まだ作っていません（TASK-055 以降で作る予定）")


# どちらの表示選択からでも同じ描画と選択状態にする。
func _choose_view(index: int) -> void:
	display_picker.select(index)
	editor.set_height_display_mode(Catalog.VIEW_IDS[index])


# ボタンの中の余白を使って、右クリックできるまとまりだけに小さな角印を出す。
func _make_groups() -> void:
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	_current.clear()
	_tools.clear()
	_groups.clear()
	for members: Array in Catalog.groups_for(editor.mode):
		if not settings.grouped or members[0] in Catalog.SELECTION or members[0] in Catalog.PAINT:
			for id: String in members:
				_groups.append([id])
		else:
			_groups.append(members)
	for index in _groups.size():
		var members: Array = _groups[index]
		var button := Button.new()
		button.name = "Group_" + str(members[0])
		button.custom_minimum_size = Vector2(54, 44)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.pressed.connect(_group_pressed.bind(index))
		grid.add_child(button)
		_tools.append(button)
		_current.append(selected_id if selected_id in members else members[0])
		var popup := PopupMenu.new()
		button.add_child(popup)
		for id: String in members:
			popup.add_icon_item(_icon(id, 16), Catalog.NAMES[id])
			Catalog.menu_hint(popup, popup.item_count - 1, Catalog.tool_key(id))
		popup.id_pressed.connect(_group_choice.bind(index))
		if members.size() > 1:
			var marker := Label.new()
			marker.text = "▾"
			marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
			marker.add_theme_font_size_override("font_size", 10)
			marker.add_theme_color_override("font_color", ACCENT)
			button.add_child(marker)
			marker.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
			marker.position -= Vector2(3, 0)
			var timer := Timer.new()
			timer.one_shot = true
			timer.wait_time = 0.5
			button.add_child(timer)
			button.button_down.connect(timer.start)
			button.button_up.connect(timer.stop)
			timer.timeout.connect(_open_group.bind(button, popup))
			button.gui_input.connect(_group_input.bind(button, popup))
		_update_group(index)
	tool_groups_changed.emit()


# 案 A の指定サイズをアイコンとして読む。
func _icon(id: String, pixels: int) -> Texture2D:
	var icon_id := "path_height" if id == "path_terrain" else id
	return load(ICON_DIR + icon_id + "_a_%d.png" % pixels)


# まとまりに最後に選んだ道具を表示する。
func _update_group(index: int) -> void:
	var id := _current[index]
	var button := _tools[index]
	button.icon = _icon(id, 32)
	button.tooltip_text = Catalog.hint(Catalog.NAMES[id], Catalog.tool_key(id))
	if _groups[index].size() > 1:
		var titles := PackedStringArray()
		for member: String in _groups[index]: titles.append(Catalog.hint(Catalog.NAMES[member], Catalog.tool_key(member)))
		button.tooltip_text += "\n右クリックで選択　" + "・".join(titles)
	button.set_pressed_no_signal(id == selected_id)


# 左クリックは今表にある道具を呼ぶ。
func _group_pressed(index: int) -> void:
	select_tool(_current[index])


# 右クリックしたアイコンの直下に、このまとまりの道具を並べる。
func _group_input(event: InputEvent, button: Button, popup: PopupMenu) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		button.accept_event()
		_open_group(button, popup)


# 長押しと右クリックのどちらでも同じ位置に候補を開く。
func _open_group(button: Button, popup: PopupMenu) -> void:
	var bounds := button.get_screen_transform() * Rect2(Vector2.ZERO, button.size)
	popup.popup(Rect2i(Vector2i(bounds.position.x, bounds.end.y), Vector2i.ZERO))


# まとまりの中で選んだ道具をボタンの表に出す。
func _group_choice(item: int, index: int) -> void:
	select_tool(_groups[index][item])


# 道具箱とツールメニューで共用する。既存の道具番号を維持する。
func select_tool(id: String) -> void:
	if not Catalog.NAMES.has(id): return
	if editor.mode == "object":
		_select_object_tool(id)
		return
	if editor.mode == "terrain":
		if not Catalog.terrain_has(id) and id not in ["edge","mask","legacy_select"]: return
		_choosing_terrain = true
		var script_id := "tool_select"
		if id in Catalog.TERRAIN_PAINT:
			script_id = "tool_terrain"
			editor.tools[editor._tool_numbers.tool_terrain].select_kind(id)
		elif id == "edge": script_id = "tool_edge"
		elif id == "mask": script_id = "tool_mask"
		editor._select_tool(editor._tool_numbers[script_id])
		_choosing_terrain = false
		gimp_selection_active = id in Catalog.ACTIVE_SELECTION
		_show_tool(id)
		if id == "path_terrain":
			editor.path_tool.tool_mode = 0
			editor.path_tool.open_height_profile()
		return
	if id in Catalog.ACTIVE_SELECTION:
		editor._select_tool(editor._tool_numbers.tool_select)
		gimp_selection_active = true
		_show_tool(id)
		return
	if id in Catalog.WORKING:
		var script_id := "tool_height"
		match id:
			"rect": script_id = "tool_select"
			"shape": script_id = "tool_shape"
			"mask": script_id = "tool_mask"
			_:
				var height = editor.tools[editor._tool_numbers.tool_height]
				match id:
					"ramp": height.mode = height.MODE_RAMP
					"terrace": height.mode = height.MODE_TERRACE
					"fix":
						height.mode = height.MODE_RELAX
						height.shape = 0
					"brush":
						height.mode = 2
						height.shape = 0
		editor._select_tool(editor._tool_numbers[script_id])
	else:
		editor._section.finish_drag()
		if editor._painting: editor._end_stroke()
		editor.set_bottom_panel(null)
		_show_tool(id)
		if id == "path_height":
			editor.path_tool.tool_mode = 0
			editor.path_tool.open_height_profile()
		elif id not in editor.more_paint.IDS and id not in editor.transform_tools.IDS and id not in ["pick", "ruler","move","footprint","edge_slope","path","scissors"] and id not in PaintInput.TARGET_TOOLS:
			_unavailable(Catalog.NAMES[id])


# 地形の旧設定欄と消しゴムのスイッチから選んだときも、道具箱の選択を合わせる。
func terrain_kind_changed(id: String) -> void:
	if not _choosing_terrain and editor.mode=="terrain" and editor.tool_i==editor._tool_numbers.tool_terrain and selected_id!=id:
		_show_tool(id)


# キー操作や既存の設定欄から道具を変えたときも、格子のアイコンと設定を合わせる。
func sync_tool(script_id: String) -> void:
	if _choosing_terrain: return
	if editor.mode == "object":
		gimp_selection_active = false
		_show_tool(_object_tool_id(script_id))
		return
	if editor.mode == "terrain":
		gimp_selection_active = false
		var id := String({"tool_select":"legacy_select","tool_edge":"edge","tool_mask":"mask"}.get(script_id,editor.tools[editor._tool_numbers.tool_terrain].paint_kind))
		_show_tool(id)
		return
	if gimp_selection_active: editor.selection_ui.reset(editor)
	gimp_selection_active = false
	var id := "brush"
	match script_id:
		"tool_shape": id = "shape"
		"tool_mask": id = "mask"
		"tool_select": id = "rect"
		"tool_height":
			match editor.tools[editor.tool_i].mode:
				4: id = "ramp"
				5: id = "terrace"
				6: id = "fix"
	_show_tool(id)


# 未実装の道具で、直前に使っていた高さのブラシが地図を変えないようにする。
func is_preview() -> bool:
	if editor == null: return false
	if editor.mode == "object": return false
	if editor.mode == "terrain":
		return selected_id not in Catalog.TERRAIN_PAINT and selected_id not in ["edge","mask","legacy_select"]
	return editor.mode == "height" and selected_id not in Catalog.WORKING


# 選択状態と設定欄をまとめて切り替える。
func _show_tool(id: String) -> void:
	if id in ["brush","ink","pencil","eraser","airbrush"] or id in editor.more_paint.IDS:editor.path_tool.last_brush=id
	if selected_id != id:
		editor.transform_tools.cancel(editor)
		editor.selection_ui.reset(editor)
	if id not in Catalog.ACTIVE_SELECTION: gimp_selection_active = false
	selected_id = id
	if terrain_target.cover and not cover_choice_allowed():
		terrain_target.cover = false
		terrain_target_changed.emit()
	_target_row.visible = editor.mode == "terrain" and is_surface_tool()
	if _target_row.visible: _target_row.sync()
	for i in _groups.size():
		if _groups[i].has(id): _current[i] = id
		_update_group(i)
	_title.text = "道具の設定　／　" + str(Catalog.NAMES[id])
	var terrain: bool = editor.mode == "terrain"
	var legacy_options: bool = id in Catalog.WORKING and id != "brush" and not gimp_selection_active
	if terrain: legacy_options = id in Catalog.TERRAIN_PAINT or id in ["edge","mask","legacy_select"]
	var objects: bool = editor.mode == "object"
	if objects: legacy_options = id in Catalog.OBJECT_TOOLS
	editor._options.visible = legacy_options
	editor._quick_bar.get_parent().visible = legacy_options and not terrain
	_terrain_quick.visible = terrain and (legacy_options or editor.selection_tool().pasting)
	if objects:
		var brush_tool = editor.tools[editor.tool_i]
		_terrain_quick.visible = brush_tool.uses_brush()
		_terrain_size.visible = _terrain_quick.visible
		_terrain_buttons.visible = false
		_terrain_actions.visible = false
		editor._brush_label.visible = false
		editor._brush_slider.visible = false
	for child in _preview.get_children():
		_preview.remove_child(child)
		child.queue_free()
	if terrain and legacy_options:
		pass
	elif id=="scissors": editor.selection_extras.scissors_controls(_preview)
	elif id in Catalog.SELECTION: _selection_options(id)
	elif id in PaintInput.EXTRA_TOOLS: _extra_tool_options()
	elif id in PaintInput.NATIVE_TOOLS: _paint_options()
	elif id in editor.more_paint.IDS:
		editor.more_paint.controls(editor,_preview)
	elif id in ["path_height","path_terrain"]: editor.path_tool.height_controls(_preview)
	elif id=="path": editor.path_tool.controls(_preview)
	elif id == "edge_slope":
		editor.edge_slope.controls(editor,_preview)
	elif id == "footprint": editor.footprint.controls(editor,_preview)
	elif id in editor.transform_tools.IDS: editor.transform_tools.options(editor,_preview)
	elif id == "move":
		var picker := OptionButton.new()
		for title in ["押した所のレイヤーをつかむ","選んでいるレイヤーを動かす","選択範囲を動かす"]: picker.add_item(title)
		picker.select(editor.layer_ops.move_mode)
		picker.item_selected.connect(func(i: int): editor.layer_ops.move_mode=i)
		_preview.add_child(picker)
	elif id == "pick":
		_preview.add_child(editor.make_note("マスをクリックして地形を拾います。" if terrain else "マスをクリックして高さを拾います。"))
		var merged := CheckBox.new()
		merged.name = "SampleMerged"
		merged.text = "見えている結果から拾う"
		merged.button_pressed = editor.layer_stack.sample_merged
		merged.toggled.connect(func(on: bool) -> void: editor.layer_stack.sample_merged = on)
		_preview.add_child(merged)
	elif id == "ruler": _preview.add_child(editor.make_note("左ドラッグで距離と段差を測ります。"))
	elif id == "zoom": _preview.add_child(editor.make_note("クリックで拡大、Ctrl＋クリックで縮小。"))
	elif id in Catalog.OBJECT_TOOLS: pass
	elif id not in Catalog.WORKING: _preview.add_child(editor.make_note("この道具の操作は試作中です。"))
	if not terrain and not objects and editor.brush_tools.enabled(editor):editor.brush_tools.settings(self)
	if not terrain and not objects: editor.precision.inspect_tools(_preview, "path" if id == "path_height" else id, id != "path_height")
	panels.refresh_left()


# 小さな欄をそろえ、設定名と値を同じ行に置く。
func _row(parent: VBoxContainer, caption: String, control: Control) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := Label.new()
	label.text = caption
	label.custom_minimum_size.x = 102
	row.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)


# 候補を見比べるための選択部品。値は地図に書き込まない。
func _choice(labels: Array) -> OptionButton:
	var box := OptionButton.new()
	for caption: String in labels: box.add_item(caption)
	return box


# 試作の数値欄に単位と範囲を表示する。
func _number(initial: float, low: float, high: float, unit: String = "") -> SpinBox:
	var box := preload("number_slider.gd").new()
	box.min_value = low
	box.max_value = high
	box.value = initial
	box.suffix = unit
	return box


# 選択の合成、輪郭、似ているマスの判定をこの順で出す。
func _selection_options(id: String) -> void:
	if gimp_selection_active:
		editor.selection_ui.build_options(editor, self, _preview, id)
		return
	var choice := _choice(["新規作成または置き換え", "加算", "減算", "交差したところ"])
	choice.tooltip_text = "Shift：加算　Ctrl：減算　Shift＋Ctrl：交差"
	_row(_preview, "モード", choice)
	for text in ["アンチエイリアス", "境界をぼかす"]:
		var toggle := CheckBox.new()
		toggle.text = text
		_preview.add_child(toggle)
	_row(_preview, "ぼかす半径", _number(4, 0, 255, "マス"))


# 道具固有の固定値も含め、筆を始めたときとポインターの予測で同じ値を渡す。
const STEP_TOOLS := ["brush", "airbrush", "ink"]

func paint_options() -> Dictionary:
	var opts := _paint.duplicate()
	opts.tool = selected_id
	opts.diameter = editor.brush_diameter
	opts.shape = Catalog.BRUSH_IDS[_brush_choice]
	if selected_id=="pencil": opts.hardness=1.0
	elif selected_id=="ink" and opts.hardness<1: opts.tool="brush"
	if selected_id == "eraser": opts.mode = "normal"
	# 一筆の量の上限は、なぞって少しずつ盛る筆だけに効かせる（#809）。鉛筆・塗りつぶし・グラデーションはちょうど描画の高さにする。
	if selected_id not in STEP_TOOLS: opts.step_limit = 0.0
	return opts


# 新しい四つの道具も、描画モード・不透明度・選択の値を筆と同じ単位で使う。
func extra_options() -> Dictionary:
	var opts := paint_options()
	opts.merge(_extra)
	if selected_id=="gradient" and int(_extra.get("gradient_map",0))>0:
		opts.gradient_heights=preload("gradient_maps.gd").table(_extra.gradient_map)
	if gradient_curved: opts.gradient_curve=gradient_curve
	if selected_id == "airbrush": opts.incremental = _paint.air_incremental
	return opts


# 本体は不透明度などを0～1で持ち、画面では百分率を入力する。
func _paint_number(parent: VBoxContainer, caption: String, node_name: String, key: String,
		low: float, high: float, step: float, unit := "", scale_value := 1.0) -> SpinBox:
	var box := _number(0, low, high, unit)
	box.name = node_name
	box.step = minf(step,0.1) if key in ["opacity","smooth_strength","flow","rate","blur_strength"] else step
	var values := _extra if _extra.has(key) else _paint
	box.value = float(values[key]) * scale_value
	box.value_changed.connect(func(value: float) -> void:
		values[key] = value / scale_value
		if key in ["angle","aspect"]:_refresh_tips())
	_row(parent, caption, box)
	return box


func _paint_size() -> void:
	var box := _number(editor.brush_diameter, 1, editor.brush_limit(), "マス")
	box.name = "HeightBrushSize"
	box.set("scale_limit",256)
	box.set("curved",true)
	box.value_changed.connect(func(v: float) -> void: editor.set_brush_diameter(roundi(v)))
	_row(_preview, "サイズ", box)


func _paint_toggle(parent: VBoxContainer, caption: String, node_name: String, key: String) -> CheckBox:
	var box := CheckBox.new()
	box.name = node_name
	box.text = caption
	var values := _extra if _extra.has(key) else _paint
	box.button_pressed = bool(values[key])
	box.toggled.connect(func(on: bool) -> void: values[key] = on)
	parent.add_child(box)
	return box


# 描く道具共通のモード・乗算倍率・不透明度。
func _paint_mode() -> void:
	var mode_picker: OptionButton
	if selected_id != "eraser":
		mode_picker = _choice(Catalog.PAINT_MODES)
		mode_picker.name = "PaintMode"
		mode_picker.select(Catalog.MODE_IDS.find(_paint.mode))
		_row(_preview, "モード", mode_picker)
		var factor := _paint_number(_preview, "倍率", "PaintFactor", "factor", 0, 4, 0.05)
		factor.get_parent().visible = _paint.mode == "multiply"
		mode_picker.item_selected.connect(func(i: int) -> void:
			_paint.mode = Catalog.MODE_IDS[i]
			factor.get_parent().visible = _paint.mode == "multiply")
	_paint_number(_preview, "不透明度", "PaintOpacity", "opacity", 0, 100, 1, "%", 100)
	var water := CheckBox.new()
	water.name = "PaintProtectWater"
	water.text = "水のマスは変えない"
	water.tooltip_text = "水・浅瀬・マグマ・毒沼など、水面が平らな地形のマスの高さを変えません。\n堀や池のまわりの土地を盛るときに、水が宙に浮かないようにします。水の高さも変えたいときは外します。"
	water.button_pressed = protect_water
	water.toggled.connect(func(on: bool) -> void: protect_water = on)
	_preview.add_child(water)
	if selected_id in STEP_TOOLS:
		var step := _paint_number(_preview, "一筆で変える高さ", "PaintStepLimit", "step_limit", 0, 255, 1)
		step.tooltip_text = "一回なぞるごとに、描画の高さへ向けてこの量まで近づけます。\n描画の高さより高く（低く）はなりません。0 にすると一気に描画の高さまで変えます。"
		step.get_parent().visible = _paint.mode in ["normal", "lighten", "darken"]
		if mode_picker:
			mode_picker.item_selected.connect(func(_i: int) -> void:
				step.get_parent().visible = _paint.mode in ["normal", "lighten", "darken"])


func _paint_tip() -> void:
	var choice := Button.new()
	choice.name = "BrushShapeChoice"
	choice.icon = _tip_texture(_brush_choice)
	choice.tooltip_text = Catalog.BRUSHES[_brush_choice]
	choice.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	choice.pressed.connect(_toggle_brushes)
	_row(_preview, "ブラシ", choice)
	if selected_id not in editor.brush_tools.HARD:
		var blur:=_number(100*(1.0-float(_paint.hardness)),0,100,"%")
		blur.step=0.1
		blur.value=100*(1.0-float(_paint.hardness))
		blur.name="PaintBlur"
		_row(_preview,"ぼかし",blur)
		blur.value_changed.connect(func(value): _paint.hardness=1.0-value/100.0; _refresh_tips())
	_build_brushes()
	_paint_size()


func _paint_details() -> VBoxContainer:
	var disclosure := Button.new()
	disclosure.name = "PaintDetails"
	disclosure.toggle_mode = true
	disclosure.alignment = HORIZONTAL_ALIGNMENT_LEFT
	disclosure.button_pressed = settings.paint_details
	disclosure.text = "▾ 詳しく" if settings.paint_details else "▸ 詳しく"
	_preview.add_child(disclosure)
	var details := VBoxContainer.new()
	details.name = "PaintDetailsBody"
	details.visible = settings.paint_details
	_preview.add_child(details)
	disclosure.toggled.connect(func(open: bool) -> void:
		settings.set_paint_details(open)
		disclosure.text = "▾ 詳しく" if open else "▸ 詳しく"
		details.visible = open)
	return details


func _paint_geometry(details: VBoxContainer) -> void:
	_paint_number(details, "縦横比", "PaintAspect", "aspect", 0.1, 10, 0.1)
	_paint_number(details, "角度", "PaintAngle", "angle", -180, 180, 1, "°")


# 各道具で結果に影響する項目だけを設定欄に並べる。
func _paint_options() -> void:
	_paint_mode()
	var details := _paint_details()
	if selected_id in ["brush", "eraser"]:
		_paint_toggle(_preview, "ストローク中の重ね塗り", "PaintIncremental", "incremental")
	var smoothing := _paint_toggle(details, "手ぶれ補正", "PaintSmoothing", "smoothing")
	var strength := _paint_number(details, "補正の強さ", "PaintSmoothStrength", "smooth_strength", 1, 99, 1, "%", 100)
	strength.get_parent().visible = smoothing.button_pressed
	smoothing.toggled.connect(func(on: bool) -> void: strength.get_parent().visible = on)


# 道具の設定画面では日本語名を、計算へ渡すときは一定の識別子を使う。
func _extra_choice(parent: VBoxContainer, caption: String, node_name: String, key: String,
		labels: Array, ids: Array) -> OptionButton:
	var picker := _choice(labels)
	picker.name = node_name
	picker.select(ids.find(_extra[key]))
	picker.item_selected.connect(func(index: int) -> void: _extra[key] = ids[index])
	_row(parent, caption, picker)
	return picker


func _extra_tool_options() -> void:
	_paint_mode()
	match selected_id:
		"airbrush":
			_paint_toggle(_preview,"ストローク中の重ね塗り","PaintIncremental","air_incremental")
			_paint_number(_preview, "速さ", "AirRate", "rate", 0, 100, 1, "%", 100)
			_paint_number(_preview, "流量", "AirFlow", "flow", 0, 100, 1, "%", 100)
		"fill":
			var scope_picker := _extra_choice(_preview, "塗る範囲", "FillScope", "fill_scope",
					["選択範囲の全部", "似た高さのつながった所"], ["selection", "similar"])
			var similar := VBoxContainer.new()
			_preview.add_child(similar)
			_paint_number(similar, "しきい値", "FillThreshold", "threshold", 0, 255, 1)
			_paint_toggle(similar, "斜めもつながりとみなす", "FillDiagonal", "diagonal")
			similar.visible = _extra.fill_scope == "similar"
			scope_picker.item_selected.connect(func(index: int) -> void: similar.visible = index == 1)
		"gradient":
			var map_picker:=preload("gradient_maps.gd").new()
			map_picker.setup(self,_extra.get("gradient_map",0))
			map_picker.item_selected.connect(func(i:int):_extra.gradient_map=i)
			_row(_preview,"高さマップ",map_picker)
			var curve_mode:=OptionButton.new()
			curve_mode.add_item("直線")
			curve_mode.add_item("曲線")
			curve_mode.select(int(gradient_curved))
			_row(_preview,"変わり方",curve_mode)
			var curve_box:=preload("curve_editor.gd").new()
			curve_box.curve=gradient_curve
			_preview.add_child(curve_box)
			curve_box.visible=gradient_curved
			curve_mode.item_selected.connect(func(i): gradient_curved=i==1; curve_box.visible=gradient_curved)
			_extra_choice(_preview, "形", "GradientShape", "gradient_shape",
					["直線", "両方向（山の背）", "円（円すいの山）", "四角（ピラミッド）"], ["linear", "bilinear", "radial", "square"])
			var details := _paint_details()
			_paint_toggle(details, "反転", "GradientReverse", "reverse")
			_extra_choice(details, "繰り返し", "GradientRepeat", "repeat_mode", ["なし", "のこぎり", "三角"], ["none", "saw", "triangle"])
		"blur":
			_paint_number(_preview, "強さ", "BlurStrength", "blur_strength", 0, 100, 1, "%", 100)


# 格子で選んだ筆先と同じ形を、地図に使う前に見比べられるようにする。
func _tip_texture(index: int) -> ImageTexture:
	var size:=Vector2i(48,48)
	var blank:=PackedInt32Array()
	blank.resize(size.x*size.y)
	var painter=ClassDB.instantiate("PaintNative")
	painter.begin(size,blank,0,PackedFloat32Array(),{"diameter":43,"target":255,"shape":Catalog.BRUSH_IDS[index],"tool":"pencil" if selected_id=="pencil" else "brush","hardness":1.0 if selected_id=="edge_slope" else _paint.hardness,"aspect":_paint.aspect,"angle":_paint.angle})
	painter.dab(Vector2(size)*0.5)
	var alpha:PackedByteArray=painter.get_height_bytes(Rect2i(Vector2i.ZERO,size))
	var img:=Image.create_empty(48,48,false,Image.FORMAT_RGBA8)
	for y in 48:
		for x in 48: img.set_pixel(x,y,Color(.92,.94,.95,alpha[y*48+x]/255.0))
	return ImageTexture.create_from_image(img)


# 旧形式の地図も共通の海面を基準に、絶対高度との差を表示する。
func sea_level() -> int:
	return editor.map.sea if editor!=null and editor.map!=null else SEA_HEIGHT


# 描画の高さは従来の「そろえる高さ」を共通の値として使う。
func set_paint_height(value: int, background := false) -> void:
	if not editor.layer_stack.groups.editing.is_empty() or editor.selection_extras.quick():
		editor.layer_stack.groups.set("background" if background else "foreground",clampi(value,0,255))
		refresh_paint_values()
		return
	if background:
		background_height = clampi(value, 0, 255)
		refresh_paint_values()
	else:
		editor.tools[editor._tool_numbers.tool_height]._flat_h = clampi(value, 0, 255)


# 一覧・地図のスポイトのどちらからも、現在の組に追加して選ぶ。
func set_paint_terrain(id:String) -> void:
	if editor.data.terrains.has(id): palette.add(id)

func _palette_changed() -> void:
	if terrain_target.cover and not cover_choice_allowed():
		terrain_target.cover = false
		terrain_target_changed.emit()
	if editor._tool_numbers.has("tool_terrain"):
		var tool=editor.tools[editor._tool_numbers.tool_terrain]
		if tool.current!=palette.selected: tool.select_terrain(palette.selected)
	panels.refresh_left()

# 地図の筆と、パスやノイズの設定の窓で塗り先を共有する。
func add_target_cube(parent: Container) -> TargetCube:
	var row := TargetCube.new()
	parent.add_child(row)
	row.setup(self)
	return row

func is_surface_tool() -> bool:
	return selected_id in Catalog.TERRAIN_PAINT or selected_id in ["path", "path_terrain"]

func cover_choice_allowed() -> bool:
	return selected_id in ["eraser", "stamp"] or (editor.map != null and editor.map.terrain_defs.get(palette.selected, {}).get("can_cover", false))

func cycle_target() -> void:
	if terrain_target.top and not terrain_target.side:
		terrain_target.top = false
		terrain_target.side = true
	elif not terrain_target.top:
		terrain_target.top = true
	else:
		terrain_target.side = false
	terrain_target_changed.emit()


func swap_paint_values() -> void:
	if editor.mode=="terrain":
		palette.swap_previous()
		return
	var g=editor.layer_stack.groups
	if not g.editing.is_empty() or editor.selection_extras.quick():
		var old:int=g.foreground
		g.foreground=g.background
		g.background=old
		refresh_paint_values()
		return
	var fg := foreground_height
	set_paint_height(background_height)
	set_paint_height(fg, true)

func reset_paint_values() -> void:
	if editor.mode=="terrain":return
	var g=editor.layer_stack.groups
	if not g.editing.is_empty() or editor.selection_extras.quick():
		g.foreground=255
		g.background=0
		refresh_paint_values()
		return
	set_paint_height(sea_level() + 16)
	set_paint_height(sea_level(), true)


# 平坦化の欄・地形パレット・スポイトから変えた値も表示に戻す。
func refresh_paint_values() -> void:
	if is_instance_valid(_swatches) and _swatches.is_inside_tree(): _swatches.refresh()
	panels.refresh_left()


# 高さでは格子の直下、地形を塗る道具では道具選択の直下で同じ見本を使う。
func place_swatches(_script_id: String) -> void:
	_swatches.visible = editor.mode == "height"
	palette_view.visible = editor.mode == "terrain"
	object_palette_view.visible = editor.mode == "object"
	_swatches.vertical = false
	refresh_paint_values()


# 選んだ筆先を設定欄に戻し、一覧を閉じる。
func _choose_brush(index: int) -> void:
	_brush_choice = index
	for i in _brush_buttons.size():
		_brush_buttons[i].set_pressed_no_signal(i == index)
	var choice := _preview.find_child("BrushShapeChoice", true, false) as Button
	choice.icon = _tip_texture(index)
	choice.tooltip_text = Catalog.BRUSHES[index]
	_preview.get_node("HeightBrushes").hide()


# 筆先を選ぶ間だけ、設定欄に見本を展開する。
func _refresh_tips() -> void:
	for i in _brush_buttons.size():
		if is_instance_valid(_brush_buttons[i]): _brush_buttons[i].icon=_tip_texture(i)
	var choice:=_preview.find_child("BrushShapeChoice",true,false) as Button
	if choice: choice.icon=_tip_texture(_brush_choice)

func _toggle_brushes() -> void:
	var brushes := _preview.get_node("HeightBrushes") as GridContainer
	brushes.visible = not brushes.visible


# 描く道具の設定内に、実際に使える筆先を並べる。
func _build_brushes() -> void:
	_brush_buttons.clear()
	var brushes := GridContainer.new()
	brushes.name = "HeightBrushes"
	brushes.columns = 4
	_preview.add_child(brushes)
	brushes.hide()
	for i in Catalog.BRUSHES.size():
		var brush := Button.new()
		brush.custom_minimum_size = Vector2(66, 55)
		brush.icon = _tip_texture(i)
		brush.toggle_mode = true
		brush.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		brush.tooltip_text = Catalog.BRUSHES[i]
		brush.pressed.connect(_choose_brush.bind(i))
		brush.set_pressed_no_signal(i == _brush_choice)
		brushes.add_child(brush)
		_brush_buttons.append(brush)


# レイヤーを初期タブにし、残りのタブには実装状況を表示する。
func _build_resources() -> void:
	dock_tabs = TabContainer.new()
	dock_tabs.name = "HeightDockTabs"
	dock_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	resources.add_child(dock_tabs)
	layer_panel = LayerPanel.new()
	layer_panel.name = "HeightLayers"
	dock_tabs.add_child(layer_panel)
	layer_panel.setup(editor)
	dock_tabs.set_tab_title(0, "レイヤー")
	editor.selection_extras.setup(editor,dock_tabs)
	editor.path_tool.setup(editor,dock_tabs)
	history_panel=preload("history_panel.gd").new()
	history_panel.name="履歴"
	dock_tabs.add_child(history_panel)
	history_panel.setup(editor)
	dock_tabs.current_tab = 0


# 既存の帯や [・] で大きさを変えた時も、同じ筆先の幅を左の欄に示す。
func sync_brush_size(diameter: int) -> void:
	if _preview == null or editor.mode != "height": return
	if selected_id not in PaintInput.TARGET_TOOLS: return
	var size_box := _preview.find_child("HeightBrushSize", true, false) as SpinBox
	if size_box != null:
		size_box.max_value = editor.brush_limit()
		size_box.set_value_no_signal(diameter)


# ---- 物のモード ----

# 物のモードで使うメニューの項目。高さや地形の値を書き換える項目は出さない。
# 区域・配置・ギミック・素材のメニュー。前の上の帯のボタン（新規・開く・保存・書き出し・元に戻す・
# やり直し・データ・真上・マス目・大きさ・最近・試験戦闘）を全部含め、高さの道具だけの操作は出さない。
func _map_menu_items(category: String) -> Array:
	match category:
		"ファイル":
			return ["新規作成", "開く", "最近開いたファイル", "自動保存から開く", "保存", "名前を付けて保存", "閉じる", "すべて閉じる", "ゲーム用の地図を書き出す", "名前を付けてゲーム用の地図を書き出す"]
		"編集":
			return ["元に戻す", "やり直し", "エディターの設定", "キー操作の一覧"]
		"表示":
			return ["マス目", "真上/斜め", "拡大", "縮小", "1:1", "画面に合わせる", "中央に"]
		"地図":
			return ["キャンバスサイズの変更", "地図の設定", "地図の検査", "試験戦闘"]
		"ウィンドウ":
			return ["データ", "地形の種類", "効果", "ミニマップ"]
		"ヘルプ":
			return Catalog.MENUS["ヘルプ"].duplicate()
	return []


func _object_menu_items(category: String, result: Array) -> Array:
	match category:
		"ファイル":
			for caption in ["高さを画像に書き出す","レイヤーとして開く","作業ファイルを開く","作業ファイルとして保存"]: result.erase(caption)
		"編集":
			return ["元に戻す","やり直し","履歴","エディターの設定","キー操作の一覧"]
		"表示":
			for caption in Catalog.VIEWS + ["境目のなじませ","高さの色分け","坂/崖の指定","基準の高さの線","選択範囲","陰影を重ねる"]: result.erase(caption)
		"地図":
			return ["地図の設定","地図の検査","置かない印を消す","試験戦闘"]
		"ウィンドウ":
			for caption in ["ブラシ","レイヤー","地形の種類","断面の窓","選択範囲エディター"]: result.erase(caption)
	return result


# 物の道具は、今ある「物を置く」道具のやり方と「砦を作る」道具に結び付ける。
func _select_object_tool(id: String) -> void:
	if not Catalog.object_has(id): return
	if id in ["pick","ruler","zoom"]:
		_show_tool(id)
		return
	if id == "fort":
		editor._select_tool(editor._tool_numbers.tool_fort)
		_show_tool(id)
		return
	var tool = editor.tools[editor._tool_numbers.tool_object]
	var wanted: int = {
		"object_select": tool.Mode.SELECT, "object_place": tool.Mode.PLACE,
		"object_scatter": tool.Mode.SCATTER, "object_erase": tool.Mode.ERASE,
		"object_stairs": tool.Mode.STAIRS, "object_wall": tool.Mode.WALL, "object_prefab": tool.Mode.PREFAB, "object_along": tool.Mode.ALONG,
	}[id]
	_choosing_terrain = true
	if editor.tool_i != editor._tool_numbers.tool_object:
		editor._select_tool(editor._tool_numbers.tool_object)
	if tool.mode != wanted: tool._choose_mode(wanted)
	_choosing_terrain = false
	_show_tool(id)


# 「物を置く」道具のやり方から、道具箱の印を決める。
func _object_tool_id(script_id: String) -> String:
	if script_id == "tool_fort": return "fort"
	if script_id != "tool_object": return "object_place"
	var tool = editor.tools[editor._tool_numbers.tool_object]
	match tool.mode:
		tool.Mode.SELECT: return "object_select"
		tool.Mode.SCATTER: return "object_scatter"
		tool.Mode.ERASE: return "object_erase"
		tool.Mode.STAIRS: return "object_stairs"
		tool.Mode.WALL: return "object_wall"
		tool.Mode.PREFAB: return "object_prefab"
		tool.Mode.ALONG: return "object_along"
	return "object_place"


# パレットで選んだ物を置く物にする。選ぶ・消す道具の時は置く道具に切り替える。
func object_palette_selected(id: String) -> void:
	if editor.map == null or not editor.map.object_defs.has(id): return
	var tool = editor.tools[editor._tool_numbers.tool_object]
	tool.current = id
	tool.height = -1
	if editor.mode == "object" and (editor.tool_i != editor._tool_numbers.tool_object or tool.mode not in [tool.Mode.PLACE, tool.Mode.SCATTER, tool.Mode.LINE]):
		select_tool("object_place")
	elif editor.mode == "object":
		editor._select_tool(editor.tool_i)

