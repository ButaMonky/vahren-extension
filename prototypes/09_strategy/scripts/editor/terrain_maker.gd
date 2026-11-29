# 世界の地形を一覧・下見・中身の三列で編集する。保存が成功するまで編集を下書きに保つ。
# 共通の定義や開いている地図の上書きは書き換えない。
extends VBoxContainer

const Rename := preload("terrain_rename.gd")
const Store := preload("res://scripts/terrain_world.gd")
const Library := preload("res://scripts/library.gd")
const Data := preload("res://scripts/data_loader.gd")
const Tiles := preload("tile_library.gd")
const ORIGINAL := "従来の地形"
var editor
var world := ""
var selected_id := ""
var draft: Dictionary = {}
var _original: Dictionary = {}
var _new := false
var _explicit_id := false
var _rename_confirm := ConfirmationDialog.new()
var _rename_plan := {}
var _rename_id := ""
var _common := {}
var _definitions := {}
var _tileset := {}
var _cliff_image: Image
var _images := {}
var _icons := {}
var _folded := {}
var _worlds := OptionButton.new()
var _search := LineEdit.new()
var _tree := Tree.new()
var _palette_view := preload("terrain_palette_view.gd").new()
var _other_palette := preload("terrain_palette.gd").new()
var _message := Label.new()
var _save := Button.new()
var _world_dialog := ConfirmationDialog.new()
var _world_name := LineEdit.new()
var _delete := ConfirmationDialog.new()
var _discard := ConfirmationDialog.new()
var _next := Callable()
var _deleting := ""
var _rebuilding := false
var form := preload("terrain_maker_form.gd").new()
var preview := preload("terrain_maker_preview.gd").new()


# タブの中に世界選択と編集画面を作る。一覧・下書き・下見は同じ地形IDを共有する。
func setup(ed) -> void:
	editor = ed
	name = "TerrainMaker"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var bar := HBoxContainer.new()
	add_child(bar)
	bar.add_child(ed.make_label("素材の世界"))
	_worlds.name = "TerrainMakerWorld"
	bar.add_child(_worlds)
	_worlds.item_selected.connect(_world_chosen)
	_button(bar,"新しい世界…","NewWorld",_ask_world)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation",12)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(columns)
	var list := VBoxContainer.new()
	list.custom_minimum_size.x = 200
	columns.add_child(list)
	_search.name = "TerrainMakerSearch"
	_search.placeholder_text = "名前・分類・IDを検索"
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(_text): _rebuild_tree())
	list.add_child(_search)
	_tree.name = "TerrainMakerList"
	_tree.hide_root = true
	_tree.columns = 2
	_tree.select_mode = Tree.SELECT_ROW
	_tree.set_column_expand(1,false)
	_tree.set_column_custom_minimum_width(1,20)
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.add_child(_tree)
	_tree.item_selected.connect(_tree_chosen)
	_tree.item_collapsed.connect(_fold)
	_tree.set_drag_forwarding(_drag_terrain, Callable(), Callable())
	var actions := HFlowContainer.new()
	list.add_child(actions)
	_button(actions,"新規","New",new_terrain)
	_button(actions,"複製","Duplicate",duplicate_terrain)
	_button(actions,"削除","Delete",request_delete)
	_button(actions,"上へ","Up",move_current.bind(-1))
	_button(actions,"下へ","Down",move_current.bind(1))
	list.add_child(_palette_view)
	_palette_view.setup(editor._height_ui, self)
	preview.name = "TerrainMakerPreview"
	preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(preview)
	preview.setup(ed)
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 300
	columns.add_child(right)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(form)
	form.setup(ed.data.effects)
	form.edited.connect(_edited)
	form.id_field.text_changed.connect(func(_value):
		if _new: _explicit_id = true
		_update_save())
	form.import_requested.connect(_import_dialog)
	form.variant_import_requested.connect(_import_dialog)
	_save.name = "TerrainMakerSave"
	_save.text = "この世界に保存"
	_save.pressed.connect(save_current)
	right.add_child(_save)
	_message.name = "TerrainMakerMessage"
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_message)
	_world_dialog.title = "新しい世界"
	_world_name.placeholder_text = "素材を保存する世界の名前"
	_world_dialog.add_child(_world_name)
	_world_name.name = "TerrainMakerWorldName"
	_world_dialog.confirmed.connect(func(): select_world(_world_name.text.strip_edges()))
	add_child(_world_dialog)
	_delete.name = "TerrainMakerDeleteConfirm"
	_delete.title = "世界の地形を削除"
	_delete.confirmed.connect(_delete_confirmed)
	add_child(_delete)
	_rename_confirm.name = "TerrainMakerRenameConfirm"
	_rename_confirm.title = "地形IDの変更"
	_rename_confirm.ok_button_text = "全部書き換える"
	_rename_confirm.cancel_button_text = "やめる"
	_rename_confirm.confirmed.connect(_confirm_rename)
	_rename_confirm.canceled.connect(_cancel_rename)
	add_child(_rename_confirm)
	_discard.title = "未保存の変更"
	_discard.dialog_text = "この下書きの変更を破棄しますか？"
	_discard.ok_button_text = "破棄して続ける"
	_discard.confirmed.connect(_continue)
	add_child(_discard)


