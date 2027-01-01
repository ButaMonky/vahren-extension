# 素材の道具：素材ライブラリに、自分の画像・コマ送りの絵・音を取り込む。
#   世界（共通・迫真戦記 など大きな分け方）を選び、そこに取り込む。新しい世界も作れる
#   物の画像：取り込むと、その世界のアトラス（1枚の大きな画像）に詰め直す。名前・分類・足元・通れるか・足場・高さを決める
#   コマ送りの絵：横に並んだ連続画像（pixelfx などで作ったもの）。コマ数と速さを決める。マップギミックの「コマ送りの絵」で使える
#   音：wav / ogg。マップギミックの「音」で使える
#   地形タイル：16 枚形式の PNG を取り込むか、模様の画像と型紙から作る。間違いを調べ、境目の見本を出す（TASK-009・010）
extends "res://scripts/editor/editor_tool.gd"

const Library := preload("res://scripts/library.gd")
const TilesetRes := preload("res://scripts/tileset.gd")
const TileLibrary := preload("res://scripts/editor/tile_library.gd")
const TileSheet := preload("res://scripts/tile_sheet.gd")
const NumberSlider := preload("number_slider.gd")
const FrameClipEditor := preload("frame_clip_editor.gd")
const ObjectImportAdjust := preload("object_import_adjust.gd")
const HISTORY_LIMIT := 200

var world := "共通"
var last_imported := ""     # #863：最後に取り込んだ物（「今すぐ置く」に使う）
var last_import_note := ""
var tab := 0                    # 0 物 1 コマ送りの絵 2 音 3 地形タイル
var selected := ""
var _queries := PackedStringArray(["", "", "", ""])
var _edit_history := {}
# 地形タイル（模様から作るときの設定と、見本の下の地形）
var make_stencil := "smooth"
var make_rim := Color(0, 0, 0, 0)
var make_rim_w := 1
var preview_under := "grass"
var last_message := ""


func _init() -> void:
	title = "素材"
	hint = "画像・コマ送りの絵・音を素材ライブラリに取り込む"
	key = KEY_L


func uses_brush() -> bool:
	return false


func _dir() -> String:
	return "%s/%s" % [Library.root_dir(), world]


func _lib() -> Dictionary:
	var lib := Library.load_world(world)
	if lib.is_empty():
		lib = {"format": "vahren-library", "version": 1, "world": world, "atlas": "atlas.png", "objects": {}, "anims": {}, "sounds": {}}
	for k in ["objects", "anims", "sounds"]:
		if not lib.has(k):
			lib[k] = {}
	return lib


func _stored_library(source_world := "") -> Dictionary:
	var target := world if source_world.is_empty() else source_world
	if not FileAccess.file_exists(Library.root_dir().path_join(target).path_join("library.json")):
		return {}
	return Library.load_world(target)


# 設定欄の値だけを記録する。取り込んだ画像や、その後ほかの場所で直した項目には触れない。
func _section_values(entry: Dictionary, keys: Array) -> Dictionary:
	var values := {}
	for key in keys:
		if entry.has(key):
			values[key] = entry[key]
	return values.duplicate(true)


func _record_edit(kind: String, id: String, keys: Array, before: Dictionary, after: Dictionary, source_world: String) -> void:
	if before == after:
		return
	if not _edit_history.has(source_world):
		_edit_history[source_world] = {"undo": [], "redo": []}
	var history: Dictionary = _edit_history[source_world]
	history.undo.append({"kind": kind, "id": id, "keys": keys, "before": before, "after": after})
	if history.undo.size() > HISTORY_LIMIT:
		history.undo.pop_front()
	history.redo.clear()


func _asset_entry(lib: Dictionary, kind: String, id: String) -> Variant:
	var group: Variant = lib.get(kind)
	if group is Dictionary:
		return group.get(id)
	return null


func _write_settings(lib: Dictionary, kind: String, source_world := "") -> String:
	var problem := TileLibrary._write(world if source_world.is_empty() else source_world, lib)
	if problem.is_empty():
		match kind:
			"anims": preload("res://scripts/map_anim_clip.gd").invalidate()
			"objects": editor.reload_library()
			"tiles": editor.reload_tileset()
	return problem


func _edit_settings(kind: String, id: String, shown: Dictionary, values: Dictionary, source_world := "") -> bool:
	var target := world if source_world.is_empty() else source_world
	var lib := _stored_library(target)
	var entry: Variant = _asset_entry(lib, kind, id)
	if not entry is Dictionary:
		_show("素材台帳を読み直せないか、素材「%s」が見つかりません" % id)
		return false
	var keys := values.keys()
	var before := _section_values(entry, keys)
	# 台帳のJSONは、整数の設定値も読み直すとfloatになる。
	var after: Dictionary = JSON.parse_string(JSON.stringify(values))
	if before == after:
		shown.merge(values, true)
		return true
	entry.merge(values, true)
	var problem := _write_settings(lib, kind, target)
	if not problem.is_empty():
		_show(problem)
		return false
	shown.merge(values, true)
	_record_edit(kind, id, keys, before, after, target)
	return true


func _save_number(field: NumberSlider, save: Callable) -> void:
	field.value_changed.connect(func(value: float) -> void:
		if not field.held: save.call(int(value)))
	field.released.connect(func() -> void: save.call(int(field.value)))


