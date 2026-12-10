# 作者が名前を付けて編集した表情の動きを、独立した環境で開き直す。
extends "res://tests/check_portrait_expression_axes.gd"

const KeyTools := preload("res://scripts/strategy/cutscene_key_tools.gd")
const Workbench := preload("res://scripts/strategy/cutscene_editor.gd")


func _run() -> void:
	var folder := "user://named-portrait-axes-%s" % Time.get_ticks_usec()
	var originals := folder.path_join("original")
	DirAccess.make_dir_recursive_absolute(originals)
	var path := originals.path_join("actor.json")
	if not _check(_save_art(path), "骨、目、口のある素材を保存"):
		_finish()
		return
	var shot := {"duration": 2.0, "tracks": [
		{"id": "actor", "kind": "portrait", "source": path, "start": 0.0, "end": 2.0,
			"properties": {"clip": "body", "x": 920.0, "y": 500.0, "scale": 8.0, "blink_motion": "blink"},
			"keys": {"blink_progress": [[0.0, 0.0], [1.0, 100.0], [2.0, 0.0]]}}
	]}
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	editor.initial_data.events[0].nodes[0].shot = shot
	root.add_child(editor)
	editor._open_events()
	var workbench: Control = editor.get_child(editor.get_child_count() - 1)._shot
	workbench.select_track(0)
	var eyes := await _add_axis(workbench, "目を右へ", "gaze", 50.0)
	var mouth := await _add_axis(workbench, "口を開く", "open", 25.0)
	if eyes.is_empty() or mouth.is_empty():
		editor.queue_free()
		await process_frame
		_finish()
		return
	var track: Dictionary = workbench.shot.tracks[0]
	var eyes_channel := Cuts.expression_progress_channel(eyes)
	var mouth_channel := Cuts.expression_progress_channel(mouth)
	var eyes_keys: Array = track.keys[eyes_channel].duplicate(true)
	_check(_rename_axis(workbench, eyes, "横目") and workbench.shot.tracks[0].keys[eyes_channel] == eyes_keys,
		"改名しても項目IDと既存キーは変わらない")
	await process_frame
	_check_key_transfer(workbench.shot, eyes_channel)
	var remove := workbench.find_child("StoryExpressionParameterRemove_" + mouth, true, false) as Button
	if _check(remove != null, "項目の削除ボタンを表示"):
		remove.pressed.emit()
		var removed: Dictionary = workbench.shot.tracks[0]
		_check(not Cuts.channels_for(removed).has(mouth_channel) and not removed.keys.has(mouth_channel)
			and not removed.properties.has(Cuts.expression_motion_channel(mouth)), "削除で値とキーも取り除く")
		_check(workbench.undo_edit() and workbench.shot.tracks[0].keys.has(mouth_channel), "元に戻すと項目とキーが戻る")
		await process_frame
	var capture := OS.get_environment("VAHREN_NAMED_EXPRESSION_CAPTURE")
	if not capture.is_empty():
		_press(workbench, "StoryExpressionParameterProgress_" + eyes)
		workbench.seek(1.0)
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "表情の操作画面を撮影")
	var doc := Author.new()
	var saved := folder.path_join("scenario.json")
	if not _check(editor.doc.save(saved) == OK and doc.open(saved) == OK, "操作した作品を保存し、開き直す"):
		editor.queue_free()
		await process_frame
		_finish()
		return
	editor.queue_free()
	await process_frame
	var copied := folder.path_join("copy")
	if not _check(doc.export_portable(copied) == OK, "顔の素材と一緒に書き出す " + doc.problem):
		_finish()
		return
	var received := folder.path_join("received")
	if not _check(DirAccess.rename_absolute(copied, received) == OK and
		DirAccess.rename_absolute(originals, folder.path_join("offline")) == OK and
		doc.open(received.path_join("シナリオ.json")) == OK, "元素材を外した場所で持ち出した作品を開く"):
		_finish()
		return
	var event: Dictionary = doc.data.events[0]
	var moved: Dictionary = event.nodes[0].shot
	_check(moved.tracks[0].expression_parameters[0].name == "横目" and moved.tracks[0].keys[eyes_channel] == eyes_keys,
		"移した作品に項目名・ID・キーが残る")
	await _check_control_reuse(moved)
	await _play_appearance(event, moved)
	_finish()