# 試験とほかのモードから同じ入口で開く。別タブへ一時移動した下書きも残す。
func open() -> void:
	show()
	if world.is_empty():
		_load_world("共通" if editor.map == null or editor.map.world.is_empty() else editor.map.world)
	elif not _dirty():
		_load_world(world,selected_id)
	else:
		_sync_palette()


# パレットの右クリックで開く場合も、別の世界や地形へ移る前に下書きを保護する。
func open_record(source_world: String, id: String) -> void:
	if world == source_world:
		select_terrain(id)
	else:
		_leave(_load_world.bind(source_world, id))


# 地図と同じ世界では選択も共有し、別世界の作成中はその素材の組を使う。
func _sync_palette() -> void:
	if editor._height_ui.palette.world == world:
		_palette_view.set_model(editor._height_ui.palette)
	else:
		_other_palette.bind_world(editor, world, _definitions)
		_palette_view.set_model(_other_palette)


# 分類の見出しを除き、押している行の地形をパレットへ運べるようにする。
func _drag_terrain(point: Vector2) -> Variant:
	var row := _tree.get_item_at_position(point)
	if row == null or row.get_metadata(0) == null: return null
	var id: String = row.get_metadata(0)
	var image := TextureRect.new()
	image.texture = _palette_view.tile_texture(id)
	_tree.set_drag_preview(image)
	return {"terrain_id": id, "world": world}


# 一覧と画面から同じ操作を実行するボタンを作る。
func _button(parent: Container, label: String, id: String, action: Callable) -> void:
	var button := Button.new()
	button.name = "TerrainMaker"+id
	button.text = label
	button.pressed.connect(action)
	parent.add_child(button)


# タブを閉じるだけでは捨てず、別の地形を表示するときに下書きを確認する。
func _dirty() -> bool:
	return _new or draft != _original or form.id_field.text.strip_edges() != selected_id


# 進行中の操作の取り消しで、選択中の地形や入力した値を失わないようにする。
func _leave(action: Callable) -> void:
	if _dirty():
		_next = action
		_discard.popup_centered()
	else: action.call()


# 破棄を選んだ場合だけ、次の地形を表示する。
func _continue() -> void:
	var action := _next
	_next = Callable()
	if action.is_valid(): action.call()


# 新しい世界は最初の地形を保存するときに作る。
func _ask_world() -> void:
	_world_name.clear()
	_world_dialog.popup_centered(Vector2i(380,150))
	_world_name.grab_focus()


# 下書きの確認中は、もとの世界の名前を選択欄に残す。
func _world_chosen(index: int) -> void:
	var next := _worlds.get_item_text(index)
	for i in _worlds.item_count:
		if _worlds.get_item_text(i)==world: _worlds.select(i); break
	select_world(next)


