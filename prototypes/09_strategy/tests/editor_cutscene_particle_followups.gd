# 連鎖を作る画面から火花・煙を設定し、移設した戦場で同じ動きを確認する。
extends "res://tests/editor_cutscene_particle_spaces.gd"

const START := Vector2(880.0, 460.0)
const SMOKE := Vector2(960.0, 445.0)
const SHOT_TIME := 0.75
const LINK := {"parent":"spark", "on":"death", "count":3}


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://particle-followups-%d" % Time.get_ticks_usec())
	var source := folder.path_join("source")
	DirAccess.make_dir_recursive_absolute(source)
	if _make_source(source) and await _make_smoke(source):
		var map := await _import_followups(folder, source)
		if not map.is_empty():
			var moved := _package(folder, source, map)
			if not moved.is_empty():
				await _portable_battle(moved)
	root.get_node("Bridge").battle_request = {}
	root.get_node("Bridge").core = null
	_remove(folder)
	print("粒子の連鎖の画面　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))


func _make_smoke(source: String) -> bool:
	var doc := Editor.Document.new()
	if not _check(doc.open(source.path_join(SOURCE)) == OK, "演出の作業ファイルを画面で使える形で開く"):
		return false
	var shot: Dictionary = doc.data.events[0].nodes[0].shot
	shot.tracks[0].erase("keys")
	shot.tracks[0].properties = {"opacity":0.0}
	shot.tracks[1].properties = {"opacity":0.0}
	var spark := _particle("spark", START, Color("#ffa300"))
	spark.title = "火花"
	spark.emitter.merge({"lifetime":0.5, "speed":160.0, "angle":90.0, "spread":0.0}, true)
	var smoke := _particle("smoke", SMOKE, Color("#bd64ec"))
	smoke.title = "煙"
	smoke.emitter.merge({"lifetime":1.0, "speed":60.0, "angle":0.0, "spread":0.0}, true)
	smoke.properties.size = 52.0
	shot.tracks.append(spark)
	shot.tracks.append(smoke)
	var edit := Workbench.new()
	root.add_child(edit)
	edit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	edit.edit_shot(shot)
	var smoke_index := Workbench.KeyTools.track_index(edit.shot, "smoke")
	var spark_index := Workbench.KeyTools.track_index(edit.shot, "spark")
	edit.select_track(smoke_index)
	_open_settings(edit)
	if not _check(_select_source(edit, "spark") and _select_trigger(edit, "death"), "煙の元を火花にし、消えた時を選ぶ"):
		edit.queue_free()
		await process_frame
		return false
	var count := edit.find_child("ParticleFollowupCount", true, false) as SpinBox
	var status := edit.find_child("ParticleFollowupStatus", true, false) as Label
	var action := edit.find_child("ParticleFollowupApply", true, false) as Button
	if not _check(count != null and status != null and action != null, "適用前に個数・深さ・上限を見られる"):
		edit.queue_free()
		await process_frame
		return false
	count.value = 3
	_check("1段" in status.text and "1536" in status.text and not smoke.has("followup"),
		"候補の段数と粒の計算上限を表示し、適用前は保存を変えない")
	action.pressed.emit()
	_check(edit.shot.tracks[smoke_index].get("followup") == LINK, "適用で連鎖を保存し、種類も残す")
	_check(edit.undo_edit() and not edit.shot.tracks[smoke_index].has("followup"), "一回で連鎖の操作を元に戻す")
	_check(edit.redo_edit() and edit.shot.tracks[smoke_index].get("followup") == LINK, "やり直しで同じ帯と数に戻る")
	edit.select_track(spark_index)
	_open_settings(edit)
	_check(_select_source(edit, "smoke"), "火花を逆につなぐ循環候補を検査できる")
	status = edit.find_child("ParticleFollowupStatus", true, false) as Label
	action = edit.find_child("ParticleFollowupApply", true, false) as Button
	_check(action.disabled and "循環" in status.text and not edit.shot.tracks[spark_index].has("followup"),
		"循環を適用前に表示し、元の帯を変えない")
	var drop := edit.find_child("StoryTrackRemove", true, false) as Button
	_check(drop != null and drop.disabled, "煙が参照している火花を外せない")
	edit.select_track(smoke_index)
	edit.seek(0.25)
	var early := await _pixels()
	edit.seek(SHOT_TIME)
	var late := await _pixels()
	_check(_smoke_at(edit._canvas), "火花の寿命の後に三粒が同じ煙の位置に出る")
	if _headed():
		var old_spark := _stage_at(edit._canvas, START + Vector2(40.0, 0.0))
		_check(_orange(_at(early, old_spark)) and not _purple(_at(early, _stage_at(edit._canvas, SMOKE))),
			"火花だけが表示される時刻の画素を確認")
		_check(_purple(_at(late, _stage_at(edit._canvas, SMOKE))), "後の時刻に煙の画像が出る")
	edit.seek(1.8)
	edit.seek(0.25)
	edit.seek(SHOT_TIME)
	var restored := await _pixels()
	_check(_smoke_at(edit._canvas), "再生位置を往復しても順と座標が一致する")
	if _headed():
		var smoke_at := _stage_at(edit._canvas, SMOKE)
		_check(_at(late, smoke_at) == _at(restored, smoke_at), "同じ制作画面の時刻へ戻ると煙の画素が一致")
	edit.shot.tracks[spark_index].properties.x += 90.0
	edit._changed("火花の位置を変更")
	var updated := await _pixels()
	_check(not _smoke_at(edit._canvas), "親が消えた後も、同じ時刻の親の編集が子の位置に反映")
	if _headed():
		_check(not _purple(_at(updated, _stage_at(edit._canvas, SMOKE)))
			and _purple(_at(updated, _stage_at(edit._canvas, SMOKE + Vector2(90, 0)))), "停止中に煙の描画も更新")
	edit.shot.tracks[spark_index].properties.x -= 90.0
	edit._changed("火花の位置を戻す")
	restored = await _pixels()
	var capture := OS.get_environment("VAHREN_PARTICLE_FOLLOWUP_CAPTURE")
	if _headed() and not capture.is_empty():
		_check(restored.save_png(capture) == OK, "連鎖を制作する実画面を保存")
	doc.data.events[0].nodes[0].shot = edit.shot
	var saved := doc.save(source.path_join(SOURCE)) == OK
	edit.queue_free()
	await process_frame
	var opened := doc.open(source.path_join(SOURCE)) == OK if saved else false
	var reloaded: Dictionary = doc.data.events[0].nodes[0].shot.tracks[smoke_index].get("followup", {}) if opened else {}
	return _check(saved and opened and reloaded.get("parent") == LINK.parent and reloaded.get("on") == LINK.on
		and int(reloaded.get("count", 0)) == LINK.count, "作業の保存と再読込を通る " + doc.problem)


func _import_followups(folder: String, source: String) -> String:
	change_scene_to_file("res://scenes/editor.tscn")
	await scene_changed
	var ed := current_scene
	ed.new_tab(24, 18)
	ed.set_mode("gimmick")
	var tool = ed.tools[ed._tool_numbers.tool_gimmick]
	tool.add_event()
	tool.set_event_start(0.0)
	var menu: PopupMenu = tool._add_track.get_popup()
	for index in menu.item_count:
		if menu.get_item_text(index).begins_with("戦略演出"):
			menu.id_pressed.emit(menu.get_item_id(index))
			break
	if not _check(_press(tool._props, "演出を読み込む…"), "地図のイベントで作成済みの粒子演出を選ぶ"):
		return ""
	var file := _last_window(ed._ui, "FileDialog") as FileDialog
	file.file_selected.emit(source.path_join(SOURCE))
	await process_frame
	await process_frame
	var dialog := _last_window(ed._ui, "ConfirmationDialog") as ConfirmationDialog
	if not _check(dialog != null, "読み込んだ作品の演出一覧が開く"):
		return ""
	dialog.confirmed.emit()
	await process_frame
	ed.split_view.set_enabled(true)
	tool.seek(0.1)
	tool.seek(SHOT_TIME)
	var canvas: Control = tool._gv._cutscene
	_check(_visible(tool._gv) and _smoke_at(canvas), "真上・斜めの下見でも同じ再生位置の煙が出る")
	if _headed():
		var screen := await _pixels()
		_check(canvas.get_global_rect().is_equal_approx(ed.split_view.space.get_global_rect())
			and _purple(_at(screen, _stage_at(canvas, SMOKE))), "二画面の範囲に煙の画像を描く")
	var path := folder.path_join(MAP)
	return path if _check(ed._export_map(path), "元粒と子粒を含む地図を書き出す") else ""


func _portable_battle(path: String) -> void:
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": {"map": path, "_attack_team": 0, "_seed": 711,
		"sides": {"0": {"role": "attack", "dir": "west"}, "1": {"role": "defend"}},
		"squads": [{"team": 0, "leader": "soldier", "x": 2, "y": 4, "facing": [1, 0], "troops": []},
			{"team": 1, "leader": "soldier", "x": 20, "y": 14, "facing": [-1, 0], "troops": []}]}}
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	battle.paused = false
	_tick_to(battle, SHOT_TIME)
	battle._process(0.0)
	var view = battle.gimmick_view
	if _check(_visible(view) and _smoke_at(view._cutscene), "元の素材を外した移設先の通常戦闘でも同じ煙が発生する"):
		if _headed():
			var screen := await _pixels()
			_check(_purple(_at(screen, _stage_at(view._cutscene, SMOKE))), "移設した戦闘で同じ座標に煙の画像が出る")
	_tick_to(battle, 1.8)
	battle._process(0.0)
	_check(not _smoke_at(view._cutscene), "通常戦闘でも煙は寿命で消える")
	battle.queue_free()
	await process_frame


func _select_source(edit: Control, id: String) -> bool:
	return _select_metadata(edit.find_child("ParticleFollowupParent", true, false), id)


func _select_trigger(edit: Control, id: String) -> bool:
	return _select_metadata(edit.find_child("ParticleFollowupTrigger", true, false), id)


func _select_metadata(picker: OptionButton, id: String) -> bool:
	if picker == null:
		return false
	for i in picker.item_count:
		if picker.get_item_metadata(i) == id:
			picker.select(i)
			picker.item_selected.emit(i)
			return true
	return false


func _smoke_at(canvas: Control) -> bool:
	if canvas == null:
		return false
	for frame: Dictionary in canvas._pose.get("particles", []):
		if frame.id != "smoke":
			continue
		var points := Cuts.particle_points(frame)
		return points.size() == 3 and Vector2(points[0].x, points[0].y).distance_to(SMOKE) < 4.0
	return false


func _orange(color: Color) -> bool:
	return color.r > 0.85 and color.g > 0.5 and color.b < 0.45


func _purple(color: Color) -> bool:
	return color.r > 0.65 and color.b > 0.78 and color.g < 0.60
