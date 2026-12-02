# 試験：Pixelorama を起動し、VahrenExport を読み込んで、書き出しを確かめる
extends Node

var ok := 0
var ng := 0

func check(label: String, c: bool) -> void:
	if c: ok += 1; print("OK ", label)
	else: ng += 1; print("NG ", label)

var root: Window
func process_frame_wait() -> void:
	await get_tree().process_frame

func quit(code := 0) -> void:
	get_tree().quit(code)

func _ready() -> void:
	if OS.get_environment("VX_ZIP") == "": return
	root = get_tree().root
	var Global = root.get_node("Global")
	for i in 60: await get_tree().process_frame
	var zip := OS.get_environment("VX_ZIP")
	var out := OS.get_environment("VX_OUT")
	DirAccess.make_dir_recursive_absolute("user://extensions")
	DirAccess.copy_absolute(zip, ProjectSettings.globalize_path("user://extensions/VahrenExport.zip"))
	var ext_node = root.find_child("Extensions", true, false)
	check("Pixelorama の拡張機能の係がある", ext_node != null)
	await ext_node._add_extension("VahrenExport.zip")
	var e = ext_node.extensions.get("VahrenExport.zip")
	check("拡張機能を読める", e != null)
	e.enabled = true
	await ext_node.enable_extension(e)
	for i in 5: await get_tree().process_frame
	var main = ext_node.get_children().filter(func(n): return n.name == "VahrenExport")
	check("拡張機能の入口ができる", main.size() == 1)
	var m = main[0]
	var fm: PopupMenu = Global.top_menu_container.file_menu
	var found := false
	for i in fm.item_count:
		if fm.get_item_text(i) == "迫真戦記へ書き出す…": found = true
	check("ファイル メニューに「迫真戦記へ書き出す…」", found)
	# 作品：32×32、2 コマ、タグ 1 つ
	var api = root.get_node("ExtensionsApi")
	var no_frames: Array[Frame] = []
	var p = api.project.new_project(no_frames, "Test Flag", Vector2(32, 32))
	Global.tabs.add_tab(p.name)
	api.project.current_project = p
	for i in 3: await get_tree().process_frame
	var cel = p.frames[0].cels[0]
	var img := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(4, 4, 8, 6), Color(0.85, 0.34, 0.24))
	cel.image = ImageExtended.create_from_image(img)
	var f2 = p.new_empty_frame()
	var img2 := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	img2.fill_rect(Rect2i(4, 4, 12, 6), Color(0.85, 0.34, 0.24))
	f2.cels[0].image = ImageExtended.create_from_image(img2)
	f2.duration = 2.0
	p.frames.append(f2)
	var tag := AnimationTag.new("待機", Color.BLUE, 1, 2)
	var tags: Array[AnimationTag] = [tag]
	p.animation_tags = tags
	print("塗った範囲 ", p.frames[0].cels[0].get_image().get_used_rect(), " ", p.frames[1].cels[0].get_image().get_used_rect(), " 大きさ ", p.size, " 見える ", p.layers[0].is_visible_in_hierarchy())
	var test_img = m.dialog.Exporter.frame_image(p, p.frames[0])
	print("重ねた絵 ", test_img.get_used_rect())
	var d = m.dialog
	d.menu_item_clicked()
	await get_tree().process_frame
	check("窓が開く（ID は名前から）", d.visible and d._id.text == "test_flag")
	check("足元の既定は下の真ん中", int(d._foot_x.value) == 16 and int(d._foot_y.value) == 31)
	DirAccess.make_dir_recursive_absolute(out.path_join("共通"))
	var lf := FileAccess.open(out.path_join("共通/library.json"), FileAccess.WRITE)
	lf.store_string('{"objects": {"tree": {"name": "木"}}, "sounds": {}}')
	lf.close()
	d._root.text = out
	d._foot_y.value = 28
	d._export()
	for i in 3: await get_tree().process_frame
	var lib = JSON.parse_string(FileAccess.get_file_as_string(out.path_join("共通/library.json")))
	var a: Dictionary = lib.get("anims", {}).get("test_flag", {})
	check("library.json に書かれる", not a.is_empty())
	check("ほかの中身は残る", lib.objects.has("tree") and lib.has("sounds"))
	check("2 コマの絵", a.get("sequence", []).size() == 2 and FileAccess.file_exists(out.path_join("共通/anims/test_flag/002.png")))
	check("足元（16, 28）", a.get("foot", []).map(func(v): return int(v)) == [16, 28])
	check("コマごとの表示時間", a.has("durations_ms") and absi(int(a.durations_ms[1]) - int(a.durations_ms[0]) * 2) <= 1)
	check("タグは区切りに（0 から数える）", a.get("tags", {}).get("待機", []).map(func(v): return int(v)) == [0, 1])
	var saved: Image = Image.load_from_file(out.path_join("共通/anims/test_flag/002.png"))
	check("絵の中身（2 コマ目は横に長い）", saved != null and saved.get_pixel(14, 6).a > 0.5 and saved.get_size() == Vector2i(32, 32))
	check("設定は作品に残る", String(p.user_data).contains("\"vahren\"") and String(p.user_data).contains("test_flag"))
	# 表示メニューで格子
	m.overlay.visible = true
	Global.camera.zoom = Vector2(12, 12)
	Global.camera.offset = Vector2(16, 20)
	for i in 10: await get_tree().process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/pxo_overlay.png")
	d.menu_item_clicked()
	for i in 5: await get_tree().process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/pxo_dialog.png")
	print("VahrenExport：成功 %d、失敗 %d" % [ok, ng])
	quit(1 if ng > 0 else 0)
