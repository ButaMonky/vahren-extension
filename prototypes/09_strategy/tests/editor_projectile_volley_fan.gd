# 扇の角度を技エディターから保存し、実際の弾の下見を確かめる。
extends "res://tests/editor_projectile_volley.gd"


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	if not _check(_press(editor, "技を作る…"), "技を作る画面を開く"):
		_finish()
		return
	var dialog := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	if not _check(_press(dialog, "貫通弾を追加"), "扇に広げる貫通弾を作る"):
		_finish()
		return
	_toggle(dialog).button_pressed = true
	var angle := _number(dialog, "FanDegrees")
	if not _check(angle != null and angle.is_visible_in_tree() and angle.value == 0.0, "貫通弾の角度は0度から変更できる"):
		_finish()
		return
	_number(dialog, "ShotCount").value = 1
	_check(not angle.editable, "一発の場合は角度を編集しない")
	_number(dialog, "ShotCount").value = 3
	angle.value = 60.0
	_number(dialog, "ShotInterval").value = 0.35
	_number(dialog, "Recovery").value = 0.6
	dialog.find_child("SkillShotSpeed", true, false).value = 5.0
	var timeline := dialog.find_child("SkillPreviewTime", true, false) as HSlider
	var preview := dialog.find_child("SkillPreview", true, false) as Control
	timeline.value = 1.28
	var spread: Dictionary = preview.call("volley_flight_frame")
	var shots: PackedVector2Array = spread.get("shots", PackedVector2Array())
	_check(shots.size() == 3 and shots[0].y < shots[1].y and shots[2].y > shots[1].y, "下見の三発が照準を挟んで扇に広がる")
	timeline.value = 0.25
	var before: Dictionary = preview.call("volley_flight_frame")
	timeline.value = 1.28
	_check(before.shots.is_empty() and preview.call("volley_flight_frame") == spread, "下見を巻き戻しても弾の位置は再現される")
	var capture := OS.get_environment("VAHREN_FAN_EDITOR_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		_check(dialog.get_texture().get_image().save_png(capture) == OK, "扇の角度と飛行中の弾を撮影")
	var id: String = dialog._active
	var path := "user://volley-fan-%d.json" % OS.get_process_id()
	var reopened := Editor.Document.new()
	var saved := editor.doc.save(path) == OK and reopened.open(path) == OK
	DirAccess.remove_absolute(path)
	if _check(saved and is_equal_approx(float(reopened.data.battle_skills[id].projectile_volley.fan_degrees), 60.0),
			"作品を開き直して扇の角度を保つ"):
		dialog.queue_free()
		editor.queue_free()
		await process_frame
		await _battle(reopened.data.battle_skills[id])
	_finish()
