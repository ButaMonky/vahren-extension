# #772：データの窓が画面に収まり、OK ボタンが見える。長いタブはタブの中でスクロールする。
extends "res://tests/editor_menu_merge.gd"

func inside(rect: Rect2, screen: Vector2) -> bool:
	return rect.position.x >= 0 and rect.position.y >= 0 and rect.end.x <= screen.x + 0.5 and rect.end.y <= screen.y + 0.5


func _initialize() -> void:
	await settle()
	temp_dir = OS.get_temp_dir().path_join("data-window-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	for screen_size in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = screen_size
		await start_editor()
		ed._open_path("res://data/maps/valley.json")
		await settle()
		var label := "%d×%d" % [screen_size.x, screen_size.y]
		for tab in 3:
			ed.open_data_window(tab)
			await settle()
			var window: Window = ed.data_window
			var screen: Vector2 = ed.get_viewport().get_visible_rect().size
			var rect := Rect2(Vector2(window.position), Vector2(window.size))
			check(label + " タブ%d：窓が画面の中" % tab, inside(rect, screen))
			var ok_button: Button = window.get_ok_button()
			var ok_rect := Rect2(Vector2(window.position) + ok_button.get_global_rect().position, ok_button.size)
			check(label + " タブ%d：OK ボタンが画面の中" % tab, ok_button.is_visible_in_tree() and inside(ok_rect, screen))
			window.hide()
		var tabs: TabContainer = ed.data_window.find_child("Tabs", true, false)
		var names := []
		for k in tabs.get_tab_count(): names.append(tabs.get_tab_title(k))
		check(label + "：タブの名前は今まで通り", names.slice(0, 3) == ["この地図", "地形の種類", "効果"])
		check(label + "：タブの中身はスクロールの中", tabs.get_child(1) is ScrollContainer and tabs.get_child(1).get_child(0).get_child_count() > 0)
		ed.queue_free()
		await settle()
	print("データの窓の大きさ：成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng != 0))
