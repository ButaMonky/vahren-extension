# 作者が指定した状態効果の周期、耐性、保存を既存の戦闘計算で検査する。
extends SceneTree

const Active := preload("res://scripts/strategy/active_battle_save.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Map := preload("res://scripts/battle_map.gd")
const Author := preload("res://scripts/strategy/scenario_authoring.gd")
const Editor := preload("res://scripts/strategy/scenario_effect_editor.gd")
const SEED := 558
const EFFECT := "author_period_lua"
const SOURCE := "if hp() == max_hp() and effect_stacks() == 1 and battle_tick() == 30 then\n\tdamage(8)\nelseif hp() < max_hp() then\n\theal(3)\nend"
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not _check(ClassDB.class_has_method("BattleNative", "step_effect_pulses"),
			"戦闘の既存周期でLuaの結果を使う入口がある"):
		_finish()
		return
	var scripted := _fixture(SOURCE)
	var fixed := _fixture("")
	_check(scripted.prepare_checkpoint(), "作った効果を含む戦闘を保存できる")
	_advance(scripted, 29)
	_check(scripted.hp[0] == scripted.max_hp[0], "周期の前には体力を変えない")
	scripted.step()
	_advance(fixed, 30)
	_check(scripted.hp[0] == scripted.max_hp[0] - 8 and scripted.hp[1] == scripted.max_hp[1] - 4,
		"Luaのダメージを実戦に適用し、耐性50%を保つ")
	_check(scripted.hp[2] == scripted.max_hp[2], "効果を持たない乾地の敵には適用しない")
	_check(fixed.hp[0] == fixed.max_hp[0] - 2, "Luaを省略した効果は作者設定の固定値を使う")
	var saved := scripted.capture_checkpoint()
	var incompatible := _fixture(SOURCE)
	incompatible._period_lua_mask.clear()
	_check(incompatible.prepare_checkpoint() and not incompatible.restore_checkpoint(saved),
		"周期Luaを処理できない戦闘ライブラリへ途中記録を移せない")
	var restored := _fixture(SOURCE)
	var different := _fixture("damage(1)")
	_check(different.prepare_checkpoint() and not different.restore_checkpoint(saved), "本文を変えた戦闘に途中記録を適用しない")
	if _check(not saved.is_empty() and restored.prepare_checkpoint() and restored.restore_checkpoint(saved),
			"周期が過ぎた刻みを保存・再読込できる"):
		_advance(scripted, 30)
		_advance(restored, 30)
		_check(restored.hp[0] == restored.max_hp[0] - 5 and is_equal_approx(restored.hp[1], restored.max_hp[1] - 2.5),
			"次の周期に体力の条件を読み、回復が一度だけ起きる")
		_check(restored.capture_checkpoint() == scripted.capture_checkpoint(), "再開した戦闘と直進の戦闘が一致する")
	var bad := _fixture("damage(10)\nundefined_command()")
	_advance(bad, 30)
	_check(bad.hp[0] == bad.max_hp[0], "Luaが失敗したときは途中で指定したダメージを適用しない")
	var bad_number := _fixture("heal(1 / 0)")
	_advance(bad_number, 30)
	_check(bad_number.hp[0] == bad_number.max_hp[0], "無限大の回復を適用しない")
	var looping := _fixture("while true do end")
	_advance(looping, 30)
	_check(looping.hp[0] == looping.max_hp[0] and looping.tick == 30, "命令数を超えたLuaを止め、戦闘は進む")
	await _author()
	_finish()


func _advance(sim: RefCounted, steps: int) -> void:
	for i in steps:
		sim.step()


func _fixture(source: String) -> Sim:
	var data := Loader.load_all()
	data.effects[EFFECT] = {"name": "試作の風", "duration_sec": 3.0,
		"period_sec": 1.0, "hp_per_period": -2.0, "resist": "author_pulse", "period_lua": source}
	data.terrains.grass.effects = [{"id": EFFECT, "stacks": 1}]
	data.units.period_unit = data.units.soldier.merged({"speed": 0.0, "range": 0.0}, true)
	data.units.period_resist = data.units.period_unit.merged({"resist": {"author_pulse": 0.5}}, true)
	var map := Map.blank_dict(12, 6)
	map.terrain_palette = {"g": "grass", "s": "sand"}
	for y in 6:
		map.terrain[y] = "ggggssssssss"
	data.map = map
	data.stage = {"squads": []}
	for item: Array in [["period_unit", 0, 1.5, 1.5], ["period_resist", 0, 1.5, 4.5], ["period_unit", 1, 10.5, 4.5]]:
		data.stage.squads.append({"leader": item[0], "team": item[1], "x": item[2], "y": item[3],
			"facing": [1, 0], "troops": [], "hold": true})
	data.gimmicks = []
	var sim := Active.make_sim(data, SEED)
	for team in 2:
		sim.set_auto(team, false)
	return sim


func _author() -> void:
	root.size = Vector2i(1920, 1080)
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	data.effect_defs = {EFFECT: {"name": "試作の風", "duration_sec": 3, "period_sec": 1}}
	var editor := Editor.new()
	editor.scenario = data
	root.add_child(editor)
	editor.popup_centered(Vector2i(780, 650))
	await process_frame
	var button := editor.find_child("ScenarioEffectPeriodLua", true, false) as Button
	if not _check(button != null, "作品の効果を作る画面から周期のLuaを開ける"):
		editor.queue_free()
		await process_frame
		return
	button.pressed.emit()
	await process_frame
	var lua := editor.find_child("ScenarioEffectPeriodSource", true, false) as CodeEdit
	var trial := editor.find_child("ScenarioEffectPeriodTry", true, false) as Button
	var result := editor.find_child("ScenarioEffectPeriodResult", true, false) as Label
	var save := editor.find_child("ScenarioEffectPeriodSave", true, false) as Button
	if _check(lua != null and trial != null and result != null and save != null, "Luaの編集、下見と確定の操作がある"):
		lua.text = SOURCE
		var capture := OS.get_environment("VAHREN_EFFECT_PERIOD_CAPTURE")
		if capture.is_empty():
			trial.pressed.emit()
		else:
			await process_frame
			var window := trial.get_window()
			_check(window.size.x <= root.size.x and window.size.y <= root.size.y
				and Rect2(Vector2.ZERO, Vector2(window.size)).encloses(trial.get_global_rect()),
				"1920×1080で下見のボタンが窓に収まる")
			var point := Vector2(window.position) + window.get_final_transform() * trial.get_global_rect().get_center()
			var motion := InputEventMouseMotion.new()
			motion.position = point
			motion.global_position = point
			root.push_input(motion, true)
			for down in [true, false]:
				var event := InputEventMouseButton.new()
				event.button_index = MOUSE_BUTTON_LEFT
				event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
				event.pressed = down
				event.position = point
				event.global_position = point
				root.push_input(event, true)
		_check(result.text.contains("+3") and not data.effect_defs[EFFECT].has("period_lua"), "体力60の下見で回復し、確認だけでは定義を変えない")
		if not capture.is_empty():
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(capture) == OK, "1920×1080の効果Lua画面を記録")
		save.pressed.emit()
		var document := Author.new()
		document.begin_trial_edit(data, {})
		var path := "user://effect-period-%d.json" % Time.get_ticks_usec()
		var reopened := Author.new()
		var read := document.save(path) == OK and reopened.open(path) == OK
		_check(read and reopened.data.effect_defs[EFFECT].period_lua == SOURCE, "作者が入力したLuaを作品に保存・再読込する")
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	editor.queue_free()
	await process_frame


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok


func _finish() -> void:
	print("状態効果の周期Lua　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