func undo_settings(redo: bool) -> void:
	var history: Dictionary = _edit_history.get(world, {})
	var source: Array = history.get("redo" if redo else "undo", [])
	if source.is_empty():
		_show("この世界に%s素材の設定はありません" % ("やり直す" if redo else "戻せる"))
		return
	var record: Dictionary = source.back()
	var lib := _stored_library()
	var entry: Variant = _asset_entry(lib, record.kind, record.id)
	if not entry is Dictionary:
		_show("素材台帳を読み直せないか、素材「%s」が見つかりません" % record.id)
		return
	var expected: Dictionary = record.before if redo else record.after
	if _section_values(entry, record.keys) != expected:
		_show("素材「%s」の設定が別の操作で変わりました" % record.id)
		return
	var values: Dictionary = record.after if redo else record.before
	for key in record.keys:
		if values.has(key):
			entry[key] = values[key]
		else:
			entry.erase(key)
	var problem := _write_settings(lib, record.kind)
	if not problem.is_empty():
		_show(problem)
		return
	source.pop_back()
	history["undo" if redo else "redo"].append(record)
	_show("素材「%s」の設定を%s" % [record.id, "やり直しました" if redo else "戻しました"])
	editor._select_tool(editor.tool_i)


func build_options(box: VBoxContainer) -> void:
	# 長い絶対パスは末尾だけ見せ、全体はツールチップで見られるようにする。
	var library_path := ProjectSettings.globalize_path(Library.root_dir())
	var parts := library_path.rstrip("/").split("/")
	var short := "…/" + "/".join(parts.slice(maxi(parts.size() - 2, 0))) if parts.size() > 2 else library_path
	var library_note: Label = editor.make_note("素材ライブラリ（%s）に、世界ごとに素材をまとめます。ここに入れた素材は、どの地図・どのシナリオからも使えます" % short)
	library_note.name = "AssetLibraryNote"
	library_note.tooltip_text = library_path
	library_note.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(library_note)
	var copy_path: Button = editor._button("場所をコピー", func() -> void:
		DisplayServer.clipboard_set(library_path)
		editor._message("素材ライブラリの場所をコピーしました"))
	copy_path.name = "CopyAssetLibraryPath"
	copy_path.tooltip_text = library_path
	box.add_child(copy_path)
	box.add_child(editor.make_label("世界"))
	var row := HBoxContainer.new()
	var ob := OptionButton.new()
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ws := Library.worlds()
	if not ws.has(world):
		ws.append(world)
	for i in ws.size():
		ob.add_item(ws[i])
		if ws[i] == world:
			ob.selected = i
	ob.item_selected.connect(func(i: int) -> void:
		world = ws[i]
		selected = ""
		editor._select_tool(editor.tool_i))
	row.add_child(ob)
	box.add_child(row)
	var nr := VBoxContainer.new()
	var ne := LineEdit.new()
	ne.placeholder_text = "新しい世界の名前"
	ne.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nr.add_child(ne)
	var create_world: Button = editor._button("作る", func() -> void:
		var n := ne.text.strip_edges()
		if n == "":
			return
		world = n
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_dir()))
		_save(_lib(), [])
		editor._select_tool(editor.tool_i))
	create_world.name = "AssetShelfCreateWorld"
	nr.add_child(create_world)
	box.add_child(nr)
	var tb := HBoxContainer.new()
	var g := ButtonGroup.new()
	for i in 4:
		var b := Button.new()
		b.name = "AssetShelfTab%d" % i
		b.text = ["物の画像", "コマ送り", "音", "地形タイル"][i]
		b.toggle_mode = true
		b.button_group = g
		b.button_pressed = i == tab
		b.pressed.connect(func() -> void:
			tab = i
			selected = ""
			editor._select_tool(editor.tool_i))
		tb.add_child(b)
	box.add_child(tb)
	var lib := _lib()
	var entries = lib.get(["objects", "anims", "sounds", "tiles"][tab], {})
	var defs: Dictionary = entries if entries is Dictionary else {}
	var search := LineEdit.new()
	search.name = "AssetShelfSearch"
	search.placeholder_text = "名前またはIDで検索"
	search.text = _queries[tab]
	box.add_child(search)
	var status := HBoxContainer.new()
	var count: Label = editor.make_label("")
	count.name = "AssetShelfSearchStatus"
	status.add_child(count)
	var clear_search := Button.new()
	clear_search.name = "AssetShelfClear"
	clear_search.text = "解除"
	clear_search.tooltip_text = "検索語を消して、このタブの素材をすべて表示"
	clear_search.disabled = search.text.is_empty()
	clear_search.pressed.connect(func() -> void:
		search.clear()
		search.grab_focus())
	status.add_child(clear_search)
	box.add_child(status)
	var list := ItemList.new()
	list.name = "AssetShelfList"
	list.custom_minimum_size = Vector2(0, 112)
	list.fixed_icon_size = Vector2i(24, 24)
	box.add_child(list)

	match tab:
		0:
			# #863：取り込む先の世界と、取り込んだ後どこに出るかを前後で知らせる。
			var into: Label = editor.make_note("取り込む先の世界：「%s」（上の「世界」で変えられます）。取り込んだ絵は、物の分類「取り込んだ物」になります。" % world)
			into.name = "AssetImportTarget"
			box.add_child(into)
			box.add_child(editor._button("＋ 画像を取り込む（PNG、いくつでも）", func() -> void: _ask_files(["*.png ; PNG 画像"], _import_objects)))
			if not last_imported.is_empty() and lib["objects"].has(last_imported):
				var done: Label = editor.make_note(last_import_note)
				done.name = "AssetImportDone"
				box.add_child(done)
				var place: Button = editor._button("今すぐ置く（物モードへ）", place_now.bind(last_imported))
				place.name = "AssetPlaceNow"
				box.add_child(place)
		1:
			box.add_child(editor._button("＋ 連番PNGを1つのアニメーションにする", func() -> void: _ask_files(["*.png ; 連番PNG"], _import_sequence)))
			box.add_child(editor._button("＋ コマ送りの絵を取り込む（横に並んだ PNG）", func() -> void: _ask_files(["*.png ; PNG 画像"], _import_anims)))
		2:
			box.add_child(editor._button("＋ 音を取り込む（wav / ogg）", func() -> void: _ask_files(["*.wav, *.ogg ; 音"], _import_sounds)))
		3:
			_tile_import_options(box)

	var details := VBoxContainer.new()
	details.name = "AssetShelfDetails"
	box.add_child(details)
	# 入力中は一覧だけを更新する。選択した素材の ID は、行番号や表示順と独立。
	var search_tab := tab
	var refresh := func() -> void:
		if list.is_inside_tree():
			_filter_assets(list, count, details, defs, search.text, search_tab)
	search.text_changed.connect(func(query: String) -> void:
		_queries[search_tab] = query
		clear_search.disabled = query.is_empty()
		refresh.call())
	list.item_selected.connect(func(index: int) -> void:
		selected = String(list.get_item_metadata(index))
		_show_asset_details(details, lib, defs, refresh, search_tab)
		details.show())
	_show_asset_details(details, lib, defs, refresh, search_tab)
	_filter_assets(list, count, details, defs, search.text, search_tab)