# 項目の追加、命名、動きとイージングで進む値を、実際の入力欄から設定する。
func _add_axis(workbench: Control, label: String, clip: String, midpoint: float) -> String:
	var count: int = workbench.shot.tracks[0].get("expression_parameters", []).size()
	if not _check(_press(workbench, "StoryExpressionParameterAdd"), "名前を付ける表情項目を追加 " + label):
		return ""
	await process_frame
	var params: Array = workbench.shot.tracks[0].get("expression_parameters", [])
	if not _check(params.size() == count + 1, "追加した項目が帯に登録される " + label):
		return ""
	var id: String = params[-1].id
	_check(_rename_axis(workbench, id, label), "項目へ名前を入力 " + label)
	await process_frame
	_press(workbench, "StoryExpressionParameterMotion_" + id)
	await process_frame
	var motion := Cuts.expression_motion_channel(id)
	var picker := workbench.find_child(motion.to_pascal_case() + "BaseValue", true, false) as OptionButton
	_check(_pick(picker, clip), "素材の動きを選ぶ " + label)
	_press(workbench, "StoryExpressionParameterProgress_" + id)
	await process_frame
	var progress := Cuts.expression_progress_channel(id)
	var input := workbench.find_child(progress.to_pascal_case() + "BaseValue", true, false) as SpinBox
	_check(input != null and input.min_value == 0.0 and input.max_value == 100.0, "表情の数値範囲 " + label)
	for item: Array in [[0.0, 0.0], [1.0, midpoint], [2.0, 100.0]]:
		workbench.seek(item[0])
		_press(workbench, "StoryAddChannelKey")
		await process_frame
		var value := workbench.find_child(progress.to_pascal_case() + "KeyValue", true, false) as SpinBox
		if value != null:
			value.value = item[1]
		if item[0] == 0.0:
			var easing := workbench.find_child("StoryMotionMethod", true, false) as OptionButton
			if easing != null:
				for i in easing.item_count:
					if easing.get_item_metadata(i) == "in":
						easing.select(i)
						easing.item_selected.emit(i)
						break
	var keys: Array = workbench.shot.tracks[0].get("keys", {}).get(progress, [])
	_check(keys.size() == 3 and keys[1][1] == midpoint and keys[2][1] == 100.0, "個別のキーを置く " + label)
	var eased: Dictionary = Cuts.sample(workbench.shot, 0.5).portraits[0].pose
	_check(is_equal_approx(float(eased.get(progress, -1)), midpoint / 8.0), "選んだイージングで表情を補間 " + label)
	return id


func _rename_axis(workbench: Control, id: String, label: String) -> bool:
	var name_input := workbench.find_child("StoryExpressionParameterName_" + id, true, false) as LineEdit
	if name_input == null:
		return false
	name_input.text = label
	name_input.text_submitted.emit(label)
	return workbench.shot.tracks[0].expression_parameters.any(func(p: Dictionary) -> bool:
		return p.id == id and p.name == label)


func _press(parent: Control, name_id: String) -> bool:
	var button := parent.find_child(name_id, true, false) as Button
	if button == null or button.disabled:
		return false
	button.pressed.emit()
	return true


