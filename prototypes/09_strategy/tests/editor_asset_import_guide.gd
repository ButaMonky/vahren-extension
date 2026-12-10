# #863：画像の取り込みで、入れる世界と取り込んだ後の置き方を知らせる。「今すぐ置く」で物モードに移って選ぶ。
extends SceneTree

const Library := preload("res://scripts/library.gd")
var ok := 0
var ng := 0

func check(label: String, passed: bool) -> void:
	if passed: ok += 1
	else: ng += 1
	print("OK " if passed else "NG ", label)

func settle() -> void:
	for i in 4: await process_frame

func _remove_tree(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for f in dir.get_files(): dir.remove(f)
	for d in dir.get_directories(): _remove_tree(path.path_join(d))
	DirAccess.remove_absolute(path)

func _initialize() -> void:
	await process_frame
	root.size = Vector2i(1920, 1080)
	var ed: Node = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	await settle()
	ed.new_tab(24, 16)
	ed.set_mode("assets")
	await settle()
	var tool = ed.tools[ed._tool_numbers.tool_assets]
	var world := "__import_guide_%d" % OS.get_process_id()
	var folder := ProjectSettings.globalize_path(Library.ROOT.path_join(world))
	DirAccess.make_dir_recursive_absolute(folder)
	tool.world = world
	ed._select_tool(ed.tool_i)
	await settle()
	var target: Label = ed.find_child("AssetImportTarget", true, false)
	check("取り込む前に入れる世界を出す", target != null and target.text.contains(world) and target.text.contains("取り込んだ物"))
	var png := ProjectSettings.globalize_path("user://guide_%s.png" % world)
	var img := Image.create_empty(20, 30, false, Image.FORMAT_RGBA8)
	img.fill(Color.ORANGE)
	img.save_png(png)
	tool._import_objects(PackedStringArray([png]))
	await settle()
	var id: String = tool.last_imported
	var done: Label = ed.find_child("AssetImportDone", true, false)
	check("取り込んだ後に世界と分類を知らせる", done != null and done.text.contains(world) and done.text.contains("取り込んだ物"))
	var place: Button = ed.find_child("AssetPlaceNow", true, false)
	check("「今すぐ置く」がある", place != null)
	if place: place.pressed.emit()
	await settle()
	var object_tool = ed.tools[ed._tool_numbers.tool_object]
	check("物モードへ移って取り込んだ物を選ぶ", ed.mode == "object" and object_tool.current == id)
	check("物のパレットに足される", id in ed._height_ui.object_palette.ids())
	ed._height_ui.object_palette.remove(id)
	DirAccess.remove_absolute(png)
	ed.queue_free()
	await settle()
	_remove_tree(folder)
	print("素材の取り込みの案内の試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)
