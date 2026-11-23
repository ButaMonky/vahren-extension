# 確認用：サウンドテストの画面を書き出す
extends SceneTree
func _initialize() -> void:
	var ui = load("res://scenes/sound_test.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	ui.track_list.select(1)
	ui._play()
	ui.metro.button_pressed = true
	for i in 120:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/snd.png")
	quit()
