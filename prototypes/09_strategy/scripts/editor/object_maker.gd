# 「物を作る」タブ。素材ライブラリの世界ごとに、物（木・家・城壁など）の中身を作る・直す。
#   左：物の一覧（分類ごと・検索）と 新規・複製・削除
#   真ん中：下見（足元のマスと高さ、物の絵）
#   右：中身（名前・分類・絵・足元の形・高さ・足場・通れるか・向き・体力・壊れた後・壊れる動き）
# 保存先は <素材ライブラリ>/<世界>/library.json の "objects"。同じ ID なら後の世界が勝つ（library.gd と同じ）。
# 地図のマスには描き込まない。保存すると地図の物の定義を読み直す。
extends VBoxContainer

const Library := preload("res://scripts/library.gd")
const TilesetRes := preload("res://scripts/tileset.gd")
const FrameClipEditor := preload("frame_clip_editor.gd")
const Structures := preload("res://scripts/structures.gd")
const BlockArt := preload("res://scripts/block_art.gd")
const DecalArt := preload("res://scripts/decal_art.gd")
const GRID := 6

var editor
var root := Library.ROOT
var world := "共通"
var selected_id := ""
var draft: Dictionary = {}
var _original: Dictionary = {}
var _new := false
var _source_id := ""            # 複製した元（絵の下見に使う）
var _library: Dictionary = {}   # 開いている世界の library.json
var _worlds := OptionButton.new()
var _search := LineEdit.new()
var _tree := Tree.new()
var _form := VBoxContainer.new()
var _preview := ObjectPreview.new()
var _message := Label.new()
var _save := Button.new()
var _delete := ConfirmationDialog.new()
var _discard := ConfirmationDialog.new()
var _image_dialog := FileDialog.new()
var _link_dialog := FileDialog.new()
var _link_target := 0
var _next := Callable()
var _rebuilding := false


# 足元のマスと高さ、物の絵を斜めから見た形で描く。
class ObjectPreview extends Control:
	var maker
	const CELL := Vector2(32, 16)
	func _draw() -> void:
		if maker == null: return
		var z := 3.0
		var origin := Vector2(size.x * 0.5, size.y * 0.35)
		var cells: Array = maker.draft.get("cells", [[0, 0]])
		var filled := {}
		for c in cells: filled[Vector2i(int(c[0]), int(c[1]))] = true
		for y in maker.GRID:
			for x in maker.GRID:
				var p := origin + Vector2((x - y) * CELL.x * 0.5, (x + y) * CELL.y * 0.5) * z
				var pts := PackedVector2Array([p, p + Vector2(CELL.x * 0.5, CELL.y * 0.5) * z, p + Vector2(0, CELL.y) * z, p + Vector2(-CELL.x * 0.5, CELL.y * 0.5) * z])
				draw_colored_polygon(pts, Color("#7cb06a") if filled.has(Vector2i(x, y)) else Color("#3d4a3a"))
				pts.append(pts[0])
				draw_polyline(pts, Color(0, 0, 0, 0.35), 1.0)
		var img: Texture2D = maker.preview_texture()
		if img != null:
			var foot: Array = maker.draft.get("foot", [img.get_width() * 0.5, img.get_height()])
			if maker.draft.has("block"): foot = [maker.block_foot.x, maker.block_foot.y]
			# anchor は足元の点が来るマスの中の位置（マス単位。省略なら置いたマスの真ん中）。
			var an: Array = maker.draft.get("anchor", [0.5, 0.5])
			var ax := float(an[0])
			var ay := float(an[1])
			var anchor := origin + Vector2((ax - ay) * CELL.x * 0.5, (ax + ay) * CELL.y * 0.5) * z
			var at := anchor - Vector2(float(foot[0]), float(foot[1])) * z
			draw_texture_rect(img, Rect2(at, img.get_size() * z), false)
		var h := int(maker.draft.get("height", 0))
		var font := get_theme_default_font()
		draw_string(font, Vector2(12, size.y - 16), "高さ %d（%d px）・占めるマス %d" % [h, h * 2, cells.size()], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("#d8dee4"))


