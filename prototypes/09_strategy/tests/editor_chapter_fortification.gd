# 攻城戦の実画面で門の耐久と途中保存を確認する。
extends "res://tests/editor_chapter_battlefield.gd"

const Events := preload("res://scripts/strategy/scenario_event_editor.gd")


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	node_added.connect(_use_inner_file_dialog)
	_bridge = root.get_node("Bridge")
	_bridge.settings["auto_battle_default"] = false
	_folder = ProjectSettings.globalize_path("user://chapter-fortification-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(_folder)
	if _check(not FileAccess.file_exists(_bridge.save_path(0)), "空のクイックセーブ枠を使う"):
		var doc := await _author_fortification()
		if not doc.is_empty():
			await _preview_fortification(doc)
			await _play_fortification(doc)
		if FileAccess.file_exists(_bridge.save_path(0)):
			DirAccess.remove_absolute(_bridge.save_path(0))
	_bridge.core = null
	_bridge.battle_request.clear()
	_bridge.battle_result.clear()
	_remove_tree(_folder)
	print("守備施設の補修と通常戦闘 成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


func _author_fortification() -> Dictionary:
	var game := await _title()
	_press(game.dialog, "戦略地図を作る")
	var editor := game.get_child(game.get_child_count() - 1)
	_press(editor, "開く…")
	_last_file(editor).file_selected.emit(WORK)
	await process_frame
	var base: Dictionary = editor.doc.get_base("pass")
	_click(editor.map_canvas, editor.map_canvas.map_to_local(Vector2(base.x, base.y)))
	await process_frame
	var control := editor.find_child("StrategyBaseFortification", true, false) as SpinBox
	if not _check(control != null and control.value == 100, "拠点の耐久設定を開く"):
		return {}
	control.value = 125
	_check(base.fortification_percent == 125, "作者画面で初期耐久を変更する")
	_press(editor, "名前を付けて保存…")
	var path := _folder.path_join("補修する新市街.json")
	_last_file(editor).file_selected.emit(path)
	await process_frame
	var authored := Authoring.new()
	if not _check(authored.open(path) == OK and authored.get_base("pass").fortification_percent == 125,
			"作者の保存を開き直して設定を復元する"):
		return {}
	return authored.data


func _preview_fortification(doc: Dictionary) -> void:
	var editor := Events.new()
	editor.scenario = doc
	root.add_child(editor)
	await process_frame
	editor.select_node(1)
	editor._play(true)
	var preview := editor._preview
	if _check(preview != null and preview.flow.current_id == "ready", "再開発と補修を作者画面で下見する"):
		var shown := false
		for child: Node in preview.find_children("*", "Label", true, false):
			shown = shown or "城壁・門の耐久の下見　北岬の新市街 → 160%" in child.text
		_check(shown, "下見に変更後の拠点名と耐久が出る")
	editor.queue_free()
	await process_frame


func _play_fortification(doc: Dictionary) -> void:
	var game := await _title()
	game.set_process(false)
	game._workshop_scenario = doc
	game._open_title()
	if not _check(_press(game.dialog, "渡し守　（", true) and _press(game._story_view, "戦略地図へ"),
		"通常の章から補修前の戦闘へ進む"):
		return
	var battle := await _sortie(game, "mio")
	if battle == null:
		return
	await _finish_sortie(battle)
	game = current_scene
	if not _check(_press(game.dialog, "閉じる [Esc]"), "最初の戦闘を終える"):
		return
	await process_frame
	await process_frame
	var story: Node = game._story_view
	if not _check(story != null and story.flow.current_id == "ready", "再開発で門を補修する"):
		return
	story._advance()
	if not _check(story.flow.current_id == "second" and _press(story, "戦略地図へ"),
		"耐久を条件に分岐して次の攻城戦へ進む"):
		return
	game.on_map_click(game.base_pos("pass"), MOUSE_BUTTON_LEFT)
	_check(game.base_info.text.contains("城壁・門の耐久 160%"), "戦略画面に補修後の耐久を表示する")
	var capture := OS.get_environment("VAHREN_FORTIFICATION_CAPTURE")
	if not capture.is_empty():
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "補修後の画面を記録する")
	battle = await _sortie(game, "ren")
	if battle == null:
		return
	var sim = battle.sim
	var gate: Dictionary = {}
	for structure: Dictionary in sim.structures.list:
		if structure.ob.id == "gate_wood" and structure.team == 1:
			gate = structure
			break
	if not _check(not gate.is_empty() and is_equal_approx(sim.hp[gate.unit], 1120.0),
		"通常出撃で守りの木の門が700から1120になる"):
		return
	var unit: int = gate.unit
	var point: Vector2 = sim.pos[unit]
	sim.native.add_hazard({"shape": "circle", "center": point, "radius": 0.1, "t0": 1, "t1": 2, "dps": 1500.0})
	while sim.tick < 8 and sim.winner == -1:
		sim.step()
	var damaged: float = sim.hp[unit]
	_check(damaged < 1120.0 and damaged > 700.0, "門にダメージが入り、新しい最大耐久が実戦に効く")
	_key(KEY_F5)
	if not _check(FileAccess.file_exists(_bridge.save_path(0)), "攻城戦の途中でクイックセーブする"):
		return
	game = await _title()
	if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true),
		"通常タイトルから攻城戦を開き直す"):
		return
	await process_frame
	await process_frame
	battle = current_scene
	_check(battle != game and battle.sim.tick == 8 and is_equal_approx(battle.sim.hp[unit], damaged),
		"補修済みの門とダメージを同じ刻みで復元する")
