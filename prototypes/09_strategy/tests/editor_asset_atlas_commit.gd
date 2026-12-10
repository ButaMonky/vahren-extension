# 古い台帳が使う画像と、取り込みを再試行した後の画像を確かめる。
extends SceneTree

const Library := preload("res://scripts/library.gd")
const Tiles := preload("res://scripts/editor/tile_library.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	await process_frame
	var ed: Node = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	for i in 3:
		await process_frame
	ed.new_tab(24, 16)
	ed.set_mode("assets")
	var tool = ed.tools[ed._tool_numbers.tool_assets]
	var world := "__atlas_commit_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	tool.world = world
	var folder := ProjectSettings.globalize_path(Library.ROOT.path_join(world))
	var test_path := ProjectSettings.globalize_path("user://green_%s.png" % world)
	DirAccess.make_dir_recursive_absolute(folder)
	var initial := Image.create_empty(32, 16, false, Image.FORMAT_RGBA8)
	initial.fill_rect(Rect2i(0, 0, 16, 16), Color.RED)
	initial.fill_rect(Rect2i(16, 0, 16, 16), Color.BLUE)
	var base := {"format": "vahren-library", "version": 1, "world": world, "atlas": "atlas.png",
		"objects": {"atlas_test_red": {"name": "旧い赤", "atlas": [0, 0, 16, 16], "foot": [8, 14],
		"connect": "wall", "links": {"0": [16, 0, 16, 16], "1": "link.png"}}}}
	_check(initial.save_png(folder.path_join("atlas.png")) == OK and Tiles._write(world, base).is_empty(),
		"既存形式の台帳と画像を用意する")
	var original_bytes := FileAccess.get_file_as_bytes(folder.path_join("atlas.png"))
	var green := Image.create_empty(50, 50, false, Image.FORMAT_RGBA8)
	green.fill(Color.GREEN)
	_check(green.save_png(test_path) == OK, "次に取り込むPNGを用意する")
	tool._import_objects(PackedStringArray([test_path]))
	var committed := Library.load_world(world)
	var all := Library.load_objects()
	var id := test_path.get_file().get_basename()
	_check(committed.get("atlas", "") != "atlas.png" and FileAccess.get_file_as_bytes(folder.path_join("atlas.png")) == original_bytes,
		"新しい台帳は別名の画像を指し、旧画像の内容が変わらない")
	_check(committed.get("objects", {}).has(id) and all.get(id, {}).has("_img")
		and all[id]._img.get_pixel(8, 8).is_equal_approx(Color.GREEN),
		"取り込んだ物を通常の素材読み込みで開ける")
	_check(_red_and_link_unchanged(committed, all), "旧い赤、連結の青、ファイル形式の連結参照を維持する")

	var active_atlas: String = committed.get("atlas", "")
	_check(tool._save(committed, []) and Library.load_world(world).get("atlas") == active_atlas,
		"画像を足さない保存は画像シートを作り直さない")
	var manifest := folder.path_join("library.json")
	var original_manifest := manifest + ".held"
	if DirAccess.rename_absolute(manifest, original_manifest) == OK:
		DirAccess.make_dir_absolute(manifest)
		tool._import_objects(PackedStringArray([test_path]))
		_check(tool.last_message.contains("素材台帳") and not tool.last_message.contains("取り込みました")
			and tool.selected == id, "台帳の更新失敗を伝え、成功した物として選ばない")
		DirAccess.remove_absolute(manifest)
		DirAccess.rename_absolute(original_manifest, manifest)
		var recovered := Library.load_world(world)
		_check(recovered.atlas == active_atlas and _red_and_link_unchanged(recovered, Library.load_objects()),
			"失敗した取り込みが確定済みの素材を壊さない")
	else:
		_check(false, "台帳の更新失敗を再現する")
	ed.queue_free()
	await process_frame
	for file: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	DirAccess.remove_absolute(test_path)
	print("素材画像の安全な更新：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _red_and_link_unchanged(lib: Dictionary, all: Dictionary) -> bool:
	var def: Dictionary = lib.get("objects", {}).get("atlas_test_red", {})
	var loaded: Dictionary = all.get("atlas_test_red", {})
	var rect: Array = def.get("atlas", [])
	return rect.map(func(value: Variant) -> int: return int(value)) == [0, 0, 16, 16] \
		and def.get("links", {}).get("1") == "link.png" \
		and loaded.has("_img") and loaded._img.get_pixel(8, 8).is_equal_approx(Color.RED) \
		and loaded.get("_link_img", {}).has(0) and loaded._link_img[0].get_pixel(8, 8).is_equal_approx(Color.BLUE)


func _check(good: bool, label: String) -> void:
	if good:
		passed += 1
	else:
		failed += 1
		print("NG ", label)
