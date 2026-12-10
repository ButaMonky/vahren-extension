# 制作した倒れる動きを、実戦の死亡から描画バッチの消去まで確認する。
extends "res://tests/editor_motion_hit_reaction.gd"


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var editor: Node = preload("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	await _settle()
	editor.set_mode("motion_maker")
	var maker: Maker = editor.motion_maker
	maker._load_draft(SAMPLE, true)
	maker._phase.select(1)
	maker._phase.item_selected.emit(1)
	var picker := maker.find_child("MotionClipChoice", true, false) as OptionButton
	var slot := -1
	for index in picker.item_count:
		if picker.get_item_metadata(index) == "defeat":
			slot = index
			break
	_verify("動きの編集で「倒れる」を選べる", slot >= 0)
	if slot < 0:
		editor.queue_free()
		await _settle()
		_finish_defeat()
		return
	picker.select(slot)
	picker.item_selected.emit(slot)
	var create := maker.find_child("MotionCreateClip", true, false) as Button
	create.pressed.emit()
	var duration := maker.find_child("MotionClipDuration", true, false) as SpinBox
	duration.value = 0.40
	var clip := maker.current_clip()
	var root_bone: String = maker.draft.bones[0].id
	clip.tracks[root_bone] = {"rotation": [[0.0, 0.0], [0.40, -88.0]]}
	var dir := "user://defeat-motion-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_absolute(dir)
	var path := dir.path_join("defeat.json")
	maker._save_to(path)
	var saved := Rig.load_file(path)
	_verify("1回再生の動きを保存して開き直せる",
		saved.get("clips", {}).get("defeat", {}) == clip and not clip.loop)
	var capture := OS.get_environment("VAHREN_DEFEAT_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		maker.seek(0.32)
		await RenderingServer.frame_post_draw
		_verify("倒れる途中の制作画面を保存する", root.get_texture().get_image().save_png(capture) == OK)
	editor.queue_free()
	await _settle()
	await _defeat_battle(path)
	var parts := dir.path_join("defeat_parts")
	for file: String in DirAccess.get_files_at(parts):
		DirAccess.remove_absolute(parts.path_join(file))
	DirAccess.remove_absolute(parts)
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(dir)
	_finish_defeat()


func _defeat_battle(path: String) -> void:
	var stage: Dictionary = Data.load_json("res://data/stage_motion.json")
	stage.squads[1].leader_motion = path
	var data := Data.load_all(stage)
	data.units.soldier.hp = 1
	var map := BattleMap.new()
	map.setup(data.map, data.terrains, data.rules, data.objects)
	var sim := Sim.new()
	sim.setup(map, data.stage, data.units, data.rules, 415, data.gimmicks, data.effects, data.move_types)
	var tileset := Tileset.new()
	tileset.setup(data.tileset)
	var view := View.new()
	root.add_child(view)
	view.setup(sim, tileset)
	_verify("割り当てた方だけ倒れる動きを登録する",
		view._rig_view._defeat_durations.has(sim.utype[1]) and not view._rig_view._defeat_durations.has(sim.utype[0]))
	for step in 240:
		sim.step()
		view.on_step()
		if sim.winner != -1:
			break
		if step % 3 == 0:
			view.advance(sim.dt * 3)
	_verify("通常戦闘の決着と死亡通知で再生が始まる",
		sim.winner == 0 and sim.alive[1] == 0 and view._rig_view._defeat_times.get(1, -1.0) == 0.0)
	var finished_tick: int = sim.tick
	view.advance(0.0)
	await process_frame
	var visible := RenderingServer.multimesh_get_visible_instances(view._sprite_mm.get_rid())
	var first_pose: PackedFloat32Array = view._sprite_mm.buffer.duplicate()
	view.advance(0.18)
	view.advance(0.0)
	await process_frame
	if DisplayServer.get_name() != "headless":
		_verify("戦闘が終わっても倒れる姿勢が描画バッチ内で動く",
			sim.tick == finished_tick and not first_pose.is_empty() and view._sprite_mm.buffer != first_pose)
		var bars := RenderingServer.multimesh_get_visible_instances(view._bar_mm.get_rid())
		var ongoing: float = view._rig_view._defeat_times[1]
		view._rig_view._defeat_times.erase(1)
		view.advance(0.0)
		await process_frame
		_verify("同じ時刻に倒れる姿勢を出しても体力バーを増やさない",
			RenderingServer.multimesh_get_visible_instances(view._bar_mm.get_rid()) == bars)
		view._rig_view._defeat_times[1] = ongoing
	view.advance(0.24)
	view.advance(0.0)
	await process_frame
	_verify("尺の終わりにクリップが消え、戦闘の刻みは増えない",
		sim.tick == finished_tick and view._rig_view._defeat_times.is_empty())
	if DisplayServer.get_name() != "headless":
		_verify("死亡ユニットの部品は再生中だけ表示する",
			RenderingServer.multimesh_get_visible_instances(view._sprite_mm.get_rid()) < visible)
	view.queue_free()
	await _settle()


func _finish_defeat() -> void:
	print("通常戦闘の倒れるモーション　成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng > 0))