func setup(ed) -> void:
	editor = ed
	root = ed.get("object_library_root") if ed.get("object_library_root") != null else Library.ROOT
	name = "ObjectMaker"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var bar := HBoxContainer.new()
	add_child(bar)
	bar.add_child(ed.make_label("素材の世界"))
	_worlds.name = "ObjectMakerWorld"
	bar.add_child(_worlds)
	_worlds.item_selected.connect(func(i): _leave(func(): _load_world(_worlds.get_item_text(i))))
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 12)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(columns)
	var list := VBoxContainer.new()
	list.custom_minimum_size.x = 240
	columns.add_child(list)
	_search.name = "ObjectMakerSearch"
	_search.placeholder_text = "名前・分類・IDを検索"
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(_t): _rebuild_tree())
	list.add_child(_search)
	_tree.name = "ObjectMakerList"
	_tree.hide_root = true
	_tree.select_mode = Tree.SELECT_ROW
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree.item_selected.connect(_tree_chosen)
	list.add_child(_tree)
	var actions := HFlowContainer.new()
	list.add_child(actions)
	for spec in [["新規", "New", new_object], ["複製", "Duplicate", duplicate_object], ["削除", "Delete", request_delete]]:
		var b := Button.new()
		b.name = "ObjectMaker" + spec[1]
		b.text = spec[0]
		b.pressed.connect(spec[2])
		actions.add_child(b)
	_preview.name = "ObjectMakerPreview"
	_preview.maker = self
	_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview.custom_minimum_size = Vector2(420, 360)
	columns.add_child(_preview)
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 340
	columns.add_child(right)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	_form.name = "ObjectMakerForm"
	_form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_form)
	_save.name = "ObjectMakerSave"
	_save.text = "この世界に保存"
	_save.pressed.connect(save_current)
	right.add_child(_save)
	_message.name = "ObjectMakerMessage"
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_message)
	_delete.name = "ObjectMakerDeleteConfirm"
	_delete.title = "物を削除"
	_delete.confirmed.connect(_delete_confirmed)
	add_child(_delete)
	_discard.title = "未保存の変更"
	_discard.dialog_text = "この下書きの変更を破棄しますか？"
	_discard.ok_button_text = "破棄して続ける"
	_discard.confirmed.connect(func():
		var action := _next
		_next = Callable()
		_original = draft.duplicate(true)
		if action.is_valid(): action.call())
	add_child(_discard)
	_image_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_image_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_image_dialog.filters = PackedStringArray(["*.png ; PNG 画像"])
	_image_dialog.title = "物の絵を選ぶ"
	_image_dialog.file_selected.connect(import_image)
	add_child(_image_dialog)
	_link_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_link_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_link_dialog.filters = PackedStringArray(["*.png ; PNG 画像"])
	_link_dialog.title = "つながり方ごとの絵を選ぶ"
	_link_dialog.file_selected.connect(func(path: String): import_link_image(_link_target, path))
	add_child(_link_dialog)


# モードのタブから開く。前に開いていた世界と物を保つ。
func open() -> void:
	if editor.get("object_library_root") != null: root = editor.object_library_root
	var names := Library.worlds(root)
	if names.is_empty(): names = ["共通"]
	_worlds.clear()
	for n in names: _worlds.add_item(n)
	if not names.has(world): world = names[0]
	_worlds.select(names.find(world))
	_load_world(world, selected_id)


# パレットの右クリックなどから、その物を開く（定義している世界を探す）。
func open_record(id: String) -> void:
	var names := Library.worlds(root)
	names.reverse()
	for w in names:
		if Library.load_world(w, root).get("objects", {}).has(id):
			world = w
			break
	open()
	select_object(id)


func _load_world(value: String, preferred := "") -> void:
	world = value
	_library = Library.load_world(world, root)
	if _library.is_empty():
		_library = {"format": "vahren-library", "version": 1, "world": world, "objects": {}}
	if not _library.has("objects"): _library.objects = {}
	_rebuild_tree()
	var ids: Array = _library.objects.keys()
	if preferred != "" and ids.has(preferred): select_object(preferred)
	elif not ids.is_empty(): select_object(ids[0])
	else:
		draft = {}
		_show_record()


func objects() -> Dictionary:
	return _library.get("objects", {})


func _rebuild_tree() -> void:
	_rebuilding = true
	_tree.clear()
	var top := _tree.create_item()
	var query := _search.text.strip_edges()
	var groups := {}
	for id: String in objects():
		var rec: Dictionary = objects()[id]
		var title := str(rec.get("name", id))
		var cat := str(rec.get("category", "その他"))
		if query != "" and not (title + " " + cat + " " + id).containsn(query): continue
		if not groups.has(cat):
			var g := _tree.create_item(top)
			g.set_text(0, cat)
			g.set_selectable(0, false)
			groups[cat] = g
		var item := _tree.create_item(groups[cat])
		item.set_text(0, title)
		item.set_metadata(0, id)
		var icon: Texture2D = editor.object_icon(id) if editor.map != null and editor.map.object_defs.has(id) else null
		if icon != null:
			item.set_icon(0, icon)
			item.set_icon_max_width(0, 24)
		if id == selected_id: item.select(0)
	_rebuilding = false


func _tree_chosen() -> void:
	if _rebuilding: return
	var item := _tree.get_selected()
	if item == null or item.get_metadata(0) == null: return
	var id: String = item.get_metadata(0)
	if id == selected_id: return
	_leave(func(): select_object(id))


func select_object(id: String) -> void:
	if not objects().has(id): return
	selected_id = id
	_source_id = id
	_new = false
	draft = (objects()[id] as Dictionary).duplicate(true)
	_original = draft.duplicate(true)
	_show_record()
	_rebuild_tree()


func dirty() -> bool:
	return _new or draft != _original


func _leave(action: Callable) -> void:
	if not dirty():
		action.call()
		return
	_next = action
	_discard.popup_centered()


