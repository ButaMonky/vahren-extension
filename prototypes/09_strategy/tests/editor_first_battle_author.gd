# 白紙の作品から作った攻守の配置とLua条件を、移した作品の通常戦闘で確かめる。
extends "res://tests/editor_blank_project_campaign.gd"

const DeploymentAuthor := preload("res://tests/first_battle_deployment_author.gd")


func _author_battlefield(editor: Node) -> bool:
	return _check(await DeploymentAuthor.place(editor, self), "空の戦場で攻め・守りの配置区域を描く")


func _start_strategy_test_work(editor: Control) -> bool:
	if not _press(editor, "新規"):
		return false
	return _press(editor.find_child("StrategyNewMapBackground", false, false), "白紙で始める")


func _author_events(editor: Control) -> bool:
	if not await super._author_events(editor) or not _press(editor, "イベントを作る"):
		return false
	var events: Control = editor.get_child(editor.get_child_count() - 1)
	for side in FACTIONS.size():
		if not _pick_text(events._events, "%sの道" % FACTIONS[side]):
			return _check(false, "条件を作る勢力の開始イベントを開く")
		_selected_row(events._nodes, "会話", "opening")
		if not _check(_pick_id(events._new_kind, "branch") and _press(events, "場面を足す"),
				"開始の会話と出撃の間にLua条件を足す"):
			return false
		var condition := events._fields.find_child("ScenarioConditionLua", true, false) as CodeEdit
		if not _check(condition != null, "作者がLuaを書き込む欄がある"):
			return false
		condition.text = "return faction_id() == '%s'" % _factions[0]
		condition.text_changed.emit()
		var fight := "戦闘　草原への出撃"
		var skip := "結末　敗北の結末"
		if not _check(_pick_text(_field(events._fields, "成立したとき"), fight if side == 0 else skip)
				and _pick_text(_field(events._fields, "不成立のとき"), skip if side == 0 else fight),
				"成立・不成立を別々の行き先につなぐ"):
			return false
	_press(events, "地図に戻る")
	await process_frame
	return true


func _author_and_move(map_path: String) -> String:
	var moved := await super._author_and_move(map_path)
	if moved.is_empty():
		return ""
	var scenario: Dictionary = Loader.load_json(moved)
	if not _check(scenario.has("map_image") and scenario.map_image == "",
			"別フォルダーへ書き出した作品が白紙の戦略地図を保つ"):
		return ""
	var path := OS.get_environment("VAHREN_FIRST_BATTLE_WORK")
	if not path.is_empty():
		var pack := ZIPPacker.new()
		if not _check(pack.open(path) == OK, "作者点検の再現作品を保存する"):
			return ""
		var packed := _write_folder(pack, moved.get_base_dir(), "")
		if not _check(pack.close() == OK and packed, "必要な素材ごと再現作品をまとめる"):
			return ""
	return moved


func _write_folder(pack: ZIPPacker, source: String, relative: String) -> bool:
	for entry: String in DirAccess.get_files_at(source):
		if pack.start_file(relative.path_join(entry)) != OK:
			return false
		var status := pack.write_file(FileAccess.get_file_as_bytes(source.path_join(entry)))
		if pack.close_file() != OK or status != OK:
			return false
	for entry: String in DirAccess.get_directories_at(source):
		if not _write_folder(pack, source.path_join(entry), relative.path_join(entry)):
			return false
	return true


func _finish_play(battle: Node, side: int) -> void:
	var sim = battle.sim
	var stage: Dictionary = _bridge.battle_request.stage
	var positioned: bool = sim.stage_squad_ids.size() == 2 and sim.map.deploy.size() == 2
	if positioned:
		for slot in sim.stage_squad_ids.size():
			var squad: int = sim.stage_squad_ids[slot]
			var captain: int = sim.squad_members[squad][0]
			var team: int = stage.squads[slot].team
			var role: String = stage.sides[str(team)].role
			var point := Vector2i(sim.pos[captain].floor())
			positioned = positioned and sim.map.deploy.any(func(area: Dictionary) -> bool:
				return area.role == role and area.rect.has_point(point))
	if not _check(positioned, "%s：自作の攻守の区域に両隊長が配置される" % FACTIONS[side]):
		return
	print("初戦の条件　%s：%sから通常戦闘へ" % [FACTIONS[side], "成立" if side == 0 else "不成立"])
	await super._finish_play(battle, side)
