# 複数の値の欄と再生位置・キーの履歴を、立ち絵を動かして確かめる。
extends "res://tests/editor_cutscene_object_guide.gd"

const KEY_TIME := 2.0
const SHOWN := ["x", "y", "scale", "rotation", "opacity"]


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("実描画の環境で試験してください。")
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://cutscene-property-panel-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	var actor := _portrait(folder, FRONT, Color.CORAL, Vector2(880, 730))
	actor.properties.rotation = 15.0
	actor.properties.opacity = 0.75
	actor.keys = {"x": [[0.0, 810.0, "linear"], [KEY_TIME, 850.0, "out"], [3.0, 930.0, "linear"]]}
	_shot = {"duration": 4.0, "tracks": [actor]}
	_work = Workbench.new()
	root.add_child(_work)
	_work.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_work.edit_shot(_shot)
	_work.select_track(0)
	_work.seek(PLAYHEAD)
	await process_frame
	await RenderingServer.frame_post_draw

	var rows := _work.find_child("StoryPropertyRows", true, false) as Control
	if not _check(rows != null and rows.is_visible_in_tree() and SHOWN.all(func(prop: String) -> bool:
		var field := _field(prop)
		return field != null and field.is_visible_in_tree() and rows.is_ancestor_of(field)),
		"横・縦・拡大・回転・透明度を一度に表示する"):
		await _finish()
		return
	_check(is_equal_approx(_number_at("x"), _position(FRONT).x)
		and is_equal_approx(_number_at("opacity"), 0.75), "再生位置の横位置と透明度の値を表示する")
	_check(_state("x").contains("キーあり") and _state("y").contains("基本の値"),
		"キーがある項目と基本の値だけの項目を見分けられる")
	_work.seek(KEY_TIME)
	_check(_state("x").contains("この時刻にキー") and is_equal_approx(_number_at("x"), 850.0),
		"再生位置を移すと既存キーの印と値が追従する")
	_work.seek(PLAYHEAD)
	_check(_state("x").contains("キーあり"), "キーの間へ戻すと現在時刻の印は外れる")

	_edit_base_values()
	_row_key_and_details()
	_edit_animated_values()
	_edit_in_preview()
	await _finish()


func _edit_base_values() -> void:
	var changes := _history()
	_field("y").set("value", 692.0)
	_field("scale").set("value", 3.5)
	var actor: Dictionary = _shot.tracks[0]
	_check(is_equal_approx(float(actor.properties.y), 692.0)
		and is_equal_approx(float(actor.properties.scale), 3.5)
		and not actor.keys.has("y") and not actor.keys.has("scale"),
		"異なる二行を編集するとそれぞれの基本の値が変わり、キーは増えない")
	_check(_history() == changes + 2, "二つの値の変更を一操作ずつ記録する")


func _row_key_and_details() -> void:
	if not _press("StoryPropertyLabel_x"):
		_check(false, "横位置の行から詳しいキーの編集を開ける")
		return
	var old_add := _work.find_child("StoryAddChannelKey", true, false) as Button
	_check(_work.channel == "x" and old_add != null and old_add.is_visible_in_tree(), "横位置の詳しいキーの編集を開ける")
	var before := _shot.duplicate(true)
	var changes := _history()
	if not _check(_press("StoryPropertyKey_rotation"), "回転の行に専用のキーボタンがある"):
		return
	var actor: Dictionary = _shot.tracks[0]
	var rotation: Array = _key_at("rotation", PLAYHEAD)
	_check(not rotation.is_empty() and is_equal_approx(float(rotation[1]), 15.0)
		and actor.keys.x == before.tracks[0].keys.x and _state("rotation").contains("この時刻にキー"),
		"横位置の詳細を開いていても、回転の行は回転のキーだけを足す")
	_check(_history() == changes + 1 and _work.undo_edit() and _shot == before, "行から追加したキーは一度で取り消せる")

	_press("StoryPropertyLabel_x")
	_work.seek(1.5)
	changes = _history()
	_check(_press("StoryAddChannelKey") and not _key_at("x", 1.5).is_empty()
		and _history() == changes + 1 and _work.undo_edit() and _shot == before,
		"詳しい設定にある従来のキーボタンでも追加できる")
	_work.seek(PLAYHEAD)


func _edit_animated_values() -> void:
	_work.seek(KEY_TIME)
	var before := _shot.duplicate(true)
	var changes := _history()
	_field("x").set("value", 875.0)
	var current: Array = _shot.tracks[0].keys.x
	var original: Array = before.tracks[0].keys.x
	_check(current.size() == original.size() and current[0] == original[0] and current[2] == original[2]
		and current[1][0] == original[1][0] and current[1][2] == original[1][2]
		and is_equal_approx(float(current[1][1]), 875.0) and _shot.duration == before.duration,
		"キーの値を直しても、時刻・緩急・隣のキー・演出の長さを保つ")
	_check(_history() == changes + 1 and _work.undo_edit() and _shot == before, "キーの値の変更を一度で戻せる")

	_work.seek(PLAYHEAD)
	changes = _history()
	_field("x").set("value", 862.0)
	var key := _key_at("x", PLAYHEAD)
	_check(not key.is_empty() and is_equal_approx(float(key[1]), 862.0)
		and is_equal_approx(float(_shot.tracks[0].properties.x), float(before.tracks[0].properties.x)),
		"自動キーが有効ならキーの間の入力で現在時刻に足し、元の基本の値は保つ")
	_check(_history() == changes + 1 and _work.undo_edit() and _shot == before,
		"数値から追加したキーも一度で取り消せる")


func _edit_in_preview() -> void:
	_work.seek(PLAYHEAD)
	_guide = _work.find_child("StoryObjectGuide", true, false) as Control
	if not _check(_guide != null and _guide.visible and not _item(FRONT).is_empty(),
		"設定欄を出したまま下見から操作できる"):
		return
	var before := _shot.duplicate(true)
	var changes := _history()
	var original := _number_at("x")
	var from := _center(_item(FRONT))
	_drag(from, from + _delta(Vector2(73, 0)), false, true)
	var key := _key_at("x", PLAYHEAD)
	_check(not key.is_empty() and absf(float(key[1]) - original - 73.0) < 2.0
		and absf(_number_at("x") - float(key[1])) < 0.02 and _state("x").contains("この時刻にキー"),
		"下見のドラッグで追加されたキーと値が設定欄にもすぐ出る")
	_check(_history() == changes + 1 and _work.undo_edit() and _shot == before
		and absf(_number_at("x") - original) < 0.02 and _state("x").contains("キーあり"),
		"ドラッグ一回の取り消しで作品・設定欄・キーの印がそろって戻る")


func _field(prop: String) -> Control:
	return _work.find_child("StoryPropertyValue_" + prop, true, false) as Control


func _number_at(prop: String) -> float:
	var field := _field(prop)
	return float(field.get("value")) if field != null else NAN


func _state(prop: String) -> String:
	var label := _work.find_child("StoryPropertyKeyState_" + prop, true, false) as Label
	return label.text if label != null else ""


func _key_at(prop: String, at: float) -> Array:
	for key: Array in _shot.tracks[0].keys.get(prop, []):
		if is_equal_approx(float(key[0]), at):
			return key
	return []


func _press(id: String) -> bool:
	var button := _work.find_child(id, true, false) as BaseButton
	if button == null or button.disabled or not button.is_visible_in_tree():
		return false
	button.pressed.emit()
	return true


func _finish() -> void:
	_work.queue_free()
	await process_frame
	print("演出の全項目の設定欄：成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))
