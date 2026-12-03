# 通常の戦闘画面の描画から、色調と足元の影の画素を比較する。
extends "res://tests/check_motion_battle.gd"


func _run() -> void:
	var bridge := root.get_node("Bridge")
	var stage: Dictionary = Data.load_json("res://data/stage_motion.json")
	stage.map = "maps/town_workshop_bridge.json"
	stage._seed = 41902
	bridge.battle_request = {"stage": stage}
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var battle := current_scene
	battle.paused = true
	battle.set_process(false)
	var view: Node2D = battle.view
	var foot: Vector2 = view.foot_of(0)
	battle.camera.position = foot
	battle.camera.zoom = Vector2.ONE * 3.0
	battle.camera.force_update_scroll()
	view.advance(0.0)
	battle.gimmick_view.update(0.0, 0.0)
	var tone: CanvasModulate = battle.gimmick_view._modulate
	_check(tone.color.is_equal_approx(Color("#c8d4ec").lerp(Color.BLACK, 0.22)),
		"地図の雨の台本から、指定した色と暗さが適用される")
	var rainy := await _screen()
	tone.color = Color.WHITE
	var neutral := await _screen()
	var pixels_per_point := Vector2(neutral.get_size()) / view.get_viewport_rect().size
	var floor_at := Vector2i((view.get_canvas_transform() * foot) * pixels_per_point)
	var ground := Rect2i(floor_at + Vector2i(40, 34), Vector2i(44, 24))
	_check(_darker_pixels(rainy, neutral, ground) > 100, "雨の色調が実際の地面の画像を暗くする")
	view.batcher.set_shadow_kind(-1)
	view.advance(0.0)
	var no_shadow := await _screen()
	var footprint := Rect2i(floor_at - Vector2i(33, 16), Vector2i(66, 33))
	var shadow_pixels := _darker_pixels(neutral, no_shadow, footprint)
	print("足元で影により暗くなった画素数 ", shadow_pixels)
	_check(shadow_pixels > 40, "足元の影が実際の描画に出る")
	bridge.battle_request.clear()
	battle.queue_free()
	await process_frame
	print("水路の街の描画　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _screen() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _darker_pixels(a: Image, b: Image, bounds: Rect2i) -> int:
	var count := 0
	var rect := bounds.intersection(Rect2i(Vector2i.ZERO, a.get_size()))
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			if p.get_luminance() + 0.035 < q.get_luminance():
				count += 1
	return count