func _show_asset_details(details: VBoxContainer, lib: Dictionary, defs: Dictionary, refresh: Callable, asset_tab: int) -> void:
	for child in details.get_children():
		details.remove_child(child)
		child.queue_free()
	if not defs.has(selected):
		return
	details.add_child(HSeparator.new())
	var row := HBoxContainer.new()
	details.add_child(row)
	var title: Label = editor.make_label(_asset_display_name(defs[selected], selected))
	title.name = "AssetShelfTitle"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	var copy: Button = editor._button("IDをコピー", _copy_asset_id.bind(selected))
	copy.name = "AssetShelfCopyID"
	copy.tooltip_text = selected
	copy.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(copy)
	match asset_tab:
		0: _object_props(details, lib, selected, refresh)
		1: _animation_props(details, lib, selected)
		2: _sound_props(details, lib, selected)
		3: _tile_props(details, defs[selected], selected, refresh)


# 名前がない既存の素材も、従来のIDで見つけられるようにする。
func _asset_display_name(definition: Dictionary, id: String) -> String:
	var title := String(definition.get("name", "")).strip_edges()
	return id if title.is_empty() else title


# 別の素材を選び直しても、押したときに表示されていた素材のIDを写す。
func _copy_asset_id(id: String) -> void:
	DisplayServer.clipboard_set(id)
	_show("素材IDをコピーしました")


# 同名の判定は一覧全体で行うので、検索で一件になっても見分ける情報は残る。
func _filter_assets(list: ItemList, count: Label, details: VBoxContainer, defs: Dictionary, query: String, asset_tab: int) -> void:
	var needle := query.strip_edges().to_lower()
	var names := {}
	for id: String in defs:
		var key := _asset_display_name(defs[id], id).to_lower()
		names[key] = int(names.get(key, 0)) + 1
	list.clear()
	var show_details := false
	for id: String in defs:
		var title_text := _asset_display_name(defs[id], id)
		var key := title_text.to_lower()
		if not needle.is_empty() and not key.contains(needle) and not id.to_lower().contains(needle):
			continue
		var label := "%s（%s）" % [title_text, id] if names[key] > 1 and title_text != id else title_text
		var icon: Texture2D
		if asset_tab == 0 and editor.map.object_defs.has(id):
			icon = editor.object_icon(id)
		var index := list.add_item(label, icon)
		list.set_item_metadata(index, id)
		list.set_item_tooltip(index, "%s\nID：%s" % [title_text, id])
		if id == selected:
			list.select(index)
			show_details = true
			var title := details.find_child("AssetShelfTitle", true, false) as Label
			if title != null:
				title.text = title_text
	list.visible = list.item_count > 0
	count.text = "%d / %d 件" % [list.item_count, defs.size()]
	if list.item_count == 0:
		count.text += " · 素材がありません" if needle.is_empty() else " · 該当なし"
	details.visible = show_details


func _ask_files(filters: Array, cb: Callable) -> void:
	var d := FileDialog.new()
	d.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	d.access = FileDialog.ACCESS_FILESYSTEM
	d.filters = PackedStringArray(filters)
	d.use_native_dialog = true
	d.title = "取り込むファイルを選ぶ"
	d.files_selected.connect(func(ps: PackedStringArray) -> void:
		cb.call(ps)
		d.queue_free())
	d.canceled.connect(d.queue_free)
	editor._ui.add_child(d)
	d.popup_centered(Vector2i(900, 600))


