# 素材の窓の検索を、地図エディターの入力と一時ライブラリで確かめる。
extends SceneTree

const Library := preload("res://scripts/library.gd")
const Tiles := preload("res://scripts/editor/tile_library.gd")
const EditorScene := preload("res://scenes/editor.tscn")

var ed: Node
var shop
var world := "試験_素材検索_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
var folder := ProjectSettings.globalize_path(Library.root_dir().path_join(world))
var ok := 0
var ng := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1920, 1080)
	else:
		var viewport := OS.get_environment("VAHREN_ASSET_WINDOW").split("x", false)
		if viewport.size() == 2:
			root.mode = Window.MODE_WINDOWED
			root.size = Vector2i(int(viewport[0]), int(viewport[1]))
	_fixture()
	ed = EditorScene.instantiate()
	root.add_child(ed)
	await _settle()
	for tool in ed.tools:
		if tool.title == "素材":
			shop = tool
	shop.world = world
	ed.set_mode("assets")
	await _settle()
	var entry := _search()
	_check("地図エディターの素材の窓に検索欄がある", entry != null)
	if entry == null:
		await _finish()
		return
	var raw := FileAccess.get_file_as_bytes(folder.path_join("library.json"))
	var unique_index := _ids().find("obj_other")
	_check("名前が一つなら一覧は名前だけを表示し、IDは説明で読める",
		unique_index >= 0 and _list().get_item_text(unique_index) == "別の名前"
		and _list().get_item_tooltip(unique_index).contains("obj_other"))
	await _type("同じ名前")
	_check("名前で同名の物を二つ表示しIDが読める",
		_ids() == ["obj_alpha", "obj_beta"] and _list().get_item_text(0).contains("obj_alpha")
		and _list().get_item_text(1).contains("obj_beta"))
	_check("複数文字を続けて入力できる", _search() == entry and entry.has_focus())
	await _type("  OBJ_BETA  ")
	_check("IDの大文字小文字と前後の空白を吸収する", _ids() == ["obj_beta"])
	await _choose("obj_beta")
	_check("絞り込んだ物を正しいIDで選べる", shop.selected == "obj_beta" and _details_visible())
	_check("同名の素材は検索で一件になっても名前の隣にIDを残す", _list().get_item_text(0).contains("obj_beta"))
	var heading := _node("AssetShelfTitle") as Label
	var copy_id := _node("AssetShelfCopyID") as Button
	_check("設定の見出しは作者がつけた名前、コピーの説明は完全なID", heading != null
		and heading.text == "同じ名前" and copy_id != null and copy_id.tooltip_text.contains("obj_beta"))
	if copy_id != null and DisplayServer.get_name() != "headless":
		var capture := OS.get_environment("VAHREN_ASSET_NAME_SHOT")
		if not capture.is_empty():
			_click(_node("AssetShelfClear") as Control)
			await _settle()
			var snapshot := root.get_texture().get_image()
			print("素材画面の寸法 ", snapshot.get_size())
			_check("素材名とIDの確認画面を記録", snapshot.save_png(capture) == OK)
		var old_clip := DisplayServer.clipboard_get()
		var scroll := ed._options.get_parent() as ScrollContainer
		scroll.ensure_control_visible(copy_id)
		await _settle()
		_click(copy_id)
		await _settle()
		_check("選んだ素材のIDだけをクリップボードにコピーする", DisplayServer.clipboard_get() == "obj_beta")
		DisplayServer.clipboard_set(old_clip)
		scroll.scroll_vertical = 0
		await _settle()
	await _type("見つからない")
	_check("該当なしを表示し、選択外の設定欄を隠す",
		_ids().is_empty() and _node("AssetShelfSearchStatus").text.contains("該当なし")
		and not _details_visible())
	_check("絞り込みだけでは素材台帳に書き込まない",
		raw == FileAccess.get_file_as_bytes(folder.path_join("library.json")))
	var clear_search := _node("AssetShelfClear") as Button
	_click(clear_search)
	await _settle()
	_check("解除で三件に戻り元のIDと検索欄のフォーカスを保つ",
		_search().text.is_empty() and _search().has_focus() and clear_search.disabled and _ids().size() == 3
		and shop.selected == "obj_beta" and _details_visible())
	await _type("OBJ_BETA")
	var category := _node("AssetShelfObjectCategory") as LineEdit
	category.text = "選んだ物だけ変更"
	category.text_submitted.emit(category.text)
	await _settle()
	var objects: Dictionary = Library.load_world(world).objects
	_check("既存の物の編集は対象IDだけを更新する",
		objects.obj_beta.category == "選んだ物だけ変更" and objects.obj_alpha.category == "元の分類")
	_check("編集した既存の物を地図に置ける",
		ed.place_object("obj_beta", Vector2i(4, 4)) and ed.map.objects[-1].id == "obj_beta")
	await _type("同じ名前")
	var capture := OS.get_environment("VAHREN_ASSET_SHELF_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check("素材の検索の実画面を保存", root.get_texture().get_image().save_png(capture) == OK)

	await _type("OBJ_BETA")
	await _tab(1)
	_check("コマ送りのタブは独立した初期検索", _search().text.is_empty() and _ids().size() == 2)
	await _type("同じ名前")
	_check("連番を名前で検索", _ids() == ["anim_alpha", "anim_beta"])
	await _type("anim_beta")
	_check("連番をIDで検索", _ids() == ["anim_beta"])
	await _choose("anim_beta")
	var fps := _node("AssetShelfAnimationFPS") as SpinBox
	fps.value = 18
	var anims: Dictionary = Library.load_world(world).anims
	var anim := Library.load_anim("anim_beta")
	_check("検索した既存の連番は素材として読み込める", int(anim.get("frames", 0)) == 2 and int(anim.get("fps", 0)) == 18)
	_check("検索した連番の速度だけ変更", anims.anim_beta.fps == 18 and anims.anim_alpha.fps == 12)

	await _tab(2)
	await _type("同じ名前")
	_check("音を名前で検索", _ids() == ["sound_alpha", "sound_beta"])
	await _type("sound_beta")
	_check("音をIDで検索", _ids() == ["sound_beta"])
	await _choose("sound_beta")
	var remove := _node("AssetShelfSoundRemove") as Button
	_click(remove)
	await _settle()
	_check("絞った音だけ消え、元の音は残る",
		Library.load_world(world).sounds.keys() == ["sound_alpha"] and _ids().is_empty())

	await _tab(3)
	await _type("同じ名前")
	_check("地形タイルを名前で検索", _ids() == ["tile_alpha", "tile_beta"])
	await _type("tile_beta")
	_check("地形タイルをIDで検索", _ids() == ["tile_beta"])
	await _choose("tile_beta")
	var tile_name := _node("AssetShelfTileName") as LineEdit
	tile_name.text = "選んだタイルだけ変更"
	tile_name.text_submitted.emit(tile_name.text)
	await _settle()
	var tiles := Tiles.tiles_of(world)
	_check("検索した地形タイルの名前だけ変更", tiles.tile_beta.name == tile_name.text and tiles.tile_alpha.name == "同じ名前")
	_check("検索後も既存の地形タイルを地図に使用できる", ed.tileset.layer_ids.has("tile_beta"))
	await _tab(0)
	_check("元のタブへ戻るとそのタブの検索語を復元", _search().text == "OBJ_BETA" and _ids() == ["obj_beta"])
	await _tab(1)
	_check("別タブも自分の検索語を復元", _search().text == "anim_beta" and _ids() == ["anim_beta"])
	await _finish()


func _fixture() -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var frame := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	for i in [1, 2]:
		frame.fill(Color.TRANSPARENT)
		frame.fill_rect(Rect2i(4, 4, 2 * i, 6), Color.LIGHT_GREEN)
		frame.save_png(folder.path_join("frame%d.png" % i))
	var lib := {"format": "vahren-library", "version": 1, "world": world, "objects": {}, "anims": {}, "sounds": {}}
	for suffix in ["alpha", "beta", "other"]:
		var id: String = "obj_" + suffix
		lib.objects[id] = {"id": id, "name": "別の名前" if suffix == "other" else "同じ名前",
			"category": "元の分類", "image": "res://assets/tiles_iso/grass.png", "foot": [16, 8]}
		if suffix == "other":
			continue
		lib.anims["anim_" + suffix] = {"name": "同じ名前", "sequence": ["frame1.png", "frame2.png"], "fps": 12}
		lib.sounds["sound_" + suffix] = {"name": "同じ名前", "file": "sounds/test.wav"}
	var file := FileAccess.open(folder.path_join("library.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(lib))
	file.close()
	for suffix in ["alpha", "beta"]:
		_check("一時ライブラリに地形タイル " + suffix,
			Tiles.import_png(world, "tile_" + suffix, "res://assets/tiles_iso/grass.png", {"name": "同じ名前"}).is_empty())


func _finish() -> void:
	if is_instance_valid(ed):
		ed.free()
	for file in DirAccess.get_files_at(folder.path_join("tiles")):
		DirAccess.remove_absolute(folder.path_join("tiles").path_join(file))
	DirAccess.remove_absolute(folder.path_join("tiles"))
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("素材の検索：成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng > 0))


func _node(id: String) -> Node:
	return ed.find_child(id, true, false)


func _search() -> LineEdit:
	return _node("AssetShelfSearch") as LineEdit


func _list() -> ItemList:
	return _node("AssetShelfList") as ItemList


func _ids() -> Array[String]:
	var ids: Array[String] = []
	for i in _list().item_count:
		ids.append(_list().get_item_metadata(i))
	return ids


func _details_visible() -> bool:
	return (_node("AssetShelfDetails") as Control).is_visible_in_tree()


func _tab(index: int) -> void:
	_click(_node("AssetShelfTab%d" % index) as Control)
	await _settle()


func _choose(id: String) -> void:
	var index := _ids().find(id)
	if index >= 0:
		_click(_list(), _list().get_item_rect(index).get_center())
		await _settle()


func _type(value: String) -> void:
	var entry := _search()
	_click(entry)
	entry.select_all()
	for letter in value:
		var event := InputEventKey.new()
		event.pressed = true
		event.unicode = letter.unicode_at(0)
		root.push_input(event, true)
	await _settle()


func _click(control: Control, point := Vector2(-1, -1)) -> void:
	if point == Vector2(-1, -1):
		point = control.size * 0.5
	var position := control.get_global_transform_with_canvas() * point
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = position
		event.global_position = position
		event.pressed = pressed
		root.push_input(event, true)


func _settle() -> void:
	for i in 4:
		await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw


func _check(label: String, passed: bool) -> void:
	if passed:
		ok += 1
	else:
		ng += 1
	print(("OK " if passed else "NG ") + label)
