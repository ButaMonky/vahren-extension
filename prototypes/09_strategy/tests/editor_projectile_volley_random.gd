# 技エディターで散布を選び、下見を巻き戻し、再読込した技を通常戦闘で使う。
extends "res://tests/editor_projectile_volley_fan.gd"


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	if not _check(_press(editor, "技を作る…"), "技を作る画面を開く"):
		_finish()
		return
	var dialog := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	if not _check(_press(dialog, "貫通弾を追加"), "散布する貫通弾を作る"):
		_finish()
		return
	_toggle(dialog).button_pressed = true
	var angle := _number(dialog, "FanDegrees")
	var pattern := dialog.find_child("SkillVolleyDirectionPattern", true, false) as OptionButton
	if not _check(pattern != null and angle != null and pattern.selected == 0, "以前と同じ等間隔の初期設定"):
		_finish()
		return
	_number(dialog, "ShotCount").value = 1
	_check(not angle.editable, "1発の等間隔では角度欄を無効にする")
	pattern.select(1)
	pattern.item_selected.emit(1)
	_check(angle.editable, "1発でもランダム散布なら角度を指定できる")
	angle.value = 80.0
	var timeline := dialog.find_child("SkillPreviewTime", true, false) as HSlider
	var preview := dialog.find_child("SkillPreview", true, false) as Control
	timeline.value = 0.65
	var single: Dictionary = preview.call("volley_flight_frame")
	_check(single.get("shots", PackedVector2Array()).size() == 1
		and not is_equal_approx(single.shots[0].y, single.target.y), "1発の下見も照準からずれた弾道になる")
	_number(dialog, "ShotCount").value = 3
	_number(dialog, "ShotInterval").value = 0.35
	_number(dialog, "Recovery").value = 0.6
	dialog.find_child("SkillShotSpeed", true, false).value = 5.0
	timeline.value = 1.28
	var spread: Dictionary = preview.call("volley_flight_frame")
	timeline.value = 0.2
	var earlier: Dictionary = preview.call("volley_flight_frame")
	timeline.value = 1.28
	_check(spread.shots.size() == 3 and earlier.shots.is_empty() and preview.call("volley_flight_frame") == spread,
		"下見を巻き戻しても3発の散布例は同じ位置に戻る")
	var capture := OS.get_environment("VAHREN_RANDOM_VOLLEY_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		_check(dialog.get_texture().get_image().save_png(capture) == OK, "ランダム散布の角度範囲と発射例を撮影")
	var id: String = dialog._active
	var path := "user://volley-random-%d.json" % OS.get_process_id()
	var reopened := Editor.Document.new()
	var saved := editor.doc.save(path) == OK and reopened.open(path) == OK
	DirAccess.remove_absolute(path)
	if _check(saved and reopened.data.battle_skills[id].projectile_volley.fan_random
			and is_equal_approx(float(reopened.data.battle_skills[id].projectile_volley.fan_degrees), 80.0),
			"作品を開き直してランダム散布と全角度80度を保つ"):
		dialog.queue_free()
		editor.queue_free()
		await process_frame
		await _battle(reopened.data.battle_skills[id])
	_finish()