# ---------- 物の画像 ----------
func _object_props(box: VBoxContainer, lib: Dictionary, id: String, refresh: Callable) -> void:
	var def: Dictionary = lib["objects"][id]
	var save := func(values: Dictionary) -> bool: return _edit_settings("objects", id, def, values)
	var add_line := func(label: String, ctrl: Control) -> void:
		var r := HBoxContainer.new()
		var l: Label = editor.make_label(label)
		l.custom_minimum_size = Vector2(96, 0)
		r.add_child(l)
		ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(ctrl)
		box.add_child(r)
	var ne := LineEdit.new()
	ne.name = "AssetShelfObjectName"
	ne.text = String(def.get("name", id))
	ne.text_submitted.connect(func(t: String) -> void:
		ne.release_focus()
		if save.call({"name": t}): refresh.call())
	add_line.call("名前", ne)
	var ce := LineEdit.new()
	ce.name = "AssetShelfObjectCategory"
	ce.text = String(def.get("category", "取り込んだ物"))
	ce.text_submitted.connect(func(t: String) -> void:
		ce.release_focus()
		save.call({"category": t}))
	add_line.call("分類", ce)
	if def.has("block"):
		box.add_child(editor.make_note("この物は高さに合わせて絵を作る「箱の物」です（色・模様は library.json で変えられます）"))
	else:
		var fx := preload("number_slider.gd").new()
		fx.name = "AssetShelfFootX"
		fx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fx.custom_minimum_size.x = 80
		fx.max_value = 999
		fx.value = float(def["foot"][0])
		var fy := preload("number_slider.gd").new()
		fy.name = "AssetShelfFootY"
		fy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fy.custom_minimum_size.x = 80
		fy.max_value = 999
		fy.value = float(def["foot"][1])
		_save_number(fx, func(v: int) -> void: save.call({"foot": [v, def.foot[1]]}))
		_save_number(fy, func(v: int) -> void: save.call({"foot": [def.foot[0], v]}))
		box.add_child(editor.make_label("足元の点（ピクセル）"))
		add_line.call("左から", fx)
		add_line.call("上から", fy)
		box.add_child(editor.make_note("足元の点：絵の中で、土台（マスのひし形）の中心に来る点（左上から何ピクセル）"))
	var sw := preload("number_slider.gd").new()
	sw.name = "AssetShelfOccupiedWidth"
	sw.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sw.custom_minimum_size.x = 80
	sw.min_value = 1
	sw.max_value = 8
	var sh := preload("number_slider.gd").new()
	sh.name = "AssetShelfOccupiedDepth"
	sh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sh.custom_minimum_size.x = 80
	sh.min_value = 1
	sh.max_value = 8
	var cells: Array = def.get("cells", [[0, 0]])
	var mx := 0
	var my := 0
	for c in cells:
		mx = maxi(mx, int(c[0]))
		my = maxi(my, int(c[1]))
	sw.value = mx + 1
	sh.value = my + 1
	var set_cells := func(_value: int) -> void:
		var cs: Array = []
		for y in int(sh.value):
			for x in int(sw.value):
				cs.append([x, y])
		save.call({"cells": cs, "anchor": [sw.value / 2.0, sh.value / 2.0]})
	_save_number(sw, set_cells)
	_save_number(sh, set_cells)
	box.add_child(editor.make_label("占めるマス"))
	add_line.call("横幅", sw)
	add_line.call("奥行き", sh)
	var pc := CheckBox.new()
	pc.text = "地面を歩いて通れる"
	pc.button_pressed = bool(def.get("passable", true))
	pc.toggled.connect(func(on: bool) -> void: save.call({"passable": on}))
	box.add_child(pc)
	var wc := CheckBox.new()
	wc.text = "足場（上に乗れる）"
	wc.button_pressed = bool(def.get("walkable", false))
	wc.toggled.connect(func(on: bool) -> void: save.call({"walkable": on}))
	box.add_child(wc)
	var hs := preload("number_slider.gd").new()
	hs.max_value = 120
	hs.value = float(def.get("height", 0))
	_save_number(hs, func(v: int) -> void: save.call({"height": v}))
	add_line.call("上の面の高さ", hs)
	var ac := CheckBox.new()
	ac.text = "置くときに高さを変えられる"
	ac.button_pressed = bool(def.get("adjustable", false))
	ac.toggled.connect(func(on: bool) -> void: save.call({"adjustable": on}))
	box.add_child(ac)
	box.add_child(editor._button("この物をライブラリから消す", func() -> void:
		lib["objects"].erase(id)
		selected = ""
		_save(lib, [])
		editor.reload_library()
		editor._select_tool(editor.tool_i)))


func _import_objects(paths: PackedStringArray) -> void:
	var lib := _lib()
	var fresh: Array = []
	var next_selected := selected
	for p in paths:
		var img := Image.load_from_file(p)
		if img == null:
			continue
		img.convert(Image.FORMAT_RGBA8)
		var used := img.get_used_rect()
		if not used.has_area():
			continue
		img = img.get_region(used)
		var id := _unique_id(String(p.get_file().get_basename()), lib["objects"])
		var settings := estimate_object(img.get_size())
		settings.merge({"name": p.get_file().get_basename(), "category": "取り込んだ物"})
		lib["objects"][id] = settings
		fresh.append([id, img])
		next_selected = id
	if fresh.is_empty():
		_show("取り込めるPNG画像がありませんでした")
		return
	if not _save(lib, fresh):
		return
	selected = next_selected
	last_imported = next_selected
	last_import_note = "PNG画像を%d枚、世界「%s」に取り込みました。物モードのパレットに足すと置けます（分類「取り込んだ物」）。" % [fresh.size(), world]
	editor.reload_library()
	editor._select_tool(editor.tool_i)
	_show(last_import_note)
	var adjustment := ObjectImportAdjust.new()
	editor.add_child(adjustment)
	adjustment.open(fresh, lib.objects, world, _save_import_adjustments.bind(world))


# 絵の幅から占有マス、足元の点、通行の初期値を見積もる（#1065）。
static func estimate_object(size: Vector2i) -> Dictionary:
	var n := clampi(roundi(size.x / 32.0), 1, 8)
	var cells: Array = []
	for y in n:
		for x in n:
			cells.append([x, y])
	var lift := clampi(roundi(size.x / 4.0), 2, n * 8 + 2)
	var values := {"foot": [size.x / 2, maxi(size.y - lift, 0)], "cells": cells, "passable": n < 2}
	if n > 1:
		values["anchor"] = [n / 2.0, n / 2.0]
	return values


# 最新の台帳に調整分をまとめて書く。他の操作で変わった設定は上書きしない。
func _save_import_adjustments(drafts: Dictionary, source_world: String) -> String:
	var lib := _stored_library(source_world)
	var edits: Array[Dictionary] = []
	for id: String in drafts:
		var draft: Dictionary = drafts[id]
		var keys: Array = draft.changes.keys()
		if keys.is_empty():
			continue
		var entry: Variant = _asset_entry(lib, "objects", id)
		var initial: Dictionary = JSON.parse_string(JSON.stringify(draft.initial))
		var after: Dictionary = JSON.parse_string(JSON.stringify(draft.changes))
		var before := _section_values(initial, keys)
		if not entry is Dictionary or _section_values(entry, keys) != before:
			return "素材「%s」の設定が別の操作で変わりました。素材一覧から設定を開き直してください。" % id
		entry.merge(after, true)
		edits.append({"id": id, "keys": keys, "before": before, "after": after})
	if edits.is_empty():
		return ""
	var problem := _write_settings(lib, "objects", source_world)
	if not problem.is_empty():
		return problem
	for edit in edits:
		_record_edit("objects", edit.id, edit.keys, edit.before, edit.after, source_world)
	editor._select_tool(editor.tool_i)
	_show("取り込んだ物の設定を保存しました")
	return ""


