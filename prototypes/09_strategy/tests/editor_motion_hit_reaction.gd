# 被弾の動きを制作画面で保存し、実戦の命中と描画の経路に渡す。
extends "res://tests/check_motion_maker.gd"

const Data := preload("res://scripts/data_loader.gd")
const BattleMap := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Tileset := preload("res://scripts/tileset.gd")
const View := preload("res://scripts/battle_view.gd")
const SAMPLE := "res://library/共通/motions/workshop_spearman/motion.json"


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
		if picker.get_item_metadata(index) == "hit":
			slot = index
			break
	_verify("被弾の欄を選べる", slot >= 0)
	if slot < 0:
		editor.queue_free()
		await _settle()
		_finish_hit()
		return
	picker.select(slot)
	picker.item_selected.emit(slot)
	var create := maker.find_child("MotionCreateClip", true, false) as Button
	_verify("既存の動きに被弾を追加できる", create != null and maker.current_clip().is_empty())
	if create == null:
		editor.queue_free()
		await _settle()
		_finish_hit()
		return
	create.pressed.emit()
	var duration := maker.find_child("MotionClipDuration", true, false) as SpinBox
	duration.value = 0.24
	var clip := maker.current_clip()
	var root_bone: String = maker.draft.bones[0].id
	clip.tracks[root_bone] = {"rotation": [[0.0, -12.0], [0.24, 0.0]]}
	var dir := "user://hit-reaction-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_absolute(dir)
	var path := dir.path_join("reaction.json")
	maker._save_to(path)
	var saved := Rig.load_file(path)
	_verify("専用の1回再生の被弾クリップを保存して開き直せる",
		saved.has("clips") and saved.clips.get("hit", {}) == clip and not clip.loop)
	var capture := OS.get_environment("VAHREN_HIT_REACTION_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_verify("被弾を編集する実画面を保存する", root.get_texture().get_image().save_png(capture) == OK)
	editor.queue_free()
	await _settle()
	await _battle(path)
	var parts := dir.path_join("reaction_parts")
	for file: String in DirAccess.get_files_at(parts):
		DirAccess.remove_absolute(parts.path_join(file))
	DirAccess.remove_absolute(parts)
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(dir)
	_finish_hit()


func _battle(path: String) -> void:
	var stage: Dictionary = Data.load_json("res://data/stage_motion.json")
	stage.squads[1].leader_motion = path
	var data := Data.load_all(stage)
	data.units.soldier.hp = 1000
	var map := BattleMap.new()
	map.setup(data.map, data.terrains, data.rules, data.objects)
	var sim := Sim.new()
	sim.setup(map, data.stage, data.units, data.rules, 415, data.gimmicks, data.effects, data.move_types)
	var tileset := Tileset.new()
	tileset.setup(data.tileset)
	var view := View.new()
	root.add_child(view)
	view.setup(sim, tileset)
	var regular: int = sim.utype[0]
	var reactive: int = sim.utype[1]
	_verify("通常戦闘は被弾のある兵種だけを登録する",
		view._rig_view._hit_durations.has(reactive) and not view._rig_view._hit_durations.has(regular))
	var hp_before: float = sim.hp[1]
	for step in 240:
		sim.step()
		view.on_step()
		if sim.hp[1] < hp_before:
			break
		if step % 3 == 0:
			view.advance(sim.dt * 3)
	var at := int(view._rig_view._hit_starts.get(1, -1))
	_verify("通常戦闘の実際の命中で対象に被弾が始まる", sim.hp[1] < hp_before and at == sim.tick)
	view.advance(0.0)
	_verify("描画を繰り返しても被弾の開始刻みをずらさない",
		view._rig_view._hit_elapsed(1, reactive, sim.tick, sim.dt) == 0.0)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var reaction_buffer: PackedFloat32Array = view._sprite_mm.buffer.duplicate()
		view._rig_view._hit_starts.erase(1)
		view.advance(0.0)
		await RenderingServer.frame_post_draw
		_verify("同じ時刻でも被弾クリップで通常の描画バッチの姿勢が変わる",
			not reaction_buffer.is_empty() and view._sprite_mm.buffer != reaction_buffer)
		view._rig_view._hit_starts[1] = at
	for step in 9:
		sim.step()
		view.on_step()
	view.advance(sim.dt * 9)
	_verify("被弾クリップが終われば待機・歩きの描画に戻る",
		not view._rig_view._hit_starts.has(1))
	view.queue_free()
	await _settle()


func _finish_hit() -> void:
	print("通常戦闘の被弾モーション　成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng > 0))