# 名前から重ならない ID を作る（英数字だけ。日本語の名前なら object_N）。
func auto_id(title: String) -> String:
	var base := ""
	for ch in title.to_lower():
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"): base += ch
		elif ch in [" ", "-", "_"] and not base.ends_with("_"): base += "_"
	base = base.strip_edges().trim_suffix("_")
	if base.is_empty(): base = "object"
	var used := {}
	for w in Library.worlds(root):
		for id in Library.load_world(w, root).get("objects", {}): used[id] = true
	if editor.map != null:
		for id in editor.map.object_defs: used[id] = true
	var id := base
	var n := 2
	while used.has(id):
		id = "%s_%d" % [base, n]
		n += 1
	return id


func new_object() -> void:
	_leave(func():
		_new = true
		_source_id = ""
		selected_id = auto_id("object")
		draft = {"name": "新しい物", "category": "その他", "cells": [[0, 0]], "passable": true, "height": 0}
		_original = {}
		_show_record())


func duplicate_object() -> void:
	if draft.is_empty(): return
	_leave(func():
		var copy := draft.duplicate(true)
		copy.name = str(copy.get("name", selected_id)) + "の複製"
		_new = true
		_source_id = selected_id
		selected_id = auto_id(selected_id)
		draft = copy
		_original = {}
		_show_record())


func request_delete() -> void:
	if _new or selected_id == "" or not objects().has(selected_id): return
	var used := 0
	if editor.map != null:
		for ob in editor.map.objects:
			if ob.id == selected_id: used += 1
	_delete.dialog_text = "世界「%s」から「%s」を削除しますか？" % [world, draft.get("name", selected_id)]
	if used > 0: _delete.dialog_text += "\nこの地図の %d か所で使っています（地図からも消えます）。" % used
	_delete.popup_centered()


func _delete_confirmed() -> void:
	if not _write_current(null): return
	_message.text = "「%s」を削除しました" % selected_id
	selected_id = ""
	draft = {}
	_original = {}
	_after_save()
	_load_world(world)


# 先に開いた台帳で上書きすると、コマ編集や複製が消える。最新の台帳の物一つだけを更新する。
func _write_current(value: Variant) -> bool:
	var dir := root.path_join(world)
	if DirAccess.make_dir_recursive_absolute(dir) != OK:
		_message.text = "保存先を作れません"
		return false
	var path := dir.path_join("library.json")
	var current := _library.duplicate(true)
	if FileAccess.file_exists(path):
		current = Library.load_world(world, root)
		if current.is_empty() or not current.get("objects", {}) is Dictionary:
			_message.text = "素材台帳を読み直せません：" + path
			return false
	var group: Dictionary = current.get("objects", {})
	if value == null: group.erase(selected_id)
	else: group[selected_id] = value
	current.objects = group
	var text := JSON.stringify(current, "	", false) + "
"
	var ok: bool = editor.files.write_text(path, text) if editor.get("files") != null else _write_plain(path, text)
	if ok:
		_library = current
	else:
		_message.text = "保存できません：" + path
	return ok