# #863：取り込んだ物を物モードのパレットに足して選び、すぐ置けるようにする。
func place_now(id: String) -> void:
	editor.set_mode("object")
	var palette = editor._height_ui.object_palette
	palette.sync_world(editor)  # 取り込んだ直後の定義を読み直してから足す
	palette.add(id)
	var tool = editor.tools[editor._tool_numbers.tool_object]
	tool.current = id
	editor._select_tool(editor._tool_numbers.tool_object)
	editor._message("「%s」を選びました。地図をクリックすると置けます。" % String(editor.map.object_defs.get(id, {}).get("name", id)))


func _unique_id(base: String, used: Dictionary) -> String:
	var b := base.strip_edges().replace(" ", "_")
	if b == "":
		b = "item"
	var id := b
	var i := 2
	while used.has(id) or editor.map.object_defs.has(id):
		id = "%s_%d" % [b, i]
		i += 1
	return id


# 新しい画像を確定した後で台帳を差し替える。途中で終了しても旧台帳が旧画像を開ける。
func _save(lib: Dictionary, fresh: Array) -> bool:
	var draft := lib.duplicate(true)
	var problem := ""
	if not fresh.is_empty():
		problem = _extend_object_atlas(draft, fresh)
	if problem.is_empty():
		problem = TileLibrary._write(world, draft, Library.root_dir())
	if not problem.is_empty():
		_show(problem)
		return false
	preload("res://scripts/map_anim_clip.gd").invalidate()
	return true


# 既存の物と連結画像は位置を維持し、今回の画像だけを空いている帯へまとめる。
func _extend_object_atlas(lib: Dictionary, fresh: Array) -> String:
	var dir := ProjectSettings.globalize_path(_dir())
	if DirAccess.make_dir_recursive_absolute(dir) != OK:
		return "素材の保存先を作れませんでした"
	var source := dir.path_join(String(lib.get("atlas", "atlas.png")))
	var prior: Image = null
	if FileAccess.file_exists(source):
		prior = Image.load_from_file(source)
		if prior == null or prior.is_empty():
			return "登録済みの物の画像シートを開けませんでした"
	for def: Dictionary in lib.objects.values():
		if def.has("atlas") and not _atlas_contains(prior, def.atlas):
			return "登録済みの物の画像の位置を確認してください"
		for link: Variant in def.get("links", {}).values():
			if link is Array and not _atlas_contains(prior, link):
				return "登録済みの連結画像の位置を確認してください"

	var old_size := prior.get_size() if prior != null else Vector2i.ZERO
	var width := maxi(512, old_size.x)
	for row: Array in fresh:
		width = maxi(width, (row[1] as Image).get_width())
	# 画像の背が高い順で詰め、同じ取り込みでの余白を減らす。
	var rows := fresh.duplicate()
	rows.sort_custom(func(a, b): return (a[1] as Image).get_height() > (b[1] as Image).get_height())
	var position := Vector2i(0, old_size.y + 1 if old_size.y > 0 else 0)
	var row_height := 0
	var placements := {}
	for row: Array in rows:
		var image: Image = row[1]
		if position.x + image.get_width() > width:
			position = Vector2i(0, position.y + row_height + 1)
			row_height = 0
		placements[row[0]] = position
		position.x += image.get_width() + 1
		row_height = maxi(row_height, image.get_height())
	var height := position.y + row_height
	if width > 16384 or height > 16384:
		return "物の画像シートが16384ピクセルを超えます"
	var sheet := Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
	if prior != null:
		prior.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(prior, Rect2i(Vector2i.ZERO, old_size), Vector2i.ZERO)
	for row: Array in rows:
		var image: Image = row[1]
		var at: Vector2i = placements[row[0]]
		sheet.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), at)
		lib.objects[row[0]].atlas = [at.x, at.y, image.get_width(), image.get_height()]

	# 新しい名前なので、保存失敗時でも開いている別の作業の画像には触れない。
	var atlas_name := "atlas-%s.png" % Crypto.new().generate_random_bytes(16).hex_encode()
	if sheet.save_png(dir.path_join(atlas_name)) != OK:
		return "物の画像シートを保存できませんでした"
	lib.atlas = atlas_name
	return ""


# 地図から読める矩形が、新しいシートにも同じ位置で残ることを確認する。
static func _atlas_contains(sheet: Image, region: Variant) -> bool:
	if sheet == null or not region is Array or region.size() != 4:
		return false
	var rect := Rect2i(int(region[0]), int(region[1]), int(region[2]), int(region[3]))
	return rect.has_area() and Rect2i(Vector2i.ZERO, sheet.get_size()).encloses(rect)


