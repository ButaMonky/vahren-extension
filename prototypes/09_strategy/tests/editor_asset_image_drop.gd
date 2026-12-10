# 物の素材棚に落とした複数の画像が、元画像を取り除いても素材として読み直せることを確認する。
extends SceneTree

const Library := preload("res://scripts/library.gd")
const DropPaths := preload("res://scripts/editor/image_drop_paths.gd")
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
	var shelf = ed.tools[ed._tool_numbers.tool_assets]
	var marker := "__asset_drop_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	shelf.world = marker
	var atlas_dir := ProjectSettings.globalize_path(Library.root_dir().path_join(marker))
	var source := ProjectSettings.globalize_path("user://".path_join(marker))
	var inner := source.path_join(marker + "_3")
	DirAccess.make_dir_recursive_absolute(inner)
	var second := source.path_join(marker + "_2.PNG")
	var third := inner.path_join(marker + "_3.png")
	var tenth := source.path_join(marker + "_10.png")
	var ignored := source.path_join("説明.txt")
	var text_file := FileAccess.open(ignored, FileAccess.WRITE)
	text_file.store_string("画像ではない")
	text_file.close()
	_write_png(second, Color.RED)
	_write_png(third, Color.BLUE)
	_write_png(tenth, Color.GREEN)
	var first_explicit := DropPaths.collect(PackedStringArray([tenth, source, second, ignored]))
	_check(first_explicit == PackedStringArray([tenth, second, third]),
		"先に指定したファイルの順を保ち、フォルダと重複したファイルを除く")
	var signal_paths := PackedStringArray([source, second, third, ignored])
	ed.get_window().files_dropped.emit(signal_paths)
	await process_frame
	var library := Library.load_world(marker)
	var objects: Dictionary = library.get("objects", {})
	_check(objects.size() == 3 and shelf.selected == tenth.get_file().get_basename(),
		"フォルダと重複したファイルを一度ずつ、自然順で取り込む")
	for path: String in [second, third, tenth, ignored]:
		DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(inner)
	DirAccess.remove_absolute(source)
	var loaded := Library.load_objects()
	for entry: Array in [[second, Color.RED], [third, Color.BLUE], [tenth, Color.GREEN]]:
		var item: Dictionary = loaded.get(String(entry[0]).get_file().get_basename(), {})
		_check(item.has("_img") and item._img.get_pixel(2, 2).is_equal_approx(entry[1]),
			"元画像が無くても素材棚の保存先から画像を開ける")
	ed.get_window().files_dropped.emit(PackedStringArray([source, ignored]))
	_check(Library.load_world(marker).get("objects", {}).size() == 3, "使えるPNGがないドロップは確定済み素材を変更しない")
	ed.queue_free()
	await process_frame
	if DirAccess.dir_exists_absolute(atlas_dir):
		for path in DirAccess.get_files_at(atlas_dir):
			DirAccess.remove_absolute(atlas_dir.path_join(path))
		DirAccess.remove_absolute(atlas_dir)
	print("物の素材棚への画像ドロップ：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _write_png(path: String, color: Color) -> void:
	var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(color)
	_check(img.save_png(path) == OK, "確認用のPNGを保存")


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", label)
