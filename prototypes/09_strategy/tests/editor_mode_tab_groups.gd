# #815：モードのタブは「この地図」と「素材を作る」の2組に分けて見せる。
extends SceneTree

var ok := 0
var ng := 0

func check(label: String, passed: bool) -> void:
	if passed: ok += 1
	else: ng += 1
	print("OK " if passed else "NG ", label)

func _initialize() -> void:
	await process_frame
	root.size = Vector2i(1920, 1080)
	var ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	for i in 6: await process_frame
	var tabs: TabBar = ed.find_child("ModeTabs", true, false)
	check("タブは今までどおり9つ", tabs.tab_count == 9)
	check("素材を作るタブの説明に「素材を作る」", tabs.get_tab_tooltip(6).begins_with("素材を作る"))
	check("地図のタブの説明は「この地図を編集」", tabs.get_tab_tooltip(0) == "この地図を編集します")
	var image: Image = root.get_texture().get_image()
	var r := tabs.get_tab_rect(6)
	var p := Vector2i(tabs.global_position + Vector2(r.position.x - 1, r.size.y * 0.5))
	var c := image.get_pixelv(p)
	check("素材を作るタブの前に琥珀色の区切り線（%s）" % c, c.r > 0.6 and c.b < 0.45)
	var under := image.get_pixelv(Vector2i(tabs.global_position + Vector2(r.get_center().x, r.end.y - 1)))
	check("素材を作るタブの下に琥珀色の帯", under.r > 0.6 and under.b < 0.45)
	var r0 := tabs.get_tab_rect(1)
	var under0 := image.get_pixelv(Vector2i(tabs.global_position + Vector2(r0.get_center().x, r0.end.y - 1)))
	check("地図のタブの下に帯はない", not (under0.r > 0.6 and under0.b < 0.45))
	ed.queue_free()
	for i in 3: await process_frame
	print("モードのタブの組の試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)