# ---------- コマ送りの絵 ----------
func _animation_props(box: VBoxContainer, lib: Dictionary, id: String) -> void:
	var anim: Dictionary = lib["anims"][id]
	var r := HBoxContainer.new()
	r.add_child(editor.make_label("コマ数"))
	if anim.has("sequence"):
		r.add_child(editor.make_label(str(anim.sequence.size())))
	else:
		var fs := preload("number_slider.gd").new()
		fs.min_value = 1
		fs.max_value = 128
		fs.value = float(anim.get("frames", 1))
		_save_number(fs, func(v: int) -> void: _edit_settings("anims", id, anim, {"frames": v}))
		r.add_child(fs)
	r.add_child(editor.make_label("1秒のコマ"))
	var fp := preload("number_slider.gd").new()
	fp.name = "AssetShelfAnimationFPS"
	fp.min_value = 1
	fp.max_value = 60
	fp.value = float(anim.get("fps", 12))
	_save_number(fp, func(v: int) -> void: _edit_settings("anims", id, anim, {"fps": v}))
	r.add_child(fp)
	box.add_child(r)
	var clip_edit: Button = editor._button("コマと区間を編集…", open_frame_clip.bind(world, id))
	clip_edit.name = "AssetFrameClipEdit"
	box.add_child(clip_edit)
	box.add_child(editor._button("このコマ送りを消す", func() -> void:
		lib["anims"].erase(id)
		selected = ""
		_save(lib, [])
		editor._select_tool(editor.tool_i)))


# どちらの制作画面から開いても、選んだ世界の同じ素材台帳で保存する。
func open_frame_clip(source_world: String, id: String, after_save := Callable()) -> void:
	if not Library.worlds().has(source_world):
		_show("素材の世界が見つかりません")
		return
	var entry: Variant = _asset_entry(_stored_library(source_world), "anims", id)
	if not entry is Dictionary or not _clip_sources_valid(entry):
		_show("コマ送りのPNGの指定を確認してください　" + id)
		return
	var art := Library._read_anim(entry, source_world, Library.root_dir(), true)
	if art.is_empty():
		_show("コマ送りのPNGを開けません　" + id)
		return
	var window := FrameClipEditor.new()
	editor.add_child(window)
	window.setup(id, art, _save_frame_clip.bind(source_world, id, entry, after_save),
		_copy_frame_clip.bind(source_world, id, entry, after_save))
	window.popup_centered(Vector2i(920, 600))


# 台帳の画像の指定は同じ世界に含まれるPNGだけを開く。
func _clip_sources_valid(entry: Dictionary) -> bool:
	var sources: Variant = entry.get("sequence", [entry.get("image", "")])
	if not sources is Array or sources.is_empty(): return false
	for source: Variant in sources:
		if not source is String: return false
		var path: String = source.trim_prefix("./")
		if path.is_empty() or path.begins_with("/") or path.begins_with(".") or path.contains(":"):
			return false
		if path.contains(String.chr(92)) or path != path.simplify_path() or path.get_extension().to_lower() != "png":
			return false
	return true


# 同じ項目や画像の指定が他の操作で変わった場合は、開き直しを案内する。
func _current_frame_entry(lib: Dictionary, id: String, original: Dictionary, changes: Dictionary) -> Dictionary:
	var entry: Variant = _asset_entry(lib, "anims", id)
	if not entry is Dictionary:
		return {}
	var keys := ["sequence", "image", "frames", "fps", "foot"]
	keys.append_array(changes.keys())
	return entry if _section_values(entry, keys) == _section_values(original, keys) else {}


func _save_frame_clip(changes: Dictionary, source_world: String, id: String, original: Dictionary, done: Callable) -> String:
	if _current_frame_entry(_stored_library(source_world), id, original, changes).is_empty():
		return "素材が変更されたため、編集窓を開き直してください"
	if not _edit_settings("anims", id, original, changes, source_world):
		return last_message
	_after_frame_clip(id, done)
	return ""


# 画像は既存の参照を保ち、時間や区間を直せる別の素材IDを作る。
func _copy_frame_clip(changes: Dictionary, source_world: String, id: String, original: Dictionary, done: Callable) -> String:
	var lib := _stored_library(source_world)
	var current := _current_frame_entry(lib, id, original, changes)
	if current.is_empty():
		return "素材が変更されたため、編集窓を開き直してください"
	var used := {}
	for place: String in Library.worlds():
		used.merge(Library.load_world(place).get("anims", {}))
	var fresh_id := _unique_id(id + "_copy", used)
	var clip := current.duplicate(true)
	clip.name = String(current.get("name", id)) + "の複製"
	clip.merge(changes, true)
	lib.anims[fresh_id] = clip
	var problem := _write_settings(lib, "anims", source_world)
	if problem.is_empty():
		_after_frame_clip(fresh_id, done)
	return problem


func _after_frame_clip(id: String, done: Callable) -> void:
	if done.is_valid():
		done.call(id)
	elif editor.mode == "assets":
		selected = id
		editor._select_tool(editor.tool_i)

func _sound_props(box: VBoxContainer, lib: Dictionary, id: String) -> void:
	var remove: Button = editor._button("この音を消す", func() -> void:
		lib["sounds"].erase(id)
		selected = ""
		_save(lib, [])
		editor._select_tool(editor.tool_i))
	remove.name = "AssetShelfSoundRemove"
	box.add_child(remove)


# 選んだ複数ファイルを名前の数値順に1本にする。取り込み先だけにシートを保存する。
static func import_sequence(paths:PackedStringArray, target_world:String, root:=Library.ROOT) -> String:
	if paths.size()<2: return "同じ寸法のPNGを2枚以上選んでください"
	var files:Array[String]=[]
	files.assign(paths)
	files.sort_custom(func(a:String,b:String)->bool: return a.get_file().naturalnocasecmp_to(b.get_file())<0)
	var images:Array[Image]=[]
	for path in files:
		var image:=Image.new()
		if image.load_png_from_buffer(FileAccess.get_file_as_bytes(path))!=OK:
			return "PNGを読めません：" + path.get_file()
		image.convert(Image.FORMAT_RGBA8)
		images.append(image)
	var sheet:=Library.join_frames(images)
	if sheet==null: return "全コマの寸法をそろえ、合計幅を16384ピクセル以内にしてください"
	var lib:=TileLibrary.load_lib(target_world,root)
	if not lib.get("anims") is Dictionary: lib["anims"]={}
	var stem:=files[0].get_file().get_basename()
	var suffix:=RegEx.new()
	suffix.compile("[ _-]*[0-9]+$")
	var base:=suffix.sub(stem,"")
	if base.is_empty(): base="animation"
	var dir:=ProjectSettings.globalize_path(root.path_join(target_world))
	if DirAccess.make_dir_recursive_absolute(dir.path_join("anims"))!=OK: return "保存先を作れません"
	var id:=base
	var next:=2
	while lib.anims.has(id) or FileAccess.file_exists(dir.path_join("anims/"+id+".png")):
		id=base+"_"+str(next)
		next+=1
	var file:="anims/"+id+".png"
	var dest:=dir.path_join(file)
	if sheet.save_png(dest)!=OK: return "コマを保存できません"
	var size:=images[0].get_size()
	lib.anims[id]={"name":id,"image":file,"frames":images.size(),"fps":12,"foot":[size.x/2,size.y-1]}
	var error:=TileLibrary._write(target_world,lib,root)
	if not error.is_empty(): DirAccess.remove_absolute(dest)
	return error


