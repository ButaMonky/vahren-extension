# 同梱作品のコピーを通常の作者画面で編集し、保存して開き直した後の出撃を調べる。
extends "res://tests/editor_blank_project_campaign.gd"

const SAMPLE := "res://data/strategy/b04_skill_sample"
const SHOT_NAME := "渡し守の足止め三連射"
const HEAL := 8.0


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	node_added.connect(_use_inner_file_dialog)
	_bridge = root.get_node("Bridge")
	_folder = ProjectSettings.globalize_path("user://b04-editor-%d" % Time.get_ticks_usec())
	var path := _folder.path_join("scenario.json")
	var prepared := DirAccess.make_dir_recursive_absolute(_folder.path_join("assets")) == OK
	for file in ["scenario.json", "assets/yard.json"]:
		prepared = prepared and DirAccess.copy_absolute(SAMPLE.path_join(file), _folder.path_join(file)) == OK
	var original := FileAccess.get_sha256(SAMPLE.path_join("scenario.json"))
	var settings: Variant = _bridge.settings.get("auto_battle_default", false)
	_bridge.settings["auto_battle_default"] = false
	if _check(prepared, "同梱の作品・戦場を試験用フォルダーへ複製"):
		var game := await _title()
		var editor := await _open_sample(game, path)
		if editor != null:
			var saved := await _edit_sample(editor)
			if saved:
				await _reopen_and_fight(path)
	_check(FileAccess.get_sha256(SAMPLE.path_join("scenario.json")) == original, "配布元の作品を保持")
	_bridge.settings["auto_battle_default"] = settings
	_bridge.core = null
	_bridge.battle_request.clear()
	_bridge.battle_result.clear()
	if is_instance_valid(current_scene):
		current_scene.queue_free()
	await process_frame
	_remove_tree(_folder)
	print("技の稽古を作者画面から試遊　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


func _open_sample(game: Node, path: String) -> Control:
	if not _check(_press(game.dialog, "戦略地図を作る"), "タイトルで戦略地図の制作を開く"):
		return null
	var editor := game.get_child(-1) as Control
	if not _check(_press(editor, "開く…") and _last_file(editor) != null, "ファイルメニューから作品を選ぶ"):
		return null
	_last_file(editor).file_selected.emit(path)
	await process_frame
	if not _check(editor.doc.data.name == "鈴の渡し場・技の稽古" and editor.doc.asset_issues().is_empty(),
			"同梱の技と稽古場を解決"):
		return null
	return editor


func _edit_sample(editor: Control) -> bool:
	if not _check(_press(editor, "技を作る…"), "データメニューから技の制作窓を開く"):
		return false
	var dialog := _last_dialog(editor)
	var list := dialog.find_child("SkillList", true, false) as ItemList
	if not _check(_pick_id(list, "b04_heal"), "ミオの手当てを選ぶ"):
		return false
	(dialog.find_child("SkillHealAmount", true, false) as SpinBox).value = HEAL
	var seek := dialog.find_child("SkillPreviewTime", true, false) as Slider
	var preview = dialog.find_child("SkillPreview", true, false)
	seek.value = 0.0
	var before_heal: PackedFloat64Array = preview.heal_preview_health()
	seek.value = 0.1
	_check(before_heal == PackedFloat64Array([40, 100, 40, 100])
		and preview.heal_preview_health() == PackedFloat64Array([48, 100, 40, 100]),
		"下見で負傷した味方だけが8回復し、別の味方・敵・術者は変わらない")
	if not _check(_pick_id(list, "b04_volley") and _press(dialog, "複製"), "ナギの三連射を複製"):
		return false
	_skill = dialog._active
	_set_text(dialog.find_child("SkillName", true, false), SHOT_NAME)
	var on_hit := dialog.find_child("SkillOnHitEffect", true, false) as OptionButton
	if not _check(_pick_id(on_hit, "b04_damp") and _pick_text(dialog._people, "ナギ")
			and _press(dialog, "選んだ人材に割り当てる"), "複製した三連射に鈍足を選び、ナギに割り当てる"):
		return false
	seek = dialog.find_child("SkillPreviewTime", true, false)
	preview = dialog.find_child("SkillPreview", true, false)
	seek.value = 0.59
	var before: int = preview.volley_state().fired
	seek.value = 0.60
	var third: int = preview.volley_state().fired
	seek.value = 0.91
	_check(before == 2 and third == 3 and preview.volley_state().phase == "finished", "下見で最後の発射と硬直終了を確認")
	_close_window(dialog)
	await process_frame
	var save_button := editor.find_child("StrategyQuickSave", true, false) as Button
	_click(save_button, save_button.size * 0.5)
	if not _check(not editor._dirty, "制作画面の保存ボタンをクリックして作品を記録"):
		return false
	return _check(_press(editor, "閉じる"), "保存済みの作品を閉じる")


func _reopen_and_fight(path: String) -> void:
	var game := await _title()
	var editor := await _open_sample(game, path)
	if editor == null:
		return
	var skills: Dictionary = editor.doc.data.battle_skills
	if not _check(skills.has(_skill) and skills[_skill].name == SHOT_NAME and skills[_skill].on_hit_effect == "b04_damp"
			and skills.b04_heal.amount == HEAL and not skills.b04_volley.has("on_hit_effect")
			and editor.doc.data.persons.any(func(p: Dictionary): return p.id == "nagi" and p.battle_skill == _skill),
			"別の制作画面で回復量・複製した技・効果・使い手を読み戻す"):
		return
	var play_button := editor.find_child("StrategyPlay", true, false) as Button
	_click(play_button, play_button.size * 0.5)
	if not _check(_press(game.dialog, "渡し守　（", true), "試遊ボタンをクリックし、渡し守で開始"):
		return
	await process_frame
	_click(game.overlay, game.base_pos("shed"))
	await process_frame
	var selected := []
	for index in game.person_list.item_count:
		var id: String = game.person_list.get_item_metadata(index)
		if id in ["mio", "nagi"]:
			game.person_list.select(index, false)
			game.person_list.multi_selected.emit(index, true)
			selected.append(id)
	if not _check(selected.size() == 2 and _press(game, "出撃"), "ミオとナギを人材一覧で選んで出撃"):
		return
	game.core.rng.seed = 650
	_click(game.overlay, game.base_pos("yard"))
	await process_frame
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "稽古場を選び通常戦闘へ"):
		return
	await scene_changed
	await _observe_battle(current_scene)


