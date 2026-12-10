# 演出から槍を編集する画面を開き、素材を複製して元の場面へ戻る経路を試す。
extends "res://tests/editor_cutscene_particle_spaces.gd"

const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const SCENE_AT := 1.03
const WALK_AT := 0.96
const SEPARATOR := 0.7
const END_VALUE := 0.15
var _old_tip := Vector2.ZERO
var _new_tip := Vector2.ZERO


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://scene-motion-copy-%d" % Time.get_ticks_usec())
	var source := folder.path_join("source")
	DirAccess.make_dir_recursive_absolute(source)
	if _make_source(source) and await _author_motion(source):
		await _move_and_play(folder, source)
	_remove(folder)
	print("演出からボーン編集　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))


func _author_motion(source: String) -> bool:
	var doc := Editor.Document.new()
	if not _check(doc.open(source.path_join(SOURCE)) == OK, "元の演出を開く"):
		return false
	var shot: Dictionary = doc.data.events[0].nodes[0].shot
	shot.tracks[0].erase("keys")
	shot.tracks[0].properties = {"opacity":0.0}
	shot.tracks[2].source = source.path_join("bell.wav")
	shot.tracks[3].properties.text = "槍の伸びを変更"
	var actor: Dictionary = shot.tracks[1]
	var original := source.path_join("actor.json")
	actor.source = original
	actor.properties = {"x":740.0, "y":810.0, "scale":5.0, "clip":"walk", "facing":"far"}
	actor.keys = {"clip":[[SEPARATOR,"spear"]]}
	actor.trail = {"count":1, "interval":0.12, "opacity":0.3}
	var other := actor.duplicate(true)
	other.id = "guard"
	other.properties.x = 1370.0
	shot.tracks.append(other)
	var old_shot := Cuts.upgrade_layer_order(shot).duplicate(true)
	var original_bytes := FileAccess.get_file_as_bytes(original)
	var edit := Workbench.new()
	root.add_child(edit)
	edit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	edit.edit_shot(shot)
	edit.select_track(1)
	_open_motion_settings(edit)
	edit.seek(0.65)
	if not _check(_open_window(edit), "演出の立ち絵から既存のボーン編集を開く"):
		edit.queue_free()
		await process_frame
		return false
	var win := edit.find_child("StoryMotionEditorWindow", true, false) as Window
	var maker = win.find_child("StoryMotionEditorMaker", true, false)
	_check(maker != null and maker.moving and maker.clip_id == "walk"
		and is_equal_approx(maker.playhead, 0.65) and maker.facing == "far", "現在のクリップ、時刻、向きで開く")
	_press(maker, "保存せず演出に戻る")
	await process_frame
	_check(edit.find_child("StoryMotionEditorWindow", true, false) == null and edit.shot == old_shot
		and is_equal_approx(edit.time, 0.65), "編集せず戻ると現在の帯も再生時刻も同じ")
	# 歩きの長さを過ぎてから槍に変わる、同じ帯の別の時刻で折り返しを調べる。
	actor.keys.clip[0][0] = 1.0
	edit._changed("歩きの折り返しを確認")
	edit.seek(WALK_AT)
	_open_window(edit)
	win = edit.find_child("StoryMotionEditorWindow", true, false) as Window
	maker = win.find_child("StoryMotionEditorMaker", true, false)
	_check(maker.clip_id == "walk" and is_equal_approx(maker.playhead, 0.16), "繰り返す動きの現地時刻を折り返す")
	_press(maker, "保存せず演出に戻る")
	await process_frame
	actor.keys.clip[0][0] = SEPARATOR
	edit._changed("槍に切り替わる位置に戻す")
	edit.seek(SCENE_AT)
	var previous := await _pixels()
	_old_tip = _tip(edit._canvas, "actor")
	if not _check(_open_window(edit, _headed()), "槍を伸ばしている途中の帯から開く"):
		edit.queue_free()
		await process_frame
		return false
	win = edit.find_child("StoryMotionEditorWindow", true, false) as Window
	maker = win.find_child("StoryMotionEditorMaker", true, false)
	_check(maker.clip_id == "spear" and is_equal_approx(maker.playhead, SCENE_AT - SEPARATOR)
		and maker.facing == "far" and maker.current_pose().spear.extension > 0.95,
		"クリップ切り替え時刻を引いて槍の途中を再現する")
	if not _check(_choose_lane(maker, "extension") and _press(maker, "再生位置にキーを追加"),
			"通常のボーン編集画面で槍の伸びにキーを打つ"):
		edit.queue_free()
		await process_frame
		return false
	var value_field := _number_by_label(maker, "値")
	if not _check(value_field != null, "追加したキーの値を入力する"):
		edit.queue_free()
		await process_frame
		return false
	value_field.value = END_VALUE
	var expected: Vector2 = maker.current_pose().spear.tip
	_check(is_equal_approx(maker.current_pose().spear.extension, END_VALUE), "新しい姿勢が動きの下見に反映")
	win.close_requested.emit()
	var discard := maker.find_child("MotionSceneDiscardConfirmation", true, false) as ConfirmationDialog
	_check(discard != null and discard.visible, "閉じる前に未保存の編集を破棄するか確認する")
	if discard != null:
		discard.canceled.emit()
	await process_frame
	_check(win.visible and actor.source == original and maker.current_pose().spear.tip == expected,
		"破棄を取り消すと、動きの編集内容と元の演出はそのまま")
	var capture := OS.get_environment("VAHREN_SCENE_MOTION_CAPTURE")
	if _headed() and not capture.is_empty():
		_check((await _pixels()).save_png(capture) == OK, "演出から開いた動き編集の実画面を保存")
	var existing := source.path_join("既存.json")
	var marker := "このファイルは残す"
	var file := FileAccess.open(existing, FileAccess.WRITE)
	file.store_string(marker)
	file.close()
	_check(_save_copy(maker, original), "既存の共有元を別名保存の窓で指定する")
	await process_frame
	_check(FileAccess.get_file_as_bytes(original) == original_bytes and is_instance_valid(win) and win.visible,
		"共有元の上書きは止まり、ボーン編集に残る")
	_check(_save_copy(maker, existing), "同名の別の既存ファイルも指定する")
	await process_frame
	_check(FileAccess.get_file_as_string(existing) == marker and win.visible, "別の既存ファイルも上書きしない")
	var path := source.path_join("槍の伸びを変えた動き.json")
	var checkpoint: Dictionary = edit.shot.duplicate(true)
	var history_count: int = edit.get_edit_history().position
	_check(_save_copy(maker, path), "空いた名前を通常の保存窓から選ぶ")
	await process_frame
	await process_frame
	var after := await _pixels()
	_new_tip = _tip(edit._canvas, "actor")
	_check(edit.find_child("StoryMotionEditorWindow", true, false) == null and is_equal_approx(edit.time, SCENE_AT)
		and edit._current().id == "actor", "保存後は元の帯の同じ演出時刻に戻る")
	var selected: Dictionary = edit.shot.tracks[1]
	_check(selected.source == path and selected.keys == checkpoint.tracks[1].keys
		and selected.trail == checkpoint.tracks[1].trail and edit.shot.tracks[4] == checkpoint.tracks[4],
		"選んだ帯の素材だけを変更し、別の帯と時刻キー・残像は維持")
	_check(_old_tip.distance_to(_new_tip) > 1.0 and _new_tip.distance_to(expected) < 0.01
		and _tip(edit._canvas, "guard").distance_to(_old_tip) < 0.01,
		"同じ時刻に選んだ槍だけが短くなる（先端が %.2f px 移動）" % _old_tip.distance_to(_new_tip))
	if _headed():
		_check(_actor_area(previous, edit._canvas, 740.0) != _actor_area(after, edit._canvas, 740.0)
			and _actor_area(previous, edit._canvas, 1370.0) == _actor_area(after, edit._canvas, 1370.0),
			"実画面でも編集した槍と、共有元を使う別の槍を区別する")
	_check(edit.get_edit_history().position == history_count + 1 and edit.undo_edit()
		and edit.shot.tracks[1].source == original and _tip(edit._canvas, "actor").distance_to(_old_tip) < 0.01,
		"一回の取り消しで共有元の動きと姿勢に戻る")
	_check(edit.redo_edit() and edit.shot.tracks[1].source == path and is_equal_approx(edit.time, SCENE_AT),
		"やり直しで元の演出時刻に差し替える")
	var reopened := Rig.load_file(path)
	_check(not reopened.is_empty() and reopened.parts.all(func(part: Dictionary) -> bool:
		return FileAccess.file_exists(Rig.image_path(path, part.image))), "別名の動きと各画像を再読込できる")
	doc.data.events[0].nodes[0].shot = edit.shot
	var saved := doc.save(source.path_join(SOURCE)) == OK
	edit.queue_free()
	await process_frame
	return _check(saved and FileAccess.get_file_as_bytes(original) == original_bytes, "作業を保存しても共有元のバイトは同じ")


func _open_motion_settings(edit: Control) -> void:
	for button: Button in edit._fields.find_children("*", "Button", true, false):
		if button.text.contains("素材と時間"):
			button.pressed.emit()
			return


func _open_window(edit: Control, use_pointer := false) -> bool:
	var action := edit.find_child("StoryEditMotion", true, false) as Button
	if action == null or action.disabled:
		return false
	if use_pointer:
		# Godotのウィンドウだけへ送り、Windowsのカーソルは動かさない。
		var center := action.get_global_rect().get_center()
		var motion := InputEventMouseMotion.new()
		motion.position = center
		motion.global_position = center
		root.push_input(motion, true)
		for down: bool in [true, false]:
			var click := InputEventMouseButton.new()
			click.position = center
			click.global_position = center
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = down
			root.push_input(click, true)
	else:
		action.pressed.emit()
	return edit.find_child("StoryMotionEditorWindow", true, false) != null


func _choose_lane(maker: Control, name: String) -> bool:
	for choice: OptionButton in maker._inspector.find_children("*", "OptionButton", true, false):
		for i in choice.item_count:
			if choice.get_item_metadata(i) == name:
				choice.select(i)
				choice.item_selected.emit(i)
				return true
	return false


func _number_by_label(maker: Control, label: String) -> SpinBox:
	for field: SpinBox in maker._inspector.find_children("*", "SpinBox", true, false):
		var row := field.get_parent()
		if row.get_children().any(func(child: Node) -> bool: return child is Label and child.text == label):
			return field
	return null


func _save_copy(maker: Control, path: String) -> bool:
	var action := maker.find_child("MotionSceneSaveCopy", true, false) as Button
	if action == null:
		return false
	action.pressed.emit()
	var chooser := maker.find_child("MotionSceneSaveFile", true, false) as FileDialog
	if chooser == null:
		return false
	chooser.file_selected.emit(path)
	return true


func _tip(canvas: Control, id: String) -> Vector2:
	for frame: Dictionary in canvas._pose.get("portraits", []):
		if frame.id == id and not frame.has("trail_key"):
			var pose: Dictionary = frame.pose
			var data: Dictionary = canvas._rig(frame.source)
			var active := Rig.sample(data, pose.clip, pose.get("clip_offset", frame.offset), pose.facing)
			return active.get("spear", {}).get("tip", Vector2.ZERO)
	return Vector2.ZERO


func _actor_area(image: Image, canvas: Control, column: float) -> PackedByteArray:
	var top := Vector2i(_stage_at(canvas, Vector2(column - 280.0, 460.0)))
	var bottom := Vector2i(_stage_at(canvas, Vector2(column + 280.0, 845.0)))
	return image.get_region(Rect2i(top, bottom - top)).get_data()


func _move_and_play(folder: String, source: String) -> void:
	var doc := Editor.Document.new()
	var outgoing := folder.path_join("outgoing")
	var received := folder.path_join("received")
	if not _check(doc.open(source.path_join(SOURCE)) == OK and doc.export_portable(outgoing) == OK, "保存した動きを含む戦略作品を書き出す"):
		return
	if not _check(DirAccess.rename_absolute(outgoing, received) == OK
			and DirAccess.rename_absolute(source, folder.path_join("offline")) == OK
			and doc.open(received.path_join(SCENARIO)) == OK, "元ファイルの場所を退避し移設先の作品を開く"):
		return
	var player := Player.new()
	player.project = doc.data
	root.add_child(player)
	if _check(player.begin(doc.data.events[0], {}), "移設先の戦略イベントで演出を始める"):
		player.set_process(false)
		player._canvas.seek(SCENE_AT)
		_check(_tip(player._canvas, "actor").distance_to(_new_tip) < 0.01
			and _tip(player._canvas, "guard").distance_to(_old_tip) < 0.01,
			"移した作品の選択帯に編集した槍、他の帯に従来の槍の姿勢が出る")
	player.queue_free()
	await process_frame