func _import_sequence(paths:PackedStringArray) -> void:
	var error:=import_sequence(paths,world)
	if not error.is_empty():
		editor._message(error)
		return
	preload("res://scripts/map_anim_clip.gd").invalidate()
	editor._select_tool(editor.tool_i)
	editor._message("%d枚を名前の順に取り込みました" % paths.size())


func _import_anims(paths: PackedStringArray) -> void:
	var lib := _lib()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_dir() + "/anims"))
	for p in paths:
		var img := Image.load_from_file(p)
		if img == null:
			continue
		var id := _unique_id(String(p.get_file().get_basename()), lib["anims"])
		var file := "anims/%s.png" % id
		img.save_png(ProjectSettings.globalize_path("%s/%s" % [_dir(), file]))
		# コマ数の見当：正方形のコマが横に並んでいるとみなす
		var frames := maxi(1, img.get_width() / maxi(1, img.get_height()))
		# Exact square-frame strips share the default foot of numbered PNG imports.
		var square_strip := frames > 1 and img.get_height() >= 2 and img.get_width() == frames * img.get_height()
		var foot_y := img.get_height() - (1 if square_strip else 2)
		lib["anims"][id] = {"name": p.get_file().get_basename(), "image": file, "frames": frames, "fps": 12,
			"foot": [img.get_height() / 2, foot_y]}
	_save(lib, [])
	editor._select_tool(editor.tool_i)


# ---------- 音 ----------
func _import_sounds(paths: PackedStringArray) -> void:
	var lib := _lib()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_dir() + "/sounds"))
	for p in paths:
		var id := _unique_id(String(p.get_file().get_basename()), lib["sounds"])
		var file := "sounds/%s.%s" % [id, p.get_extension().to_lower()]
		DirAccess.copy_absolute(p, ProjectSettings.globalize_path("%s/%s" % [_dir(), file]))
		lib["sounds"][id] = {"name": p.get_file().get_basename(), "file": file}
	_save(lib, [])
	editor._select_tool(editor.tool_i)


# ---------- 地形タイル ----------
func _tile_import_options(box: VBoxContainer) -> void:
	box.add_child(editor.make_note("地形タイルは 16 枚形式（横 4 × 縦 4 枚、1 枚 32×16、全体 128×64）の PNG です。地形の種類と同じ名前にすると、その地形をこの絵で描きます"))
	box.add_child(editor._button("＋ 16 枚形式の PNG を取り込む", func() -> void:
		_ask_files(["*.png ; PNG 画像"], func(ps: PackedStringArray) -> void:
			for p in ps:
				_show(import_tile(p))
			editor._select_tool(editor.tool_i))))
	box.add_child(editor.make_label("模様の画像から作る"))
	var sb := OptionButton.new()
	for k in TileSheet.STENCILS.size():
		sb.add_item("型紙：" + TileSheet.STENCIL_NAMES[k])
		if TileSheet.STENCILS[k] == make_stencil:
			sb.selected = k
	sb.item_selected.connect(func(k: int) -> void: make_stencil = TileSheet.STENCILS[k])
	box.add_child(sb)
	var rr := HBoxContainer.new()
	rr.add_child(editor.make_label("縁の色"))
	var cp := ColorPickerButton.new()
	cp.color = make_rim
	cp.custom_minimum_size = Vector2(48, 28)
	cp.color_changed.connect(func(c: Color) -> void: make_rim = c)
	rr.add_child(cp)
	rr.add_child(editor.make_label("太さ"))
	var ws: SpinBox = editor._spin(0, 3, make_rim_w)
	ws.value_changed.connect(func(v: float) -> void: make_rim_w = int(v))
	rr.add_child(ws)
	box.add_child(rr)
	box.add_child(editor.make_note("縁の色を透明にすると縁なし。模様の画像は、くり返してもつなぎ目が目立たない絵にしてください"))
	box.add_child(editor._button("＋ 模様の画像を選んで作る", func() -> void:
		_ask_files(["*.png ; PNG 画像"], func(ps: PackedStringArray) -> void:
			for p in ps:
				_show(make_tile(p))
			editor._select_tool(editor.tool_i))))
	if last_message != "":
		box.add_child(editor.make_note(last_message))


