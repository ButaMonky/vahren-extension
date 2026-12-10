# 旧作品の粒子を演出画面で開き、風と空気抵抗を入力して試遊・保存する。
# 途中の時刻に戻ったときと、作品を開き直したときの粒の位置を比べる。
extends "res://tests/editor_cutscene_particles.gd"


func _run() -> void:
	root.size = Vector2i(STAGE)
	folder = "user://particle-wind-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	var shot := _art()
	shot.tracks.append({"id":"embers", "kind":"particle", "start":0.0, "end":3.0,
		"emitter":{"rate":12.0, "lifetime":2.0, "angle":0.0, "spread":12.0,
			"speed":230.0, "gravity":80.0, "seed":13},
		"properties":{"x":850.0, "y":740.0, "size":24.0, "color":"#ffbb56"}})
	editor.initial_data.events[0].nodes[0].shot = shot
	var before_open := Cuts.upgrade_layer_order(shot).duplicate(true)
	root.add_child(editor)
	var events = editor._open_events()
	var work = events._shot
	work.select_track(Workbench.KeyTools.track_index(work.shot, "embers"))
	_press(work._fields, "素材と時間", true)
	await process_frame
	var settings := {"wind_angle":90.0, "wind_strength":420.0, "drag":1.5}
	var fields := {}
	for key: String in settings:
		var field := work.find_child("ParticleEmitter_" + key, true, false) as SpinBox
		if field != null and is_zero_approx(field.value):
			fields[key] = field
	if _check(fields.size() == 3 and work.shot == before_open and not editor._dirty,
			"旧作品を開くと三つの欄がゼロで、元の作品は変わらない"):
		await _edit_and_save(editor, work, settings, fields)
	editor.free()
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("粒子の風と空気抵抗の編集　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


# 実際の数値欄と再生ボタンを操作し、プレビューに渡った粒を読む。
func _edit_and_save(editor, work, settings: Dictionary, fields: Dictionary) -> void:
	work.seek(1.25)
	var still := _preview_points(work)
	for key: String in settings:
		fields[key].value = settings[key]
	var windy := _preview_points(work)
	_check(editor._dirty and not windy.is_empty() and windy != still, "入力した風と抵抗で下見の粒が移動する")
	_press(work, "再生")
	await process_frame
	await process_frame
	_press(work, "一時停止", true)
	var stopped: float = work.time
	await process_frame
	_check(not work._playing and stopped > 1.25 and is_equal_approx(stopped, work.time), "再生し、一時停止すると時刻が固定される")
	work.seek(2.0)
	work.seek(1.25)
	_check(_preview_points(work) == windy, "巻き戻しで元と同じ時刻の粒を再現する")
	var capture := OS.get_environment("VAHREN_PARTICLE_WIND_CAPTURE")
	if not capture.is_empty():
		fields.drag.get_parent().get_parent().get_parent().ensure_control_visible(fields.drag)
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "風と抵抗の設定画面を記録する")
	var path := folder.path_join("scenario.json")
	var reopened := Author.new()
	if _check(editor.doc.save(path) == OK and reopened.open(path) == OK, "入力した作品を保存して開き直せる"):
		var loaded: Dictionary = reopened.data.events[0].nodes[0].shot
		var emitter: Dictionary = loaded.tracks[Workbench.KeyTools.track_index(loaded, "embers")].emitter
		_check(is_equal_approx(emitter.wind_angle, settings.wind_angle)
			and is_equal_approx(emitter.wind_strength, settings.wind_strength)
			and is_equal_approx(emitter.drag, settings.drag) and _points(loaded, 1.25) == windy,
			"保存した三つの値と再生時の粒の位置が一致する")


# 実際の下見画面が評価した発生器から、表示する粒を取り出す。
func _preview_points(work) -> PackedVector3Array:
	var emitters: Array = work._canvas._pose.particles
	return Cuts.particle_points(emitters[0]) if not emitters.is_empty() else PackedVector3Array()