# 保存先は素材の世界。地図の所属世界はこの画面で変更しない。
func select_world(value: String) -> void:
	if not Store.valid_world(value):
		_message.text = "フォルダー名として使える世界名を入力してください。"
		return
	if value != world: _leave(_load_world.bind(value))


# 同じIDでは世界の定義を優先し、ほかの世界に切り替えたら一覧とタイルを読み直す。
func _load_world(value: String, preferred := "") -> void:
	world = value
	_common = editor.common_terrain_defs
	_definitions = Store.resolve(_common,world,editor.terrain_library_root)
	_worlds.clear()
	var names := Store.worlds(editor.terrain_library_root)
	if world not in names: names.append(world)
	for label in names:
		_worlds.add_item(label)
		if label==world: _worlds.select(_worlds.item_count-1)
	_load_tiles()
	_sync_palette()
	var id := preferred if _definitions.has(preferred) else "grass"
	if not _definitions.has(id) and not _definitions.is_empty(): id = _definitions.keys()[0]
	_load_record(id)


# 全結合（15）のタイルを一度だけ切り出し、一覧と下見で使い回す。
func _load_tiles() -> void:
	var assets := Library.load_tiles(editor.terrain_library_root,world)
	var asset_names := {}
	for asset: Dictionary in assets: asset_names[asset.id] = asset.name
	_tileset = Library.tileset_with_tiles(Data.load_json("res://data/tileset.json"),assets)
	_images.clear()
	_icons.clear()
	for layer: Dictionary in _tileset.layers:
		if asset_names.has(layer.id): layer["name"] = asset_names[layer.id]
		elif _definitions.has(layer.id): layer["name"] = _definitions[layer.id].get("name", layer.id)
		var path := String(layer.image)
		if not FileAccess.file_exists(path): continue
		var sheet := Image.load_from_file(ProjectSettings.globalize_path(path))
		if sheet == null or sheet.is_empty(): continue
		var size := Vector2i(_tileset.tile_w,_tileset.tile_h)
		if sheet.get_width()<size.x*4 or sheet.get_height()<size.y*4: continue
		var tile := sheet.get_region(Rect2i(size*3,size))
		_images[layer.id] = tile
		_icons[layer.id] = ImageTexture.create_from_image(tile)
	_cliff_image = preload("../tileset.gd").load_png(_tileset.cliff_pattern)
	form.set_tiles(_tileset.layers, _icons, ImageTexture.create_from_image(_cliff_image))


# 折りたたみ状態を保ちながら、名前・ID・分類のいずれかで地形を探す。
func _rebuild_tree() -> void:
	_rebuilding = true
	_tree.clear()
	var root := _tree.create_item()
	var groups := {}
	var query := _search.text.strip_edges().to_lower()
	for id: String in _definitions:
		var record: Dictionary = _definitions[id]
		var title := String(record.get("name",id))
		var cat := String(record.get("category",ORIGINAL))
		if cat.is_empty(): cat=ORIGINAL
		if not query.is_empty() and not (id+" "+title+" "+cat).to_lower().contains(query): continue
		if not groups.has(cat):
			var group := _tree.create_item(root)
			group.set_text(0,cat)
			group.set_selectable(0,false)
			group.set_selectable(1,false)
			group.collapsed = bool(_folded.get(cat,false)) and query.is_empty()
			groups[cat] = group
		var item := _tree.create_item(groups[cat])
		item.set_text(0,title)
		item.set_metadata(0,id)
		item.set_tooltip_text(0,title)
		item.set_icon(0,_icons.get(Store.tile_id(id,record,_tileset)))
		item.set_custom_bg_color(1,Color.from_string(String(record.get("color","#777777")),Color.GRAY))
		if id == selected_id: item.select(0)
	_rebuilding = false