func _tile_props(box: VBoxContainer, t: Dictionary, id: String, refresh: Callable) -> void:
	var ne := LineEdit.new()
	ne.name = "AssetShelfTileName"
	ne.text = String(t.get("name", id))
	ne.text_submitted.connect(func(v: String) -> void:
		ne.release_focus()
		var error := set_tile(id, "name", v)
		_show(error)
		if error.is_empty():
			t["name"] = v.strip_edges()
			refresh.call())
	box.add_child(editor.make_label("名前"))
	box.add_child(ne)
	var lq := CheckBox.new()
	lq.text = "水面のように平らな液体（水・マグマなど）"
	lq.button_pressed = bool(t.get("liquid", false))
	lq.toggled.connect(func(v: bool) -> void: _show(set_tile(id, "liquid", v)))
	box.add_child(lq)
	box.add_child(editor.make_label("重なり順（この層のすぐ上に置く）"))
	var ab := OptionButton.new()
	ab.add_item("いちばん上")
	var layers: Array[String] = editor.tileset.layer_ids
	for k in layers.size():
		if layers[k] == id:
			continue
		ab.add_item(layers[k])
		if layers[k] == String(t.get("above", "")):
			ab.selected = ab.item_count - 1
	ab.item_selected.connect(func(k: int) -> void: _show(set_tile(id, "above", "" if k == 0 else ab.get_item_text(k))))
	box.add_child(ab)
	box.add_child(editor.make_label("この絵で描く地形（, で区切る。同じ名前の地形は書かなくてよい）"))
	var te := LineEdit.new()
	te.text = ", ".join(PackedStringArray(t.get("terrains", [])))
	te.text_submitted.connect(func(v: String) -> void:
		te.release_focus()
		_show(set_tile(id, "terrains", Array(v.split(",", false)))))
	box.add_child(te)
	var img := TilesetRes.load_png("%s/%s" % [TileLibrary.dir_of(world), String(t["image"])])
	for p in TileSheet.check(img):
		box.add_child(editor.make_note("⚠ " + p))
	box.add_child(editor.make_label("並び（0〜15 番）"))
	var tr := TextureRect.new()
	tr.texture = ImageTexture.create_from_image(_scaled(img, 2))
	tr.stretch_mode = TextureRect.STRETCH_KEEP
	box.add_child(tr)
	var ur := HBoxContainer.new()
	ur.add_child(editor.make_label("境目の見本　下の地形"))
	var ub := OptionButton.new()
	for k in layers.size():
		ub.add_item(layers[k])
		if layers[k] == preview_under:
			ub.selected = k
	ub.item_selected.connect(func(k: int) -> void:
		preview_under = layers[k]
		editor._select_tool(editor.tool_i))
	ur.add_child(ub)
	box.add_child(ur)
	var pv := TextureRect.new()
	pv.texture = ImageTexture.create_from_image(_scaled(preview_image(id), 2))
	pv.stretch_mode = TextureRect.STRETCH_KEEP
	box.add_child(pv)
	box.add_child(editor._button("このタイルを消す", func() -> void:
		_show(remove_tile(id))
		editor._select_tool(editor.tool_i)))


func _scaled(img: Image, k: int) -> Image:
	var c := img.duplicate() as Image
	c.resize(img.get_width() * k, img.get_height() * k, Image.INTERPOLATE_NEAREST)
	return c


func _show(msg: String) -> void:
	last_message = msg if msg != "" else "できました"
	if msg != "":
		editor._message(msg)


# 取り込み（ファイル名から名前を作る）。うまくいけば "" で、そのタイルを選ぶ
func import_tile(path: String, id: String = "") -> String:
	if id == "":
		id = tile_id_from(path)
	var err := TileLibrary.import_png(world, id, path)
	return _after_add(id, err)


# 模様の画像から作る（型紙・縁は make_stencil・make_rim・make_rim_w）
func make_tile(pattern_path: String, id: String = "") -> String:
	var real := ProjectSettings.globalize_path(pattern_path) if pattern_path.begins_with("res://") or pattern_path.begins_with("user://") else pattern_path
	var pat := Image.load_from_file(real) if FileAccess.file_exists(real) else null
	if pat == null or pat.is_empty():
		return "画像が読めません：%s" % pattern_path
	if id == "":
		id = tile_id_from(pattern_path)
	var sheet := TileSheet.make(pat, make_stencil, make_rim, make_rim_w)
	return _after_add(id, TileLibrary.add_image(world, id, sheet))


func set_tile(id: String, key: String, value) -> String:
	var entry: Variant = _asset_entry(_stored_library(), "tiles", id)
	if not entry is Dictionary:
		return "素材台帳を読み直せないか、地形タイル「%s」が見つかりません" % id
	var before := _section_values(entry, [key])
	var err := TileLibrary.set_field(world, id, key, value)
	if err == "":
		var after: Variant = _asset_entry(_stored_library(), "tiles", id)
		if after is Dictionary:
			_record_edit("tiles", id, [key], before, _section_values(after, [key]), world)
		editor.reload_tileset()
	return err


func remove_tile(id: String) -> String:
	var err := TileLibrary.remove(world, id)
	if err == "":
		if selected == id:
			selected = ""
		editor.reload_tileset()
	return err


func _after_add(id: String, err: String) -> String:
	if err == "":
		selected = id
		editor.reload_tileset()
	return err


# ファイル名から、使える名前（英小文字・数字・_）を作る
static func tile_id_from(path: String) -> String:
	var base := path.get_file().get_basename().to_lower()
	var out := ""
	for ch in base:
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_":
			out += ch
		else:
			out += "_"
	if out == "" or not (out[0] >= "a" and out[0] <= "z"):
		out = "tile_" + out
	return out


# 境目の見本（下の地形は preview_under）
func preview_image(id: String) -> Image:
	var t: Dictionary = TileLibrary.tiles_of(world).get(id, {})
	if t.is_empty():
		return Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	var img := TilesetRes.load_png("%s/%s" % [TileLibrary.dir_of(world), String(t["image"])])
	var under: Image = null
	var k: int = editor.tileset.layer_ids.find(preview_under)
	if k >= 0 and k < editor.tileset.layer_tiles.size():
		var sheet := Image.create_empty(128, 64, false, Image.FORMAT_RGBA8)
		for b in 16:
			sheet.blit_rect(editor.tileset.layer_tiles[k][b], Rect2i(0, 0, 32, 16), Vector2i((b % 4) * 32, (b / 4) * 16))
		under = sheet
	return TileSheet.preview(img, under)
