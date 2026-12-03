# VAHREN_GLOW_BENCH=1 で本番の画素試験に続けて、発光の各段階を計る。
extends "res://tests/editor_cutscene_glow_pixels.gd"

const WARMUP := 10
const SAMPLES := 30
const REPEATS := 3
const STAGES := ["直描き", "元画面と空の処理面", "明部抽出まで", "横ぼかしまで", "縦ぼかしまで", "合成まで"]


func _measure(background: Dictionary) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	print("発光の計測、%s、%s、%dx%d、各%dフレーム" % [
		RenderingServer.get_current_rendering_method(), RenderingServer.get_video_adapter_name(),
		_viewport.size.x, _viewport.size.y, SAMPLES * REPEATS])
	for full in [false, true]:
		for count in [1, 4]:
			await _measure_stages(background, full, count)


func _measure_stages(background: Dictionary, full: bool, count: int) -> void:
	var camera := _track("計測のカメラ", "camera", {"zoom": 1.12})
	camera.keys = {"x": [[0.0, 900.0], [3.0, 1020.0]]}
	var tracks := [background, camera]
	for i in count:
		var box := Rect2(Vector2.ZERO, STAGE) if full else Rect2(120 + 300 * i, 260 + 100 * (i % 2), 680, 460)
		var effect := _glow("計測の帯%d" % i, box,
			{"radius": 42.0 + i * 2.0, "threshold": 60.0 + i})
		effect.keys = {"strength": [[0.0, 80.0], [3.0, 220.0]]}
		tracks.append(effect)
	var groups := []
	for stage in STAGES:
		groups.append({"frames": [], "source": 0, "filters": 0})
	for pass_index in REPEATS:
		var order := range(STAGES.size())
		if pass_index % 2 == 1:
			order.reverse()
		for stage in order:
			var selected := tracks.slice(0, 2) if stage == 0 else tracks
			_canvas.present(_shot(selected))
			var group: Dictionary = groups[stage]
			for i in WARMUP + SAMPLES:
				# 本番の通知が続くよう、前の計測用非表示を戻してから時刻を進める。
				for item: Dictionary in _canvas._glows:
					if stage > 0:
						item.display.show()
				var started := Time.get_ticks_usec()
				_canvas.seek(float(i + 1) / 30.0)
				if stage > 0:
					var counts := _prepare_pass(stage)
					if i >= WARMUP:
						group.source += counts.x
						group.filters += counts.y
				await RenderingServer.frame_post_draw
				if i >= WARMUP:
					group.frames.append(float(Time.get_ticks_usec() - started) / 1000.0)
	for stage in STAGES.size():
		var group: Dictionary = groups[stage]
		var frames: Array = group.frames
		frames.sort()
		print("%s %d本 %s | p50 %.3f ms | p95 %.3f ms | 元画面 %d | 処理面 %d" % [
			"全画面" if full else "680×460", count, STAGES[stage],
			frames[frames.size() / 2], frames[ceili(float(frames.size()) * 0.95) - 1],
			group.source, group.filters])


func _prepare_pass(stage: int) -> Vector2i:
	var source := int(_updates_next_frame(_canvas._glow_scene))
	var filters := 0
	for item: Dictionary in _canvas._glows:
		if not item.display.visible:
			continue
		filters += int(_updates_next_frame(item.filter))
		var active_passes := mini(3, stage - 1)
		for i in item.passes.size():
			item.passes[i].visible = i < active_passes
		var copy_index := 0
		for child: Node in item.filter.get_children():
			if child is BackBufferCopy:
				copy_index += 1
				child.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT if copy_index < active_passes else BackBufferCopy.COPY_MODE_DISABLED
		if stage < STAGES.size() - 1:
			item.copy.copy_mode = BackBufferCopy.COPY_MODE_DISABLED
			item.display.hide()
	return Vector2i(source, filters)


func _updates_next_frame(surface: SubViewport) -> bool:
	return surface != null and RenderingServer.viewport_get_update_mode(surface.get_viewport_rid()) == RenderingServer.VIEWPORT_UPDATE_ONCE