# カテゴリー単位の開閉を、次の検索でも保つ。
func _fold(item: TreeItem) -> void:
	if not _rebuilding and _search.text.is_empty() and item.get_metadata(0)==null:
		_folded[item.get_text(0)] = item.collapsed


# 選択が入れ替わる前に下書きを守る。
func _tree_chosen() -> void:
	if _rebuilding: return
	var item := _tree.get_selected()
	if item!=null and item.get_metadata(0)!=null:
		var next := String(item.get_metadata(0))
		if next==selected_id: return
		if _dirty(): _rebuild_tree.call_deferred()
		# Tree の選択通知中は行を消せないので、入力が終わってから一覧を更新する。
		select_terrain.call_deferred(next)


# コードからも左の一覧と同じ手順で地形を表示する。
func select_terrain(id: String) -> void:
	if id!=selected_id and _definitions.has(id): _leave(_load_record.bind(id))


# 保存済みの定義から独立した下書きを作る。
func _load_record(id: String) -> void:
	if not _definitions.has(id): return
	selected_id = id
	draft = _definitions[id].duplicate(true)
	_original = draft.duplicate(true)
	_new = false
	_message.text = ""
	_show_record()


# 現在の名前とタイル、保存ボタンの状態を合わせる。
func _show_record() -> void:
	var tile_id := Store.tile_id(selected_id,draft,_tileset)
	form.object_defs = editor.map.object_defs if editor.map != null else editor.data.objects
	form.show_record(selected_id,draft,tile_id)
	_rebuild_tree()
	_preview()
	_update_save()


# 形や効果を変えたら同じ下書きを下見へ反映する。
func _preview() -> void:
	var tile_id := Store.tile_id(selected_id,draft,_tileset)
	var side: Image = _images.get(draft.get("cliff_tile", ""))
	if side != null: side = preload("../tileset.gd").face_pattern(side, false)
	else: side = _cliff_image
	var lip: Image
	if draft.get("lip_enabled", false):
		var lip_id: String = draft.get("lip_tile", "")
		var source: Image = _images.get(tile_id if lip_id.is_empty() else lip_id)
		if source != null: lip = preload("../tileset.gd").face_pattern(source, true)
	preview.set_terrain(selected_id, draft, _images.get(tile_id), side, lip, _icons, _images)


# 作成中と保存済みをボタンの状態で区別する。
func _update_save() -> void:
	_save.disabled = not _dirty()


# 通行と移動コストは両形式の定義を一緒に更新する。
func _edited(key: String, value: Variant) -> void:
	draft[key] = value
	if key == "name" and _new and not _explicit_id:
		selected_id = _auto_id(value)
		form.id_field.text = selected_id
	if key in ["passable","move_cost"]:
		draft.cost = int(draft.get("move_cost",10)) if draft.get("passable",true) else null
	_message.text = ""
	if key != "battle_start_lua": _preview()
	_update_save()


# 新しい定義のIDを、既存の地形やタイルと衝突しない名前にする。
func _unique(base: String, used: Dictionary) -> String:
	if not used.has(base): return base
	var suffix := 2
	while used.has(base+"_"+str(suffix)): suffix+=1
	return base+"_"+str(suffix)


# ラテン文字と数字は読める形を保ち、それ以外の名前も同じ入力から同じ候補を作る。
func _auto_id(title: String) -> String:
	var name_text := title.strip_edges().to_lower()
	var slug := ""
	var separator := false
	for n in name_text.length():
		var code := name_text.unicode_at(n)
		if (code >= 97 and code <= 122) or (code >= 48 and code <= 57):
			if separator and not slug.is_empty(): slug += "_"
			slug += String.chr(code)
			separator = false
		else:
			separator = true
	if slug.is_empty():
		slug = "terrain_" + name_text.sha256_text().left(10)
	elif slug.unicode_at(0) < 97:
		slug = "terrain_" + slug
	return _unique(slug, _definitions)


# 新規作成も保存するまでは世界のライブラリを書き換えない。
func new_terrain() -> void:
	_leave(_start_new.bind(false))