func _observe_battle(battle: Node) -> void:
	battle.set_process(false)
	var sim = battle.sim
	var stage: Dictionary = battle.data.stage
	var units := {}
	for i in stage.squads.size():
		units[stage._owners[i]] = sim.squad_leader[sim.stage_squad_ids[i]]
	if not _check(units.has_all(["mio", "nagi", "ao"]) and units.size() == 3 and sim.map.name == "鈴の渡し場の稽古場",
			"作品の戦場に選んだ二人と稽古相手を配置"):
		return
	_key(KEY_F8)
	var log_view := battle.find_child("BattleHitLog", true, false)
	if not _check(log_view != null and log_view.visible, "通常戦闘の命中ログを開く"):
		return
	var damage_ticks := []
	var fired := []
	var first_cast := -1
	var recovered := -1
	var heals := []
	var effect: int = sim.effect_ids.find("b04_damp")
	var expired := -1
	var exact := true
	var previous := 0
	for step in 180:
		battle._process(sim.dt)
		var volley: PackedInt32Array = sim.native.get_projectile_volleys()
		if first_cast < 0 and not volley.is_empty():
			first_cast = volley[2]
		var shots: PackedVector2Array = sim.native.get_homing_shots()
		if shots.has(sim.pos[units.nagi]):
			fired.append(sim.tick - first_cast)
		if recovered < 0 and first_cast >= 0 and volley.is_empty():
			recovered = sim.tick - first_cast
		var events: PackedFloat32Array = sim.native.get_events()
		var landed := false
		for k in range(0, events.size(), 5):
			if int(events[k]) == 0 and int(events[k + 1]) == units.nagi:
				exact = exact and int(events[k + 2]) == units.ao
				landed = true
				damage_ticks.append(sim.tick)
		var healing: PackedFloat32Array = sim.native.get_heal_events()
		for k in range(0, healing.size(), 3):
			exact = exact and int(healing[k]) == units.mio and int(healing[k + 1]) in [units.mio, units.nagi]
			heals.append(healing[k + 2])
		var remaining := _left(sim, units.ao, effect)
		if landed:
			exact = exact and remaining == 36
		if remaining <= 0 and previous > 0:
			expired = sim.tick
		previous = remaining
		exact = exact and _left(sim, units.nagi, effect) <= 0 and _left(sim, units.mio, effect) <= 0
	_check(fired == [6, 12, 18] and recovered == 27, "保存前の下見と同じコマで三発を放ち、硬直が終わる")
	_check(damage_ticks.size() == 3 and exact, "ナギの三発は敵だけに当たり、命中ごとに鈍足36コマを更新")
	_check(not damage_ticks.is_empty() and expired == int(damage_ticks.back()) + 36
		and sim.native.get_projectile_volleys().is_empty(), "最後の命中から36コマで鈍足が消え、連射が終了")
	_check(not heals.is_empty() and heals.has(HEAL) and heals.max() <= HEAL, "保存した回復量8でミオが傷ついた味方を手当て")
	var named_hits := 0
	for row: PackedStringArray in log_view._history:
		if row[1].contains(SHOT_NAME) and row[2].contains("ナギ") and row[3].contains("アオ"):
			named_hits += 1
	_check(named_hits == 3, "F8の実戦ログに作者が付けた技名・使い手・標的が三回並ぶ")
	var filter := log_view.find_child("HitLogFilter", true, false) as LineEdit
	_set_text(filter, "渡し守")
	var table := log_view.find_child("HitLogRows", true, false) as Tree
	var visible_hits := 0
	var visible_heals := 0
	for item: TreeItem in table.get_root().get_children():
		if item.get_text(1).begins_with(SHOT_NAME):
			visible_hits += 1
		if item.get_text(1).begins_with("渡し守の手当て") and item.get_text(4) == "+8.00":
			visible_heals += 1
	_check(visible_hits == 3 and visible_heals > 0, "「渡し守」で絞ると自作の三発と手当てが同じ表に並ぶ")
	var capture := OS.get_environment("VAHREN_B04_AUTHOR_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await create_timer(0.16).timeout
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		_check(image.get_size() == Vector2i(1920, 1080) and image.save_png(capture) == OK, "通常戦闘を1920×1080で記録")


func _left(sim, unit: int, effect: int) -> int:
	var active: PackedInt32Array = sim.native.get_unit_effects(unit)
	for i in range(0, active.size(), 3):
		if active[i] == effect:
			return active[i + 2]
	return 0