func _write_plain(path: String, text: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null: return false
	f.store_string(text)
	return true


func save_current() -> bool:
	if draft.is_empty(): return false
	if str(draft.get("name", "")).strip_edges().is_empty():
		_message.text = "名前を入れてください"
		return false
	var cells: Array = draft.get("cells", [])
	if cells.is_empty():
		_message.text = "足元のマスを1つ以上選んでください"
		return false
	if not _write_current(draft.duplicate(true)): return false
	_new = false
	_original = draft.duplicate(true)
	_message.text = "世界「%s」に「%s」（%s）を保存しました" % [world, draft.name, selected_id]
	_after_save()
	_rebuild_tree()
	return true


# 地図で使う物の定義を読み直す（同じ素材ライブラリのときだけ）。
func _after_save() -> void:
	if root == Library.ROOT and editor.has_method("reload_library"):
		editor.reload_library()
		editor._icons.clear()
	if editor.get("_height_ui") != null:
		editor._height_ui.object_palette.sync_world(editor)


# 画像を取り込み、物の絵にする（世界のフォルダの objects/<ID>.png）。足元は絵の下の真ん中。
func import_image(source: String) -> bool:
	var img := TilesetRes.load_png(source) if source.begins_with("res://") else Image.load_from_file(source)
	if img == null:
		_message.text = "画像を読めません：" + source
		return false
	var dir := root.path_join(world).path_join("objects")
	DirAccess.make_dir_recursive_absolute(dir)
	var dest := dir.path_join(selected_id + ".png")
	if img.save_png(dest) != OK:
		_message.text = "画像を保存できません"
		return false
	draft.erase("atlas")
	draft.erase("block")
	draft.image = dest
	draft.foot = [img.get_width() / 2, img.get_height() - 2]
	_loaded_image = ImageTexture.create_from_image(img)
	_loaded_path = dest
	_show_record()
	return true


var _loaded_image: Texture2D
var _loaded_path := ""

# 下見の絵：取り込んだ絵 → 物の絵（地図の定義）→ 複製元の絵。
func preview_texture() -> Texture2D:
	var path := str(draft.get("image", ""))
	if path != "" and path == _loaded_path and _loaded_image != null: return _loaded_image
	if path != "" and FileAccess.file_exists(path):
		var img := TilesetRes.load_png(path)
		if img != null:
			_loaded_image = ImageTexture.create_from_image(img)
			_loaded_path = path
			return _loaded_image
	# 箱の物・建物は、編集中の中身（draft）から絵を作る（色や屋根を変えるとすぐ下見に出る）
	if draft.has("block"):
		var bkey := "draft|%s|%d|%s" % [selected_id, int(draft.get("height", 6)), str(draft.block)]
		if not _textures.has(bkey):
			var made: Array = BlockArt.make(draft, maxi(1, int(draft.get("height", 6))), 0)
			_textures[bkey] = ImageTexture.create_from_image(made[0])
			_block_feet[bkey] = made[1]
		block_foot = _block_feet.get(bkey, Vector2.ZERO)
		return _textures[bkey]
	if editor.map == null: return null
	for id in [selected_id, _source_id]:
		if id != "" and editor.map.object_defs.has(id):
			# 描画が終わるまで絵を手放さないよう、作った絵は取っておく。
			var key := "%s|%d" % [id, int(draft.get("height", -1))]
			if not _textures.has(key):
				var image: Image = editor.object_image(id, int(draft.get("height", -1)) if draft.has("block") else -1)
				_textures[key] = ImageTexture.create_from_image(image) if image != null else null
			if _textures[key] != null: return _textures[key]
	return null

var _textures := {}
var _block_feet := {}
var block_foot := Vector2.ZERO


func _put(key: String, value) -> void:
	draft[key] = value
	_preview.queue_redraw()
	_save.text = "この世界に保存" + ("＊" if dirty() else "")


func _set_broken(key: String, value) -> void:
	var broken: Dictionary = draft.get("broken", {})
	broken[key] = value
	draft["broken"] = broken
	_put("broken", broken)


func _show_record() -> void:
	for child in _form.get_children():
		_form.remove_child(child)
		child.queue_free()
	_preview.queue_redraw()
	_save.disabled = draft.is_empty()
	_save.text = "この世界に保存" + ("＊" if dirty() else "")
	if draft.is_empty():
		_form.add_child(editor.make_note("左の一覧で物を選ぶか、「新規」で作ります。"))
		return
	_form.add_child(_heading("名前と分類"))
	_line("ObjectMakerName", "名前", str(draft.get("name", "")), func(t): _put("name", t))
	_line("ObjectMakerCategory", "分類", str(draft.get("category", "その他")), func(t): _put("category", t))
	_form.add_child(editor.make_note("ID：%s%s" % [selected_id, "（新しい物）" if _new else ""]))
	_form.add_child(_heading("絵"))
	if draft.has("block") and (draft.block as Dictionary).has("building"):
		_building_fields()
	elif draft.has("block"):
		_form.add_child(editor.make_note("箱の物（高さに合わせて絵をその場で作る）です。上と側面の色を変えられます。"))
		var block: Dictionary = draft.block
		for spec in [["top", "上の色"], ["side", "側面の色"]]:
			var row := HBoxContainer.new()
			row.add_child(editor.make_label(spec[1]))
			var pick := ColorPickerButton.new()
			pick.name = "ObjectMakerBlock_" + spec[0]
			pick.custom_minimum_size = Vector2(80, 28)
			pick.color = Color.from_string(str(block.get(spec[0], "#999999")), Color.GRAY)
			pick.color_changed.connect(func(c: Color):
				var b: Dictionary = draft.block
				b[spec[0]] = "#" + c.to_html(false)
				_put("block", b))
			row.add_child(pick)
			_form.add_child(row)
	var import := Button.new()
	import.name = "ObjectMakerImportImage"
	import.text = "画像を取り込む…"
	import.tooltip_text = "PNG を選ぶと、この物の絵になります（足元は絵の下の真ん中）"
	import.pressed.connect(func(): _image_dialog.popup_centered_ratio(0.6))
	_form.add_child(import)
	_form.add_child(_heading("足元の形（占めるマス）"))
	_form.add_child(editor.make_note("押して切り替えます。左上のマスが置いた位置です。"))
	var grid := GridContainer.new()
	grid.name = "ObjectMakerCells"
	grid.columns = GRID
	var cells: Array = draft.get("cells", [[0, 0]])
	var on := {}
	for c in cells: on[Vector2i(int(c[0]), int(c[1]))] = true
	for y in GRID:
		for x in GRID:
			var b := Button.new()
			b.name = "Cell_%d_%d" % [x, y]
			b.toggle_mode = true
			b.custom_minimum_size = Vector2(30, 26)
			b.button_pressed = on.has(Vector2i(x, y))
			var lit := StyleBoxFlat.new()
			lit.bg_color = Color("#7cb06a")
			lit.set_border_width_all(1)
			lit.border_color = Color("#cfe8c4")
			b.add_theme_stylebox_override("pressed", lit)
			b.add_theme_stylebox_override("hover_pressed", lit)
			if x == 0 and y == 0: b.tooltip_text = "置いた位置のマス"
			b.toggled.connect(func(pressed: bool): _toggle_cell(Vector2i(x, y), pressed))
			grid.add_child(b)
	_form.add_child(grid)
	_form.add_child(_heading("高さと通り方"))
	_number("ObjectMakerHeight", "高さ", float(draft.get("height", 0)), 0, 120, func(v): _put("height", int(v)))
	_check("ObjectMakerAdjustable", "置くときに高さを変えられる", bool(draft.get("adjustable", false)), func(b): _put("adjustable", b))
	_check("ObjectMakerWalkable", "上に乗れる（足場）", bool(draft.get("walkable", false)), func(b): _put("walkable", b))
	_check("ObjectMakerPassable", "通れる", bool(draft.get("passable", true)), func(b): _put("passable", b))
	_check("ObjectMakerDirectional", "向きがある", bool(draft.get("directional", false)), func(b): _put("directional", b))
	_check("ObjectMakerOverlap", "ほかの物と同じマスに重ねて置ける", bool(draft.get("overlap", false)), func(b):
		if b: _put("overlap", true)
		else: draft.erase("overlap"); _put("name", draft.get("name", "")))
	_number("ObjectMakerLift", "浮かせる高さ（既定）", float(draft.get("lift", 0)), 0, 200, func(v):
		if int(v) <= 0: draft.erase("lift"); _put("name", draft.get("name", ""))
		else: _put("lift", int(v)))
	_check("ObjectMakerDecal", "地面に描く物（道路・文字など）", bool(draft.get("decal", false)), func(b):
		if b: _put("decal", true)
		else: draft.erase("decal"); _put("name", draft.get("name", "")))
	_link_section()
	_form.add_child(_heading("体力（0 なら壊れない）"))
	_number("ObjectMakerHp", "体力", float(draft.get("hp", 0)), 0, 99999, func(v):
		if int(v) <= 0: draft.erase("hp")
		else: _put("hp", int(v)))
	_number("ObjectMakerArmor", "固さ", float(draft.get("armor", 0)), 0, 99, func(v): _put("armor", int(v)))
	_check("ObjectMakerBurnable", "燃える", bool(draft.get("burnable", false)), func(b): _put("burnable", b))
	_check("ObjectMakerSiege", "攻める目標にする（城門など）", bool(draft.get("siege_target", false)), func(b): _put("siege_target", b))
	var gate_row := HBoxContainer.new()
	gate_row.add_child(editor.make_label("戦闘での門"))
	var gate := OptionButton.new()
	gate.name = "ObjectMakerGate"
	for item in [["門ではない", ""], ["閉じる（壊れるまで誰も通れない）", "closed"], ["味方だけ通れる", "own"]]:
		gate.add_item(item[0])
		gate.set_item_metadata(gate.item_count - 1, item[1])
	var current_gate := String(draft.get("gate", "closed" if bool(draft.get("closed_in_battle", false)) else ""))
	for i in gate.item_count:
		if String(gate.get_item_metadata(i)) == current_gate: gate.select(i)
	gate.item_selected.connect(func(i: int):
		draft.erase("closed_in_battle")
		var v := String(gate.get_item_metadata(i))
		if v == "": draft.erase("gate"); _put("name", draft.get("name", ""))
		else: _put("gate", v))
	gate_row.add_child(gate)
	_form.add_child(gate_row)
	_form.add_child(_heading("壊れた後"))
	var broken: Dictionary = draft.get("broken", {})
	_check("ObjectMakerBrokenPassable", "通れる", bool(broken.get("passable", true)), func(b): _set_broken("passable", b))
	_check("ObjectMakerBrokenWalkable", "上に乗れる", bool(broken.get("walkable", false)), func(b): _set_broken("walkable", b))
	_number("ObjectMakerBrokenHeight", "高さ", float(broken.get("height", 0)), 0, 120, func(v): _set_broken("height", int(v)))
	var anim_row := HBoxContainer.new()
	anim_row.add_child(editor.make_label("壊れる動き"))
	var anims := OptionButton.new()
	anims.name = "ObjectMakerBreakAnim"
	anims.add_item("なし")
	var motion_sources := _frame_sources()
	var anim_ids: Array = motion_sources.keys()
	anim_ids.sort()
	for id in anim_ids: anims.add_item(id)
	var current := str(draft.get("break_anim", ""))
	anims.select(maxi(0, anim_ids.find(current) + 1))
	anims.item_selected.connect(func(i):
		if i == 0: draft.erase("break_anim")
		else: _put("break_anim", anims.get_item_text(i)))
	anim_row.add_child(anims)
	_form.add_child(anim_row)
	_loop_fields(anim_ids, motion_sources)
	_transition_fields()
	_form.add_child(editor.make_note("コマ送りの絵は「素材」から取り込めます。Pixelorama からの書き出しにも対応しています。"))


# 絵を一覧に保持せず、割当に必要な名前付き区間と世界だけを控える。
func _frame_sources() -> Dictionary:
	var result := {}
	var clips := Library.load_anims()
	for id: String in clips:
		var clip: Dictionary = clips[id]
		result[id] = {"world": clip.world, "frames": int(clip.get("frames", 1)), "tags": clip.get("tags", {})}
	return result


# 同じ素材を開く場所と、物ごとの再生区間を並べて置く。
func _loop_fields(ids: Array, sources: Dictionary) -> void:
	var controls := HBoxContainer.new()
	controls.add_child(editor.make_label("ふだんの動き"))
	var loops := OptionButton.new()
	loops.name = "ObjectMakerLoopAnim"
	loops.add_item("なし（止まった絵）")
	for id: String in ids: loops.add_item(id)
	loops.select(maxi(0, ids.find(String(draft.get("anim", ""))) + 1))
	controls.add_child(loops)
	var edit: Button = editor._button("コマを編集…", _open_loop_clip.bind(sources))
	edit.name = "ObjectMakerFrameClipEdit"
	edit.disabled = loops.selected == 0
	controls.add_child(edit)
	_form.add_child(controls)

	var row := HBoxContainer.new()
	row.add_child(editor.make_label("繰り返す区間"))
	var tags := OptionButton.new()
	tags.name = "ObjectMakerLoopTag"
	_fill_loop_tags(tags, sources)
	row.add_child(tags)
	_form.add_child(row)
	tags.item_selected.connect(func(i: int) -> void:
		var tag: String = tags.get_item_metadata(i)
		if tag.is_empty():
			draft.erase("anim_tag")
			_put("name", draft.get("name", ""))
		else: _put("anim_tag", tag))
	loops.item_selected.connect(func(i: int) -> void:
		draft.erase("anim_tag")
		if i == 0:
			draft.erase("anim")
			_put("name", draft.get("name", ""))
		else: _put("anim", loops.get_item_text(i))
		_fill_loop_tags(tags, sources)
		edit.disabled = i == 0)


func _fill_loop_tags(choices: OptionButton, sources: Dictionary) -> void:
	choices.clear()
	choices.add_item("全コマ")
	choices.set_item_metadata(0, "")
	choices.select(0)
	var source: Dictionary = sources.get(draft.get("anim", ""), {})
	var tags: Variant = source.get("tags", {})
	if tags is Dictionary:
		var keys: Array = tags.keys()
		keys.sort()
		for tag: String in keys:
			if not FrameClipEditor.valid_range(tags[tag], source.get("frames", 0)): continue
			var index := choices.item_count
			choices.add_item(tag)
			choices.set_item_metadata(index, tag)
			if draft.get("anim_tag") == tag: choices.select(index)
	choices.disabled = choices.item_count <= 1


func _open_loop_clip(sources: Dictionary) -> void:
	var id := String(draft.get("anim", ""))
	if not sources.has(id): return
	var shelf = editor.tools[editor._tool_numbers.tool_assets]
	shelf.open_frame_clip(sources[id].world, id, _frame_clip_saved)


# 複製した場合は、作業中の物だけを新しい素材へ差し替える。
func _frame_clip_saved(id: String) -> void:
	if id != draft.get("anim", ""):
		_put("anim", id)
	_show_record()

# つながる物：同じ「仲間」の物が隣にあると、つながり方（単独・端・まっすぐ・角・T字・十字）で絵が変わる
const LINK_DIR_NAMES := ["東", "南", "西", "北"]

func _link_section() -> void:
	_form.add_child(_heading("つながる（城壁・柵など）"))
	_line("ObjectMakerConnect", "仲間の名前", str(draft.get("connect", "")), func(t: String):
		if t.strip_edges() == "": draft.erase("connect"); _put("cells", draft.get("cells", [[0, 0]]))
		else: _put("connect", t.strip_edges()))
	if draft.has("block"):
		_form.add_child(editor.make_note("同じ仲間の物を隣に置くと、つながった辺の胸壁が消え、1本の壁に見えます（箱の物は自動）。"))
		return
	_form.add_child(editor.make_note("同じ仲間の物が隣にあるとき、つながり方ごとの絵に替えます。押して PNG を選びます。足元は元の絵と同じ。無い形は元の絵のままです。"))
	var grid := GridContainer.new()
	grid.name = "ObjectMakerLinks"
	grid.columns = 4
	var links: Dictionary = draft.get("links", {})
	for mask in range(1, 16):
		var b := Button.new()
		b.name = "ObjectMakerLink_%d" % mask
		b.custom_minimum_size = Vector2(76, 26)
		b.text = link_caption(mask)
		b.tooltip_text = "%s：隣の仲間が %s にあるとき" % [BattleMapRef.link_shape(mask), link_dirs(mask)]
		if links.has(str(mask)):
			var lit := StyleBoxFlat.new()
			lit.bg_color = Color("#4f7a44")
			b.add_theme_stylebox_override("normal", lit)
			b.text += " ✓"
		b.pressed.connect(func(): _link_target = mask; _link_dialog.popup_centered_ratio(0.6))
		grid.add_child(b)
	_form.add_child(grid)


const BattleMapRef := preload("res://scripts/battle_map.gd")

static func link_dirs(mask: int) -> String:
	var out := ""
	for k in 4:
		if mask & (1 << k): out += LINK_DIR_NAMES[k]
	return out


static func link_caption(mask: int) -> String:
	return "%s %s" % [BattleMapRef.link_shape(mask), link_dirs(mask)]


# つながり方ごとの絵を取り込む（世界のフォルダの objects/<ID>_L<つながり>.png）
func import_link_image(mask: int, source: String) -> bool:
	var img := TilesetRes.load_png(source) if source.begins_with("res://") else Image.load_from_file(source)
	if img == null or mask <= 0 or mask > 15:
		_message.text = "画像を読めません：" + source
		return false
	var dir := root.path_join(world).path_join("objects")
	DirAccess.make_dir_recursive_absolute(dir)
	var file := "%s_L%d.png" % [selected_id, mask]
	if img.save_png(dir.path_join(file)) != OK:
		_message.text = "画像を保存できません"
		return false
	var links: Dictionary = draft.get("links", {})
	links[str(mask)] = "objects/" + file
	_put("links", links)
	_message.text = "「%s」の絵を取り込みました" % link_caption(mask)
	_show_record()
	return true


# 同じ世界の別素材を、被弾や破壊で差し替える設定と下見。
func _transition_fields() -> void:
	_form.add_child(_heading("条件を満たしたときに別の物へ変える"))
	var conditions: Label = editor.make_note("体力が最大の%d%%未満で壊れかけ、燃える物は%d%%未満で燃え始めます。景観の物は着火でも燃え始めます。体力が0になると壊れます。" % [roundi(Structures.DAMAGED * 100), roundi(Structures.BURNING * 100)])
	conditions.name = "ObjectMakerTransitionConditions"
	_form.add_child(conditions)
	var materials: Array = objects().keys()
	materials.sort()
	var transitions: Dictionary = draft.get("transitions", {})
	for option in [["damaged", "壊れかけ"], ["burning", "燃え始め"], ["broken", "壊れたとき"]]:
		var state: String = option[0]
		var row := HBoxContainer.new()
		row.add_child(editor.make_label(option[1]))
		var choice := OptionButton.new()
		choice.name = "ObjectMakerTransition_" + state
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		choice.clip_text = true
		choice.add_item("従来の状態変化（差し替えなし）")
		choice.set_item_metadata(0, "")
		for id: String in materials:
			if id == selected_id:
				continue
			var def: Dictionary = objects()[id]
			choice.add_item("%s（%s）" % [def.get("name", id), id])
			choice.set_item_metadata(choice.item_count - 1, id)
			if transitions.get(state) == id:
				choice.select(choice.item_count - 1)
		var current := String(transitions.get(state, ""))
		if not current.is_empty() and choice.selected == 0:
			var target: Dictionary = editor.map.object_defs.get(current, {}) if editor.map != null else {}
			var caption := "参照先が見つかりません（%s）" % current
			if current == selected_id:
				caption = "同じ物への差し替えはできません（%s）" % current
			elif not target.is_empty():
				caption = "%s（%s）" % [target.get("name", current), current]
			choice.add_item(caption)
			choice.set_item_metadata(choice.item_count - 1, current)
			choice.select(choice.item_count - 1)
		var art := TextureRect.new()
		art.name = "ObjectMakerTransitionArt_" + state
		art.custom_minimum_size = Vector2(64, 48)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_update_transition_art(choice, art)
		choice.item_selected.connect(func(index: int):
			_choose_transition(index, choice, state)
			_update_transition_art(choice, art))
		row.add_child(choice)
		row.add_child(art)
		_form.add_child(row)


# 選んだ定義の通常の絵。編集中の世界で読み、別世界を指す既存の設定は地図の定義も見る。
func _update_transition_art(choice: OptionButton, art: TextureRect) -> void:
	var id := String(choice.get_item_metadata(choice.selected))
	var image := _transition_image(id)
	art.texture = ImageTexture.create_from_image(image) if image != null and not image.is_empty() else null
	choice.tooltip_text = choice.text


func _transition_image(id: String) -> Image:
	if id.is_empty() or id == selected_id: return null
	if not objects().has(id):
		return editor.object_image(id) if editor.map != null and editor.map.object_defs.has(id) else null
	var def: Dictionary = objects()[id].duplicate()
	if def.has("block"):
		return BlockArt.make(def, int(def.get("height", 6)), 0)[0]
	var folder := root.path_join(world)
	var image: Image
	var region = def.get("atlas", [])
	if region is Array and region.size() == 4 and _library.has("atlas"):
		var atlas := folder.path_join(String(_library.atlas))
		if FileAccess.file_exists(atlas):
			image = TilesetRes.load_png(atlas).get_region(Rect2i(int(region[0]), int(region[1]), int(region[2]), int(region[3])))
	elif def.has("image"):
		var path := String(def.image)
		if not path.begins_with("res://") and not path.is_absolute_path(): path = folder.path_join(path)
		if FileAccess.file_exists(path): image = TilesetRes.load_png(path)
	if def.get("decal", false) and (def.has("paint") or image != null):
		if image != null: def["_img"] = image
		return DecalArt.preview(def, 0, 0)[0]
	return image


func _choose_transition(index: int, choice: OptionButton, state: String) -> void:
	var next: String = choice.get_item_metadata(index)
	var transitions: Dictionary = draft.get("transitions", {}).duplicate()
	if next.is_empty():
		transitions.erase(state)
	else:
		transitions[state] = next
	if transitions.is_empty():
		draft.erase("transitions")
		_put("name", draft.get("name", ""))
	else:
		_put("transitions", transitions)


# 建物（その場で絵を作る）：色・屋根の形・1階の高さ・ドア・日よけ・煙突・屋上
func _building_fields() -> void:
	_form.add_child(editor.make_note("建物の絵をその場で作ります。壁の高さは「高さ」、階の数は 高さ ÷ 1階の高さ です。"))
	var bd: Dictionary = (draft.block as Dictionary).building
	var set_b := func(k: String, v) -> void:
		var blk: Dictionary = draft.block
		var bb: Dictionary = blk.building
		if v == null: bb.erase(k)
		else: bb[k] = v
		blk.building = bb
		_put("block", blk)
		_textures.clear()
	for spec in [["wall", "壁", "#e4d8c0"], ["roof", "屋根", "#c4503c"], ["window", "窓", "#4f6f9c"], ["trim", "ドア・縁", "#7a5a3c"]]:
		var row := HBoxContainer.new()
		row.add_child(editor.make_label(spec[1]))
		var pick := ColorPickerButton.new()
		pick.name = "ObjectMakerBuilding_" + spec[0]
		pick.custom_minimum_size = Vector2(80, 28)
		pick.color = Color.from_string(str(bd.get(spec[0], spec[2])), Color.GRAY)
		pick.color_changed.connect(func(c: Color): set_b.call(spec[0], "#" + c.to_html(false)))
		row.add_child(pick)
		_form.add_child(row)
	var kind_row := HBoxContainer.new()
	kind_row.add_child(editor.make_label("屋根の形"))
	var kinds := OptionButton.new()
	kinds.name = "ObjectMakerRoofKind"
	var kind_ids := ["gable", "hip", "flat"]
	for k in ["切妻（三角）", "寄棟（四方に傾く）", "平ら（ビル）"]: kinds.add_item(k)
	kinds.select(maxi(0, kind_ids.find(str(bd.get("roof_kind", "gable")))))
	kinds.item_selected.connect(func(i): set_b.call("roof_kind", kind_ids[i]))
	kind_row.add_child(kinds)
	_form.add_child(kind_row)
	_number("ObjectMakerFloorH", "1階の高さ", float(bd.get("floor_h", 7)), 4, 20, func(v): set_b.call("floor_h", int(v)))
	_check("ObjectMakerDoor", "ドア", bool(bd.get("door", true)), func(on): set_b.call("door", on))
	_check("ObjectMakerChimney", "煙突", bool(bd.get("chimney", false)), func(on): set_b.call("chimney", on if on else null))
	_check("ObjectMakerRooftop", "屋上の機械（平らな屋根）", bool(bd.get("rooftop", false)), func(on): set_b.call("rooftop", on if on else null))
	_check("ObjectMakerAwning", "日よけ", bd.has("awning"), func(on): set_b.call("awning", "#3f8a5a" if on else null))


func _toggle_cell(c: Vector2i, pressed: bool) -> void:
	var cells: Array = draft.get("cells", [])
	var found := -1
	for i in cells.size():
		if int(cells[i][0]) == c.x and int(cells[i][1]) == c.y: found = i
	if pressed and found < 0: cells.append([c.x, c.y])
	elif not pressed and found >= 0: cells.remove_at(found)
	cells.sort_custom(func(a, b): return a[1] < b[1] or (a[1] == b[1] and a[0] < b[0]))
	_put("cells", cells)


func _heading(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", Color("#8edcc9"))
	return l


func _line(node_name: String, caption: String, value: String, on_change: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_child(editor.make_label(caption))
	var edit := LineEdit.new()
	edit.name = node_name
	edit.text = value
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.text_changed.connect(on_change)
	row.add_child(edit)
	_form.add_child(row)


func _number(node_name: String, caption: String, value: float, lo: float, hi: float, on_change: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_child(editor.make_label(caption))
	var slider = preload("number_slider.gd").new()
	slider.name = node_name
	slider.min_value = lo
	slider.max_value = hi
	slider.step = 1
	slider.value = value
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(on_change)
	row.add_child(slider)
	_form.add_child(row)


func _check(node_name: String, caption: String, on: bool, on_change: Callable) -> void:
	var c := CheckBox.new()
	c.name = node_name
	c.text = caption
	c.button_pressed = on
	c.toggled.connect(on_change)
	_form.add_child(c)