# 元の地形の見た目と効果を独立した下書きへ写す。
func duplicate_terrain() -> void:
	if _new:
		_message.text = "この地形を複製するには、先に下書きを保存してください。"
		return
	_leave(_start_new.bind(true))


# 元IDから引いたタイルを複製にも明記することで、新しいIDでも同じ外見にする。
func _start_new(copy: bool) -> void:
	var source_id := selected_id
	var record: Dictionary = _definitions.get(source_id,{}).duplicate(true) if copy else {}
	if copy:
		record.name = String(record.get("name",source_id))+" の複製"
		record.tile = Store.tile_id(source_id,record,_tileset)
	else:
		record = {"name":"新しい地形","category":ORIGINAL,"color":"#5f9e4c","tile":Store.tile_id("grass",_definitions.get("grass",{}),_tileset),"move_cost":10,"passable":true,"cost":10,"tags":[],"effects":[]}
	selected_id = _auto_id(record.name)
	_explicit_id = false
	draft = record
	_new = true
	_message.text = ""
	_show_record()


# 新規IDの衝突・入力エラー・書き込み失敗では下書きと元ファイルを維持する。
func save_current() -> bool:
	if _rename_confirm.visible: return false
	var id := form.id_field.text.strip_edges()
	if not Store.valid_id(id):
		_message.text = "IDは英小文字で始め、英小文字・数字・_で入力してください。"
		return false
	var existing := Store.resolve(_common,world,editor.terrain_library_root)
	if (_new or id != selected_id) and existing.has(id):
		_message.text = "このIDは既に使われています。"
		return false
	if not _new and existing.get(selected_id) != _original:
		_message.text = "この地形は別の操作で変わりました。選び直してから保存してください。"
		return false
	if String(draft.get("name","")).strip_edges().is_empty():
		_message.text = "地形の名前を入力してください。"
		return false
	var lua_error := preload("../terrain_lua.gd").validate(String(draft.get("battle_start_lua","")),id)
	if not lua_error.is_empty():
		_message.text = "地形「%s」のLua：%s" % [draft.name,lua_error]
		return false
	if not _new and id != selected_id:
		_request_rename(id)
		return false
	var error := Store.save(world,id,draft,editor.terrain_library_root)
	if not error.is_empty():
		_message.text = error
		return false
	_after_write(id,"この世界に保存しました。")
	return true


# 確認中は地図・作業ファイル・世界の定義をそのまま保持する。
func _request_rename(id: String) -> void:
	_rename_plan = Rename.plan(editor, world, selected_id, id, draft)
	if _rename_plan.has("error"):
		_message.text = _rename_plan.error
		_rename_plan = {}
		return
	_rename_id = id
	var counts: Dictionary = _rename_plan.counts
	_rename_confirm.dialog_text = "「%s」のIDを %s から %s に変更します。\n\n地図　%d か所\n作業レイヤー　%d か所\nパレット　%d か所\n台本　%d か所" % [
		draft.name, selected_id, id, counts.map, counts.layer, counts.palette, counts.script]
	var histories := int(_rename_plan.get("histories", 0))
	if histories > 0:
		_rename_confirm.dialog_text += "\n\n変更後は、この世界の地図タブ %d 件の「元に戻す・やり直し」履歴を消去します。" % histories
	_rename_confirm.popup_centered()


func _cancel_rename() -> void:
	_rename_plan = {}
	_rename_id = ""
	form.id_field.text = selected_id
	_update_save()


func _confirm_rename() -> void:
	if _rename_plan.is_empty(): return
	var error := Rename.apply(editor, _rename_plan)
	_rename_plan = {}
	if not error.is_empty():
		_message.text = error
		return
	_load_world(world, _rename_id)
	_rename_id = ""
	_message.text = "地形IDと使用箇所を書き換えました。"


# 編集後は、この地図に有効な世界と地図側の上書きをもう一度適用する。
func _after_write(id: String, message: String) -> void:
	if editor.map != null and (world==editor.map.world or (world=="共通" and editor.map.world.is_empty())):
		editor.refresh_world_terrains()
	_load_world(world,id)
	_message.text = message