# 同じIDの付いた別の帯でも、別の素材や別の意味の軸には貼り付けない。
func _check_key_transfer(shot: Dictionary, channel: String) -> void:
	var trial := shot.duplicate(true)
	var other: Dictionary = trial.tracks[0].duplicate(true)
	other.id = "other"
	other.keys.erase(channel)
	trial.tracks.append(other)
	var selection := KeyTools.capture(trial, [["actor", channel, 1.0]])
	var destination := ["other", channel]
	_check(not selection.is_empty() and KeyTools.transform(trial, selection, 1.0, 1.0, false, destination).has("shot"),
		"同じ素材と名前の帯へ表情キーを貼り付けられる")
	other.expression_parameters[0].name = "別の項目"
	_check(not KeyTools.transform(trial, selection, 1.0, 1.0, false, destination).has("shot"),
		"同じIDでも意味の異なる項目には貼らない")
	var separate := {"duration": trial.duration, "tracks": [other.duplicate(true)]}
	separate.tracks[0].id = "actor"
	_check(not KeyTools.transform(separate, selection, 1.0, 1.0, false).has("shot"),
		"別の場面で帯IDまで同じ場合も、名前の異なる項目へ貼らない")
	other.expression_parameters[0].name = "横目"
	other.source = "different.json"
	_check(not KeyTools.transform(trial, selection, 1.0, 1.0, false, destination).has("shot"),
		"別の骨素材に表情キーを誤って貼らない")


# 別の場面に名前と使う動きを移し、元の時間上のキーは持ち込まない。
func _check_control_reuse(shot: Dictionary) -> void:
	var workbench := Workbench.new()
	root.add_child(workbench)
	workbench.edit_shot(shot.duplicate(true))
	workbench.select_track(0)
	_check(_press(workbench, "StoryExpressionParameterCopy"), "再利用する表情の項目をコピー")
	await process_frame
	var source: Dictionary = shot.tracks[0]
	var target := {"duration": 4.0, "tracks": [
		{"id": "different_actor", "kind": "portrait", "source": source.source, "start": 0.0, "end": 4.0}
	]}
	workbench.edit_shot(target)
	workbench.select_track(0)
	_check(_press(workbench, "StoryExpressionParameterPaste"), "同じ素材を使う別の場面へ取り込む")
	var track: Dictionary = workbench.shot.tracks[0]
	var motion: String = Cuts.expression_motion_channel(source.expression_parameters[0].id)
	_check(track.get("expression_parameters", []) == source.expression_parameters
		and track.get("properties", {}).get(motion) == source.properties[motion] and track.get("keys", {}).is_empty(),
		"名前と基本値を引き継ぎ、時間上のキーは作らない")
	_check(workbench.undo_edit() and not workbench.shot.tracks[0].has("expression_parameters"), "取り込みを元に戻せる")
	workbench.queue_free()
	await process_frame


# 同じ演出を戦略の会話と通常戦闘のギミックで再生して、顔の画素を比較する。
func _play_appearance(event: Dictionary, moved: Dictionary) -> void:
	var player := Player.new()
	root.add_child(player)
	player.begin(event, {})
	player.set_process(false)
	var first := await _pixels(player._canvas, 0.0)
	var middle := await _pixels(player._canvas, 1.0)
	_check(_blue(first[0]) and _blue(first[1]) and _red(first[2]), "開始時は目が開き、口が閉じている")
	_check(_blue(middle[3]) and not _blue(middle[4]) and _red(middle[5]), "戦略演出で独立した横目・まばたき・口が同時に動く")
	_check(await _pixels(player._canvas, 0.0) == first, "巻き戻すと顔の画素が元に戻る")
	player.queue_free()
	await process_frame
	var game: Node = load("res://scenes/main.tscn").instantiate()
	game.paused = true
	root.add_child(game)
	game.set_process(false)
	game.sim.gimmicks.setup(game.sim, [{"name": "名前付き表情", "tracks": [
		{"type": "cutscene", "at": 0.0, "shot": moved}]}])
	game.gimmick_view.setup(game.view, game.camera)
	game.gimmick_view.update(0.0, 0.0)
	if _check(game.gimmick_view._cutscene != null, "戦闘ギミックの演出が開く"):
		_check(await _pixels(game.gimmick_view._cutscene, 1.0) == middle, "戦闘演出の顔と戦略演出の顔が一致する")
	game.queue_free()
	await process_frame
