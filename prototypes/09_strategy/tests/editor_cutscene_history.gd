# 演出を作品の編集画面で変更し、履歴の往復で保存する辞書と選択が復元されることを確かめる。
# 曲線とマスクは押下から解放まで複数回動かし、保存・別場面・地図の変更も通す。
extends "res://tests/check_battle_cutscene.gd"


# 二つの場面を持つ作品で、編集・保存・場面切り替えを順番に試す。
func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://cutscene-history-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	var png := folder.path_join("actor.png")
	var picture := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	picture.fill(Color.GOLD)
	var image_ready := picture.save_png(png) == OK
	var map := Editor.new()
	map.initial_data = _history_scenario(png)
	root.add_child(map)
	var events = map._open_events("history", "first")
	var workbench = events._shot
	await process_frame
	if _check(image_ready and workbench != null and workbench.has_method("get_edit_history"), "作品と履歴を開く"):
		if _track_history(workbench, map):
			await _spin_history(workbench)
			await _curve_and_mask_history(workbench)
			await _save_and_switch(workbench, events, map, folder.path_join("history.json"))
	map.queue_free()
	await process_frame
	_remove(folder)
	print("演出編集の履歴　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))


# 省略できる属性を持たない旧形式の帯を用意し、場面辞書を作品側からも観察する。
func _history_scenario(png: String) -> Dictionary:
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	data.intro_events = {}
	data.events = [{"id":"history", "name":"峠の舞台", "start":"first", "nodes":[
		{"id":"first", "kind":"shot", "next":"second", "shot":{"duration":3.0,
			"tracks":[{"id":"actor", "kind":"portrait", "source":png, "start":0.0, "end":3.0}]}},
		{"id":"second", "kind":"shot", "next":"done", "shot":{"duration":2.0, "tracks":[]}},
		{"id":"done", "kind":"end"}]}]
	return data


# 帯の追加・順番・範囲を実際の入力欄で変え、履歴と作品の辞書を照合する。
func _track_history(workbench, map) -> bool:
	var source: Dictionary = map.doc.data.events[0].nodes[0].shot
	var original := source.duplicate(true)
	var back := workbench.find_child("StoryHistoryUndo", true, false) as Button
	var forward := workbench.find_child("StoryHistoryRedo", true, false) as Button
	var menu := workbench.find_child("StoryHistoryList", true, false) as MenuButton
	if not _check(back != null and forward != null and menu != null, "履歴一覧・取り消し・やり直しが画面にある"):
		return false
	workbench.seek(1.25)
	_check(back.disabled and forward.disabled and not workbench.is_edit_dirty(), "再生位置を動かしても履歴は空")
	var kinds: OptionButton = workbench.find_child("StoryTrackKind", true, false)
	if not _check(_choose(kinds, "caption") and _press(workbench, "トラックを足す"), "字幕の帯を操作欄から足す"):
		return false
	_check(source.tracks.size() == 2 and _position(workbench) == 1 and map._dirty, "追加を作品に反映し、未保存にする")
	back.pressed.emit()
	_check(source == original and workbench.selected == 0 and is_equal_approx(workbench.time, 1.25)
		and not workbench.is_edit_dirty() and not map._dirty, "旧形式の省略項目・帯選択・再生位置と保存済み表示を復元する")
	forward.pressed.emit()
	if not _check(source.tracks.size() == 2 and workbench.selected == 1 and not back.disabled, "やり直すと追加した字幕が選ばれる"):
		return false
	_press(workbench, "上へ")
	_check(source.tracks[0].kind == "caption" and workbench.selected == 0, "並べ替え後も字幕を選ぶ")
	workbench.undo_edit()
	_check(source.tracks[1].kind == "caption" and workbench.selected == 1, "並べ替え前の並びと選択を復元する")
	workbench.redo_edit()
	var edge: SpinBox = workbench.find_child("StoryTrackEnd", true, false)
	if not _check(edge != null, "字幕の終了欄を開く"):
		return false
	edge.value = 2.5
	workbench.undo_edit()
	_check(is_equal_approx(source.tracks[0].end, 3.0), "終了時刻を戻す")
	workbench.redo_edit()
	_check(is_equal_approx(source.tracks[0].end, 2.5), "変更した終了時刻へ進む")
	var edited_count := [0]
	var count_edit := func(): edited_count[0] += 1
	workbench.edited.connect(count_edit)
	menu.about_to_popup.emit()
	var popup := menu.get_popup()
	var last := popup.item_count - 1
	_check(last == 3 and popup.is_item_checked(last), "一覧で追加・並べ替え・時間変更の最終位置に印が付く")
	popup.id_pressed.emit(0)
	menu.about_to_popup.emit()
	_check(source == original and popup.is_item_checked(0) and edited_count[0] == 1,
		"一覧で三件前へ直接戻ると変更通知は一回")
	popup.id_pressed.emit(last)
	workbench.edited.disconnect(count_edit)
	_check(edited_count[0] == 2 and is_equal_approx(source.tracks[0].end, 2.5), "一覧から三件先へも一回の変更通知で進む")
	return true


# 数値欄の押下から解放までに繰り返し届く値変更を、一回の取り消しで戻す。
func _spin_history(workbench) -> void:
	var edge := workbench.find_child("StoryTrackEnd", true, false) as SpinBox
	var before := edge.value
	var count := _position(workbench)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	edge.gui_input.emit(click)
	for value in [2.4, 2.3, 2.2]:
		edge.value = value
	click.pressed = false
	edge.gui_input.emit(click)
	await process_frame
	_check(is_equal_approx(workbench._current().end, 2.2) and _position(workbench) == count + 1,
		"終了欄の一度のドラッグで複数回変わった値を一件にまとめる")
	workbench.undo_edit()
	_check(is_equal_approx(workbench._current().end, before), "一回の取り消しで数値欄を押す前の値に戻る")


# 同じキーに曲線を付け、その取っ手とマスク枠をそれぞれ一回の操作として往復する。
func _curve_and_mask_history(workbench) -> void:
	workbench.select_track(1)
	workbench.seek(1.25)
	var curve_channel: String = workbench.channel
	if not _check(_press(workbench._fields, "再生位置にキーを足す"), "立ち絵の選択中の項目にキーを足す"):
		return
	workbench.undo_edit()
	_check(not workbench._current().has("keys"), "キーの追加を戻すと元の帯にはキー辞書がない")
	workbench.redo_edit()
	_check(workbench._current().keys[curve_channel].size() == 1 and workbench.selected_key == 0,
		"キーをやり直すと一つだけ復元し、編集欄で選ばれる")
	var preset := workbench.find_child("MotionEasePreset", true, false) as OptionButton
	if not _check(preset != null and _choose(preset, "curve"), "キーの補間をベジェ曲線に変える"):
		return
	workbench.undo_edit()
	_press(workbench._fields, "再生位置にキーを足す")
	_check(workbench.can_redo_edit(), "同じ時刻の既存キーを選び直してもやり直し先を消さない")
	workbench.redo_edit()
	await process_frame
	var graph = workbench.find_child("MotionEaseGraph", true, false)
	var before: Dictionary = workbench.shot.duplicate(true)
	var count := _position(workbench)
	_drag(graph, graph.plot_position(Vector2(0.25, 0.25)), graph.plot_position(Vector2(0.42, 0.56)))
	var after: Dictionary = workbench.shot.duplicate(true)
	var handles: Array = after.tracks[1].keys[curve_channel][0][3]
	_check(Vector2(handles[0], handles[1]).is_equal_approx(Vector2(0.42, 0.56)) and _position(workbench) == count + 1,
		"曲線の取っ手を三段階動かしても最後の位置まで反映し、履歴は一件")
	workbench.undo_edit()
	_check(workbench.shot == before and workbench.channel == curve_channel and workbench.selected_key == 0
		and is_equal_approx(workbench.time, 1.25), "一回の取り消しで曲線とキーの選択・時刻が戻る")
	workbench.redo_edit()
	_check(workbench.shot == after, "やり直すと曲線の取っ手が最終位置に戻る")
	var section := workbench.find_child("StoryMaskSection", true, false) as Button
	if not _check(section != null, "立ち絵のマスク欄を開ける"):
		return
	section.pressed.emit()
	var enabled: BaseButton = workbench.find_child("StoryMaskEnabled", true, false)
	enabled.button_pressed = true
	await process_frame
	var overlay = workbench.find_child("StoryMaskPreviewBounds", true, false)
	if not _check(overlay.visible, "マスクの枠が下見に現れる"):
		return
	before = workbench.shot.duplicate(true)
	count = _position(workbench)
	var center: Vector2 = overlay.stage_rect.get_center()
	_drag(overlay, overlay.view * center, overlay.view * (center + Vector2(30, 18)))
	after = workbench.shot.duplicate(true)
	var start: Dictionary = before.tracks[1].mask
	var finish: Dictionary = after.tracks[1].mask
	_check(is_equal_approx(finish.x - start.x, 30.0) and is_equal_approx(finish.y - start.y, 18.0)
		and _position(workbench) == count + 1, "マスクを三段階動かす操作も最後の座標まで反映して一件にまとめる")
	workbench.undo_edit()
	_check(workbench.shot == before, "一回の取り消しでマスクの二つの座標が戻る")
	workbench.redo_edit()
	_check(workbench.shot == after, "マスクと曲線を共に復元する")


# 保存位置の前後の表示、別の編集での分岐、場面の切り替えによる履歴の境界を試す。
func _save_and_switch(workbench, events, map, path: String) -> void:
	var saved: Dictionary = workbench.shot.duplicate(true)
	map._save(path)
	var reopened := Editor.Document.new()
	if not _check(not map._dirty and not workbench.is_edit_dirty() and reopened.open(path) == OK,
			"作品を保存して開き直せて、地図と演出の未保存表示が消える"):
		return
	var stored: Dictionary = reopened.data.events[0].nodes[0].shot
	_check(stored.tracks.size() == saved.tracks.size() and stored.tracks[1].keys == saved.tracks[1].keys
		and stored.tracks[1].get("mask") == saved.tracks[1].get("mask"), "保存した順番・曲線・マスクを読める")
	workbench.undo_edit()
	_check(map._dirty and workbench.is_edit_dirty(), "保存位置を離れると未保存になる")
	map._save(path.path_join("保存できない場所.json"))
	_check(map._dirty and workbench.is_edit_dirty(), "保存に失敗しても履歴の保存位置を動かさない")
	workbench.redo_edit()
	_check(not map._dirty and not workbench.is_edit_dirty() and workbench.shot == saved, "保存位置に戻ると保存済みになる")
	map.doc.data.name = "地図で変更した名前"
	map.mark_dirty()
	workbench.undo_edit()
	workbench.redo_edit()
	_check(map._dirty and not workbench.is_edit_dirty(), "演出だけを保存位置に戻しても地図の変更は未保存")
	map._save(path)
	workbench.undo_edit()
	workbench.add_track("camera")
	_check(not workbench.can_redo_edit() and workbench.is_edit_dirty(), "戻した地点で別の帯を足すと以前のやり直し先を破棄する")
	var first: Dictionary = map.doc.data.events[0].nodes[0].shot.duplicate(true)
	events.select_node(1)
	_check(not workbench.can_undo_edit() and not workbench.can_redo_edit() and workbench.shot.tracks.is_empty(),
		"二つ目の場面から最初の場面の編集を取り消せない")
	workbench.add_track("caption")
	workbench.undo_edit()
	_check(map._dirty and not workbench.is_edit_dirty() and map.doc.data.events[0].nodes[0].shot == first,
		"二つ目の場面だけを元に戻しても最初の場面の編集は未保存")
	events.select_node(0)
	_check(workbench.shot == first and workbench.is_edit_dirty() and not workbench.can_undo_edit(),
		"最初の場面を開き直すと保存との差は分かり、前の履歴は引き継がない")
	workbench.add_track("caption")
	events.select_node(2)
	events.select_node(0)
	_check(workbench.is_edit_dirty() and not workbench.can_undo_edit(), "終了場面を挟んでも前の履歴を持ち越さない")
	var unsaved: Dictionary = workbench.shot.duplicate(true)
	events.close_requested.emit()
	await process_frame
	var next_editor = map._open_events("history", "first")
	var next_shot = next_editor._shot
	_check(next_shot.shot == unsaved and next_shot.is_edit_dirty() and not next_shot.can_undo_edit(),
		"地図へ戻って再度開くと、作品内の未保存内容とその表示だけを引き継ぐ")
	_check_history_limit(next_shot)
	_reuse_removed_id(next_editor, map, path)
	await _close_during_drag(next_editor, map, path)


# マウスを離す前に地図へ戻る操作でも、それまでの移動と未保存状態を作品へ残す。
func _close_during_drag(events, map, path: String) -> void:
	events.select_event(0, 0)
	var workbench = events._shot
	workbench.select_track(1)
	workbench.seek(1.25)
	if workbench.find_child("StoryMaskShowBounds", true, false) == null:
		var section := workbench.find_child("StoryMaskSection", true, false) as Button
		if not _check(section != null, "枠を再び開ける"):
			return
		section.pressed.emit()
	await process_frame
	map._save(path)
	var overlay = workbench.find_child("StoryMaskPreviewBounds", true, false)
	if not _check(not map._dirty and overlay.visible, "保存済みの立ち絵に調整枠を表示する"):
		return
	var mask: Dictionary = workbench._current().mask
	var old_x: float = mask.x
	var center: Vector2 = overlay.stage_rect.get_center()
	_drag(overlay, overlay.view * center, overlay.view * (center + Vector2(16, 0)), false)
	events.close_requested.emit()
	await process_frame
	var reopened = map._open_events("history", "first", 1)
	_check(map._dirty and reopened._shot.is_edit_dirty() and is_equal_approx(reopened._shot._current().mask.x, old_x + 16.0),
		"枠の解放前に閉じても移動が残り、地図と開き直した場面は未保存")


# 保存した場面を変更してから削除し、新しい場面が同じIDを使っても古い基準を適用しない。
func _reuse_removed_id(events, map, path: String) -> void:
	events.add_event()
	events.add_node("shot")
	var id: String = events._node().id
	events._shot.add_track("caption")
	map._save(path)
	if not _check(not map._dirty, "字幕のある場面を保存して比較元を作る"):
		return
	events._shot.add_track("camera")
	events._confirm_delete()
	var ask := _last_window(events, "ConfirmationDialog") as ConfirmationDialog
	if not _check(ask != null, "参照されていない変更中の場面を削除できる"):
		return
	ask.confirmed.emit()
	events.add_node("shot")
	_check(events._node().id == id and events._shot.shot.tracks.is_empty() and not events._shot.is_edit_dirty()
		and not events._shot.can_undo_edit() and map._dirty, "同じIDの新しい場面に古い保存内容と履歴を引き継がない")


# 小さな変更を上限より多く積み、残った最初と最後の内容を一覧の位置から復元する。
func _check_history_limit(workbench) -> void:
	workbench.add_track("camera")
	var edge := workbench.find_child("StoryTrackEnd", true, false) as SpinBox
	for i in 65:
		edge.value = 1.0 + i * 0.01
	var history: Dictionary = workbench.get_edit_history()
	_check(history.labels.size() == 64 and history.position == 64, "直近64操作を履歴に残す")
	workbench.restore_edit_history_position(0)
	_check(not workbench.can_undo_edit() and is_equal_approx(workbench._current().end, 1.0),
		"古い操作を外した後の先頭へ戻れる")
	workbench.restore_edit_history_position(64)
	_check(not workbench.can_redo_edit() and is_equal_approx(workbench._current().end, 1.64),
		"64操作先の終了時刻も保たれる")


# 履歴内の現在位置を読む。
func _position(workbench) -> int:
	return workbench.get_edit_history().position


# 選択肢の配置順に依存せず、選んだときの通知を送る。
func _choose(picker: OptionButton, id: String) -> bool:
	for index in picker.item_count:
		if picker.get_item_metadata(index) == id:
			picker.select(index)
			picker.item_selected.emit(index)
			return true
	return false


# 画面内の同じ操作欄へ押下・三回の移動を届け、通常のドラッグでは最後に解放する。
func _drag(control: Control, from: Vector2, to: Vector2, release := true) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = from
	control._gui_input(click)
	for step in [0.3, 0.7, 1.0]:
		var move := InputEventMouseMotion.new()
		move.position = from.lerp(to, step)
		control._gui_input(move)
	if release:
		click.pressed = false
		click.position = to
		control._gui_input(click)
