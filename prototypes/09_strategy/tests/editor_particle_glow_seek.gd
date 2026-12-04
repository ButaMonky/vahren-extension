# 粒子を照らす二つの発光を、下見・戦略・通常戦闘で前後に再生する。
extends "res://tests/editor_cutscene_particle_spaces.gd"

const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const MapModel := preload("res://scripts/battle_map.gd")
const ON := 0.35
const OFF := 0.7
const DEAD := 1.3
const HALO := Vector2(638, 470)


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var shot := _particle_glow_shot()
	if not _check(Cuts.validate(shot).is_empty(), "短い火の粉と重なる二つの発光を用意　" + Cuts.validate(shot)):
		_finish_glow()
		return
	var work := Workbench.new()
	root.add_child(work)
	work.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	work.edit_shot(shot)
	await process_frame
	var author := await _rewind_glow(work._canvas, work.seek, "制作の下見")
	work.queue_free()
	await process_frame

	var player := Player.new()
	root.add_child(player)
	var event := {"id": "particles", "name": "火の粉", "start": "open", "nodes": [
		{"id": "open", "kind": "shot", "title": "火の粉", "shot": shot, "next": "end"},
		{"id": "end", "kind": "end", "text": ""}]}
	if _check(player.begin(event, {}), "戦略の演出を再生"):
		player.set_process(false)
		var strategy := await _rewind_glow(player._canvas, player._canvas.seek, "戦略の演出")
		if _headed():
			_check(absf(author.r - strategy.r) < 0.12, "制作と戦略の同じ時刻で火の粉の光が一致")
	player.queue_free()
	await process_frame
	await _battle_glow(shot)
	_finish_glow()


func _particle_glow_shot() -> Dictionary:
	var fire := _particle("fire", Vector2(600, 470), Color("#ff581c"))
	fire.end = 1.6
	fire.properties.size = 58.0
	fire.emitter.lifetime = 0.9
	var region := {"x": 420, "y": 285, "width": 430, "height": 380}
	var first := {"kind": Cuts.REGION_GLOW, "id": "base_glow", "start": 0.0, "end": 1.6,
		"region": region, "properties": {"strength": 150.0, "threshold": 46.0, "radius": 85.0, "feather": 0.0}}
	var second := first.duplicate(true)
	second.id = "extra_glow"
	second.keys = {"strength": [[0.0, 150.0, "step"], [0.6, 0.0]]}
	return {"duration": 1.6, "tracks": [fire, first, second]}


func _rewind_glow(canvas: Control, seek: Callable, label: String) -> Color:
	seek.call(ON)
	var initial := await _halo_pixel(canvas)
	_check(_copies(canvas) == [BackBufferCopy.COPY_MODE_RECT, BackBufferCopy.COPY_MODE_RECT],
		label + "：二つの発光が順に下の画面を読む")
	seek.call(OFF)
	var single := await _halo_pixel(canvas)
	_check(_copies(canvas) == [BackBufferCopy.COPY_MODE_RECT, BackBufferCopy.COPY_MODE_DISABLED],
		label + "：二つ目の発光を消す")
	seek.call(DEAD)
	var absent := await _halo_pixel(canvas)
	seek.call(ON)
	var after := await _halo_pixel(canvas)
	_check(_copies(canvas) == [BackBufferCopy.COPY_MODE_RECT, BackBufferCopy.COPY_MODE_RECT],
		label + "：巻き戻して同じ範囲の画面をコピーし直す")
	if _headed():
		print("%s 画素：初回 %.4f・片方 %.4f・消滅 %.4f・巻戻 %.4f" %
			[label, initial.r, single.r, absent.r, after.r])
		_check(initial.r > single.r + 0.03 and single.r > absent.r + 0.06,
			label + "：火の粉からの光が重なり、粒子の寿命が終わると残らない")
		_check(absf(after.r - initial.r) < 0.025, label + "：巻き戻しで二つの光が同じ画素に戻る")
	return after


func _copies(canvas: Control) -> Array[int]:
	var result: Array[int] = []
	for item: Dictionary in canvas._glows:
		result.append(item.copy.copy_mode)
	return result


func _halo_pixel(canvas: Control) -> Color:
	var frame := await _pixels()
	return _at(frame, _stage_at(canvas, HALO)) if _headed() else Color.BLACK


func _battle_glow(shot: Dictionary) -> void:
	var folder := ProjectSettings.globalize_path("user://particle-glow-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder.path_join("fire.json")
	var model := MapModel.blank_dict(24, 18)
	model.gimmicks = ["fire"]
	model.gimmick_scripts = {"fire": {"name": "火の粉", "start": {"type": "time", "t": 0.0},
		"tracks": [{"type": "cutscene", "at": 0.0, "shot": shot}]}}
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(MapModel.dict_to_text(model))
	file.close()
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": {"map": path, "_attack_team": 0, "_seed": 664,
		"sides": {"0": {"role": "attack", "dir": "west"}, "1": {"role": "defend"}},
		"squads": [{"team": 0, "leader": "soldier", "x": 2, "y": 4, "facing": [1, 0], "troops": []},
			{"team": 1, "leader": "soldier", "x": 20, "y": 14, "facing": [-1, 0], "troops": []}]}}
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	battle.paused = false
	_tick_to(battle, ON)
	battle._process(0.0)
	var canvas: Control = battle.gimmick_view._cutscene
	if _check(canvas != null and absf(canvas.seconds - ON) < 0.06, "通常戦闘の時刻から地図の演出が始まる"):
		await _rewind_glow(canvas, canvas.seek, "通常戦闘の演出")
	bridge.battle_request = {}
	unload_current_scene()
	await process_frame
	_remove(folder)


func _finish_glow() -> void:
	print("粒子と発光の時間移動　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))