# 使用中の自作IDを消して地図に未定義のマスを残さない。
func request_delete() -> void:
	var count := 0
	var map_world: String = editor.map.world if editor.map!=null else ""
	if (map_world==world or (map_world.is_empty() and world=="共通")) and editor.map!=null:
		var painted_cells := {}
		count = editor.map.terrain.count(selected_id)
		for painted: Dictionary in [editor.map.cover, editor.map.side]:
			for i in painted:
				if painted[i] == selected_id and editor.map.terrain[i] != selected_id: painted_cells[i] = true
		count += painted_cells.size()
	var usage := "この地図の %d マスで使っています。" % count if count>0 else ""
	if _new or not Store.has_local(world,selected_id,editor.terrain_library_root):
		_message.text = usage+"この世界に保存した地形だけを削除できます。"
		return
	if count>0 and not _common.has(selected_id):
		_message.text = usage+"先に使っているマスの地形を変更してください。"
		return
	_deleting = selected_id
	var action := "世界の上書きを削除し、共通の定義に戻します。" if _common.has(selected_id) else "この世界から削除します。"
	_delete.dialog_text = "「%s」を%s%s"%[draft.get("name",selected_id),action,usage]
	_delete.popup_centered()


# 確認したIDだけを消す。失敗時は画面の選択・下書きを保持する。
func _delete_confirmed() -> void:
	if _deleting!=selected_id: return
	var error := Store.remove(world,selected_id,editor.terrain_library_root)
	if not error.is_empty():
		_message.text = error
		return
	_after_write(selected_id,"世界の定義を削除しました。")


# 分類内の上下を入れ替え、世界の表示順だけを保存する。
func move_current(direction: int) -> void:
	if _dirty():
		_message.text = "並べ替える前に下書きを保存してください。"
		return
	var order := _definitions.keys()
	var index := order.find(selected_id)
	if index<0 or direction not in [-1,1]: return
	var other := index+direction
	var category: String = draft.get("category",ORIGINAL)
	while other>=0 and other<order.size() and _definitions[order[other]].get("category",ORIGINAL)!=category: other+=direction
	if other<0 or other>=order.size(): return
	order[index] = order[other]
	order[other] = selected_id
	var error := Store.reorder(world,order,editor.terrain_library_root)
	if error.is_empty(): _after_write(selected_id,"分類内の順番を変更しました。")
	else: _message.text = error


# タイル素材に16枚形式のPNGを取り込んで、作成中の地形の見た目に選ぶ。
func _import_dialog(face := "") -> void:
	var dialog := FileDialog.new()
	dialog.title = "地形タイルを取り込む"
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.filters = PackedStringArray(["*.png ; PNG画像"])
	dialog.use_native_dialog = true
	add_child(dialog)
	dialog.file_selected.connect(func(path): import_tile(path, face); dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered_ratio(0.7)


# PNGの検査に失敗したときは、使っていたタイルのまま理由を表示する。
func import_tile(path: String, face := "") -> void:
	var base := path.get_file().get_basename().to_lower()
	if not Store.valid_id(base): base="tile"
	var used := {}
	for layer: Dictionary in _tileset.layers: used[layer.id]=true
	var id := _unique(base,used)
	var folder := Tiles.dir_of(world,editor.terrain_library_root).path_join("tiles")
	while FileAccess.file_exists(folder.path_join(id+".png")):
		used[id] = true
		id = _unique(base,used)
	var error := Tiles.import_png(world,id,path,{},editor.terrain_library_root)
	if not error.is_empty():
		_message.text = error
		return
	_load_tiles()
	if face in ["top", "cliff"]: form.variants.add_tile(face, id)
	else: _edited("tile",id)
	form.show_record(form.id_field.text,draft,Store.tile_id(selected_id,draft,_tileset))
	_message.text = "タイルを取り込みました。"
