# 戦略制作画面で召喚を設定し、保存した技で通常戦闘に一時部隊が出るか確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const SEED := 41902
const TITLE := "水路の弓兵を呼ぶ"

var passed := 0
var failed := 0


func _initialize() -> void:
	call_deferred("_run")


# 実際のボタンと選択欄で技を作り、シナリオの読み書きを通す。
func _run() -> void:
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	current_scene = editor
	if not _check(_press(editor, "技を作る…"), "戦略エディターから召喚を作る画面を開く"):
		_finish()
		return
	var dialog := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	if not _check(dialog != null and _press(dialog, "召喚を追加"), "制作画面から召喚の技を追加"):
		_finish()
		return
	var id: String = editor.doc.data.battle_skills.keys().back()
	_check(editor.doc.data.battle_skills[id].get("summon") == {"squad": "new", "vanish_with_caster": true, "seconds": 0,
		"level": {"percent": 20}, "place": "caster", "side": "ally"}, "新しい召喚の技には★の召喚の設定が入る")
	# 呼ぶ兵種は召喚の設定の一覧で選ぶ（段階 S7）：弓兵を足して、初めの兵種を外す。
	var chosen := false
	var pick := dialog.find_child("SkillSummonAddPick", true, false) as OptionButton
	if pick != null:
		for i in pick.item_count:
			if pick.get_item_text(i) == "弓兵（archer）" and pick.get_item_metadata(i) == "archer":
				pick.select(i)
				chosen = _press(dialog, "＋ 足す")
				break
	await process_frame
	await process_frame
	var remove := dialog.find_child("SkillSummonItem0", true, false)
	if chosen and remove != null:
		(remove.find_child("SkillSummonItemRemove", true, false) as Button).pressed.emit()
		await process_frame
		await process_frame
	_check(chosen and editor.doc.data.battle_skills[id].get("unit") == "archer", "作者に見える兵種名の弓兵を、安定したIDで選ぶ")
	var title := dialog.find_child("SkillName", true, false) as LineEdit
	var reach := dialog.find_child("SkillReach", true, false) as SpinBox
	var count := dialog.find_child("SkillSummonCount", true, false) as SpinBox
	var alive_cap := dialog.find_child("SkillSummonAliveCap", true, false) as SpinBox
	var windup := dialog.find_child("SkillWindup", true, false) as SpinBox
	var seek := dialog.find_child("SkillPreviewTime", true, false) as HSlider
	var preview := dialog.find_child("SkillPreview", true, false) as Control
	if not _check(title != null and reach != null and count != null and alive_cap != null
			and windup != null and seek != null and preview != null, "兵種の一覧、召喚数、生存上限、射程、溜めと下見がある"):
		_finish()
		return
	title.text = TITLE
	title.text_changed.emit(title.text)
	reach.value = 8.5
	alive_cap.value = 3
	count.value = 2
	windup.value = 0.5
	var summary := dialog.find_child("SkillSummonPreviewSummary", true, false) as Label
	if _check(summary != null, "召喚の下見で基本射程・一度の数・術者ごとの上限を読める"):
		_check(summary.text.contains("8.50 マス") and summary.text.contains("一度に最大 2 体")
			and summary.text.contains("術者ごとの生存上限 3 体"), "設定した射程と二種類の人数が下見に出る")
		_check(summary.text.contains("空き足場") and summary.text.contains("生存枠"),
			"実戦の出現位置と人数を決める条件が下見に出る")
		reach.value = 2.25
		alive_cap.value = 5
		count.value = 4
		_check(summary.text.contains("2.25 マス") and summary.text.contains("一度に最大 4 体")
			and summary.text.contains("術者ごとの生存上限 5 体"), "射程と人数を編集すると下見の表示がすぐ変わる")
		reach.value = 8.5
		count.value = 2
		alive_cap.value = 3
	_check(count.max_value == 3 and alive_cap.min_value == 2 and count.step == 1 and alive_cap.step == 1,
		"個数と生存上限を整数で指定し、互いの上限を超えられない")
	seek.value = 0.30
	var preparing: bool = not preview.get("active")
	seek.value = 0.50
	var releasing: bool = preview.get("active")
	var capture := OS.get_environment("VAHREN_SUMMON_PREVIEW_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		for frame in 5:
			await process_frame
		await RenderingServer.frame_post_draw
		var parent_size := Vector2i(root.get_visible_rect().size)
		_check(dialog.size.x <= parent_size.x and dialog.size.y <= parent_size.y,
			"下見の説明を追加しても技の窓が画面内に収まる")
		_check(root.get_texture().get_image().save_png(capture) == OK, "召喚の下見を画面写真に保存する")
	seek.value = 0.0
	_check(preparing and releasing and not preview.get("active"), "下見の溜め、召喚と巻き戻しが同じ時間軸に出る")
	_check(_press(dialog, "選んだ人材に割り当てる") and editor.doc.data.persons[0].get("battle_skill") == id
		and not editor.doc.data.persons[1].has("battle_skill"), "召喚を選んだ人材だけに割り当てる")

	var file := "user://summon-skill-%d.json" % Time.get_ticks_usec()
	var reopened := Editor.Document.new()
	var roundtrip := editor.doc.save(file) == OK and reopened.open(file) == OK
	DirAccess.remove_absolute(file)
	if not _check(roundtrip, "召喚の技を保存して開き直す"):
		_finish()
		return
	var skill: Dictionary = reopened.data.battle_skills.get(id, {})
	_check(skill.get("name") == TITLE and skill.get("kind") == "summon_wave" and skill.get("unit") == "archer"
		and skill.get("reach") == 8.5 and skill.get("count") == 2 and skill.get("alive_cap") == 3
		and skill.get("windup") == 0.5, "兵種と召喚の設定が再読込に残る")
	_check_invalid(reopened.data, id)

	var core = Strategy.make_core(reopened.data)
	for faction: Dictionary in core.scenario.factions:
		faction.player = faction.id == "blue"
	core.new_game(SEED)
	var attack: Dictionary = core.make_attack(["pilot", "escort"], "workshop_city")
	var stage := Battle.build_stage(core, attack, "attack")
	var assigned: Dictionary = stage.squads[0].get("leader_skill", {})
	if _check(assigned == skill and not stage.squads[1].has("leader_skill"),
			"戦略から出撃する隊長に、保存した召喚だけを渡す"):
		await _check_battle(assigned)
	await _close_trial()
	_finish()


# 欠けた兵種や不正な人数を、保存する前に見つける。
func _check_invalid(scenario: Dictionary, id: String) -> void:
	var invalid := scenario.duplicate(true)
	var skill: Dictionary = invalid.battle_skills[id]
	skill.count = 1.5
	_check(not Editor.Document.validate(invalid).is_empty(), "小数の召喚数は認めない")
	skill.count = 4
	_check(not Editor.Document.validate(invalid).is_empty(), "生存上限を超える召喚数は認めない")
	skill.count = 2
	skill.unit = "missing_summon_species"
	var problem := Editor.Document.validate(invalid)
	_check(problem.contains(TITLE) and problem.contains("missing_summon_species"), "消えた兵種は技名と兵種IDを案内する")


# 普段の戦闘シーンで、増えた一時部隊と戦後の名簿を確認する。
func _check_battle(assigned: Dictionary) -> void:
	var trial: Dictionary = Loader.load_json("res://data/stage_motion.json")
	trial._seed = SEED
	trial._owners = ["pilot", "foe"]
	trial._attack_team = 0
	trial.squads[0].leader_skill = assigned
	trial.squads[1].leader = "archer"
	trial.squads[1].hold = true
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": trial}
	if not _check(change_scene_to_file("res://scenes/main.tscn") == OK, "通常の戦闘シーンに出撃する"):
		bridge.battle_request.clear()
		return
	await scene_changed
	bridge.battle_request.clear()
	var game := current_scene
	game.paused = true
	var sim = game.sim
	if not _check(sim.native.has_method("get_summon_sources") and sim.native.has_method("get_summon_casts"),
			"通常戦闘で一時部隊と溜めの状態を読める"):
		return
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var caster: int = sim.squad_leader[0]
	var first_size: int = sim.n
	var original_squads: int = sim.squad_n
	var casts := PackedFloat32Array()
	for i in 240:
		sim.step()
		casts = sim.native.get_summon_casts()
		if not casts.is_empty():
			break
	if not _check(casts.size() == 4 and int(casts[0]) == caster and sim.n == first_size,
			"術者の溜めが終わるまで一時部隊は増えない"):
		return
	for i in 60:
		sim.step()
		if sim.n > first_size:
			break
	var sources: PackedInt32Array = sim.native.get_summon_sources()
	if not _check(sim.n == first_size + 2 and sources.size() == sim.n
			and sources[first_size] == caster and sources[first_size + 1] == caster,
			"指定した二体が現れ、召喚元が同じ人材になる"):
		return
	var spawned: int = sim.squad_of[first_size]
	_check(spawned >= original_squads and sim.squad_n > spawned
		and sim.squad_members[spawned].has(first_size) and sim.squad_members[spawned].has(first_size + 1)
		and sim.type_ids[sim.utype[first_size]] == "archer" and sim.team[first_size] == sim.team[caster],
		"選んだ弓兵が術者と同じ陣営の一時部隊になる")
	await process_frame
	await process_frame
	var roster := Battle.collect(sim, trial)
	_check(roster.survivors.pilot.troops == 0 and roster.survivors.size() == 2,
		"召喚された兵は戦場にいる間も戦後の部隊人数に入らない")


func _close_trial() -> void:
	if current_scene != null:
		for player: AudioStreamPlayer in current_scene.find_children("*", "AudioStreamPlayer", true, false):
			player.stop()
			player.stream = null
		current_scene.queue_free()
	await create_timer(0.05).timeout


func _press(parent: Node, title: String) -> bool:
	for node in parent.find_children("*", "Button", true, false):
		if node.text == title:
			node.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(parent, title)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok


func _finish() -> void:
	print("召喚の制作から出撃まで　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))
