# 装備を作り、別の場所に移した作品から通常戦闘へ出して、隊長だけに効くことを確認する。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const StrategyData := preload("res://scripts/strategy/strategy_data.gd")
const StrategyBattle := preload("res://scripts/strategy/strategy_battle.gd")
const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const WEAPON := "watch_bow"
const ARMOR := "watch_coat"

var passed := 0
var failed := 0
var _folder := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_folder = ProjectSettings.globalize_path("user://equipment-test-%d" % Time.get_ticks_usec())
	var outgoing := _folder.path_join("outgoing")
	var incoming := _folder.path_join("incoming")
	DirAccess.make_dir_recursive_absolute(outgoing)
	DirAccess.make_dir_recursive_absolute(incoming)

	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	# 装備のある隊長、装備のない隊長、配下の三者を初期値が同じ弓兵にする。
	for person: Dictionary in editor.initial_data.persons:
		if person.id == "pilot" or person.id == "escort":
			person.merge({"leader": "archer", "troop": "archer", "troops": 1}, true)
		elif person.id == "keeper":
			person.troops = 0
	root.add_child(editor)
	if not _check(_press(editor, "装備…"), "戦略マップから装備の画面を開く"):
		_finish()
		return
	var dialog: Node = editor.get_child(editor.get_child_count() - 1)
	if not await _author(dialog, editor.doc.data):
		_finish()
		return
	var created: Dictionary = editor.doc.data
	var expected_defs: Dictionary = created.equipment_defs.duplicate(true)
	var expected_mounts: Dictionary = created.persons[0].equipment.duplicate(true)
	dialog.queue_free()
	await process_frame

	var original := _folder.path_join("saved.json")
	var written := Editor.Document.new()
	if not _check(_file_action(editor, "名前を付けて保存…", original) and written.open(original) == OK,
			"戦略エディターから装備を含む作品を保存して開き直す"):
		_finish()
		return
	_check(written.data.equipment_defs == expected_defs and written.data.persons[0].equipment == expected_mounts,
		"保存した装備の定義と、人材の初期装備が一致する")

	await process_frame
	if not _check(_file_action(editor, "作品を書き出す…", outgoing, true), "作品を持ち運び用に書き出す"):
		_finish()
		return
	var packages := DirAccess.get_directories_at(outgoing)
	var moved := incoming.path_join("移した作品")
	if not _check(packages.size() == 1 and DirAccess.rename_absolute(outgoing.path_join(packages[0]), moved) == OK,
			"書き出した作品フォルダーを別の場所に移せる"):
		_finish()
		return

	editor.queue_free()
	await process_frame
	var reopened := Editor.new()
	root.add_child(reopened)
	var relocated := moved.path_join("シナリオ.json")
	if not _check(_file_action(reopened, "開く…", relocated) and reopened._path == relocated,
			"別の編集画面で移した作品を開く"):
		_finish()
		return
	# ファイルを選び終わった窓が閉じてから、検査から次の窓を開く。
	await process_frame
	var data: Dictionary = reopened.doc.data
	_check(data.get("equipment_defs") == expected_defs and data.persons[0].get("equipment") == expected_mounts,
		"移した作品に武器・防具の能力、耐性と初期装備がそろう")
	var broken := data.duplicate(true)
	broken.persons[0].equipment.weapon = "missing_weapon"
	broken.persons[0].equipment["broken_slot"] = WEAPON
	var repairs := Inspector.inspect(broken).filter(func(issue: Dictionary) -> bool:
		return issue.route == "person_equipment" and issue.id == "pilot")
	if _check(repairs.size() == 1, "検査が存在しない装備を使う人材の設定に案内する"):
		reopened.doc.data = broken
		reopened._go_to_project_issue(repairs[0])
		var fix_window := reopened.get_child(reopened.get_child_count() - 1)
		var clear := fix_window.find_child("ScenarioEquipmentClearInvalid", true, false) as Button
		if _check(clear != null and clear.visible, "装備画面から無効な指定を外せる"):
			clear.pressed.emit()
			_check(broken.persons[0].equipment == {"armor": ARMOR},
				"存在しない装備と未知の枠だけを取り除き、有効な防具を保つ")
	reopened.queue_free()
	await process_frame
	await _battle(data)
	_finish()


func _author(dialog: Node, data: Dictionary) -> bool:
	if not _check(_add(dialog, WEAPON, "見張りの長弓", "weapon")
			and _number(dialog, "Bonus_range", 4.0)
			and _number(dialog, "Bonus_hp", 25.0)
			and _number(dialog, "Resist_fire", 40.0),
			"武器を作り、名前・射程・体力・火への耐性を設定できる"):
		return false
	if not _check(_add(dialog, ARMOR, "見張りの上着", "armor") and _number(dialog, "Bonus_hp", 7.0),
			"防具を作って別の体力補正を設定できる"):
		return false
	var person := dialog.find_child("ScenarioEquipmentPerson", true, false) as OptionButton
	var weapon := dialog.find_child("ScenarioEquipmentEquip_weapon", true, false) as OptionButton
	var armor := dialog.find_child("ScenarioEquipmentEquip_armor", true, false) as OptionButton
	if not _check(_select(person, "pilot") and _select(weapon, WEAPON) and _select(armor, ARMOR),
			"同じ人材の武器と防具に別々の装備を割り当てられる"):
		return false
	var definitions: Dictionary = data.get("equipment_defs", {})
	var bow: Dictionary = definitions.get(WEAPON, {})
	var coat: Dictionary = definitions.get(ARMOR, {})
	if not _check(bow.get("name") == "見張りの長弓" and bow.get("slot") == "weapon"
			and bow.get("bonuses") == {"hp": 25.0, "range": 4.0}
			and is_equal_approx(float(bow.get("resist", {}).get("fire", 0.0)), 0.4)
			and coat.get("name") == "見張りの上着" and coat.get("slot") == "armor"
			and coat.get("bonuses") == {"hp": 7.0}
			and data.persons[0].get("equipment") == {"weapon": WEAPON, "armor": ARMOR}
			and not data.persons[1].has("equipment"), "画面で指定した数値・装備枠・持ち主が作品のデータに入る"):
		return false

	var capture := OS.get_environment("VAHREN_EQUIPMENT_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		_check((dialog as Window).get_texture().get_image().save_png(capture) == OK, "装備の画面写真を書き出す")

	# 最後に作った防具はまだ選択中なので、使われている状態で削除を試みる。
	var remove := dialog.find_child("ScenarioEquipmentRemove", true, false) as Button
	var status := dialog.find_child("ScenarioEquipmentStatus", true, false) as Label
	if not _check(remove != null and status != null, "装備の削除とその説明にアクセスできる"):
		return false
	remove.pressed.emit()
	return _check(data.equipment_defs.has(ARMOR) and status.text.contains("使っています"),
		"使用中の防具は持ち主を案内し、誤って消さない")


func _add(dialog: Node, id: String, display_name: String, slot: String) -> bool:
	var input := dialog.find_child("ScenarioEquipmentId", true, false) as LineEdit
	var picker := dialog.find_child("ScenarioEquipmentSlot", true, false) as OptionButton
	var button := dialog.find_child("ScenarioEquipmentAdd", true, false) as Button
	if input == null or button == null or not _select(picker, slot):
		return false
	input.text = id
	button.pressed.emit()
	var list := dialog.find_child("ScenarioEquipmentList", true, false) as ItemList
	if list == null or list.get_selected_items().is_empty() or list.get_item_metadata(list.get_selected_items()[0]) != id:
		return false
	var name_input := dialog.find_child("ScenarioEquipmentName", true, false) as LineEdit
	if name_input == null:
		return false
	name_input.text = display_name
	name_input.text_submitted.emit(display_name)
	return true


func _number(dialog: Node, handle: String, value: float) -> bool:
	var input := dialog.find_child("ScenarioEquipment" + handle, true, false) as SpinBox
	if input == null:
		return false
	input.value = value
	return is_equal_approx(input.value, value)


func _select(option: OptionButton, id: String) -> bool:
	if option == null:
		return false
	for i in option.item_count:
		if option.get_item_metadata(i) == id:
			option.select(i)
			option.item_selected.emit(i)
			return true
	return false


func _file_action(editor: Node, command: String, location: String, folder := false) -> bool:
	if not _press(editor, command):
		return false
	for child: Node in editor.get_children():
		if child is FileDialog and not child.is_queued_for_deletion():
			if folder:
				child.dir_selected.emit(location)
			else:
				child.file_selected.emit(location)
			return true
	return false


func _press(target: Node, title: String) -> bool:
	for button: Button in target.find_children("*", "Button", true, false):
		if button.text == title:
			button.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(target, title)


func _battle(data: Dictionary) -> void:
	var core = StrategyData.make_core(data)
	core.new_game(16489)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(core.to_dict()))
	var restored = StrategyData.make_core(saved.scenario)
	restored.from_dict(saved)
	if not _check(restored.persons.pilot.equipment == core.persons.pilot.equipment
			and restored.scenario.equipment_defs == core.scenario.equipment_defs,
			"戦略の進行をセーブして読んでも、装備の定義と初期装備がそろう"):
		return
	var attack: Dictionary = restored.make_attack(["pilot", "escort"], "workshop_city")
	attack.seed = 18809
	var stage := StrategyBattle.build_stage(restored, attack, "attack")
	var equipped: int = stage._owners.find("pilot")
	var plain: int = stage._owners.find("escort")
	var enemy: int = stage._owners.find("keeper")
	if not _check(equipped >= 0 and plain >= 0 and enemy >= 0
			and stage.squads[equipped].get("leader_equipment", []).size() == 2
			and stage.squads[plain].get("leader_equipment", []).is_empty(),
			"普通の出撃では、装備した人材の隊長だけに武器と防具を渡す"):
		return
	# 二人の弓兵を、補正した弓だけが相手に届く間隔で同じ高さに固定する。
	stage.map = "maps/town_workshop.json"
	stage.extra_gimmicks = []
	stage.squads[equipped].merge({"x": 6.5, "y": 13.5, "facing": [1, 0], "hold": true}, true)
	stage.squads[plain].merge({"x": 6.5, "y": 15.5, "facing": [1, 0], "hold": true}, true)
	stage.squads[plain]["leader_equipment"] = [null]
	stage.squads[enemy].merge({"x": 14.5, "y": 13.5, "facing": [-1, 0], "hold": true}, true)

	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	if not _check(change_scene_to_file("res://scenes/main.tscn") == OK, "通常の戦闘画面を開く"):
		bridge.battle_request.clear()
		return
	await scene_changed
	bridge.battle_request.clear()
	var game := current_scene
	game.paused = true
	var sim = game.sim
	var attacker_squad: int = sim.stage_squad_ids[equipped]
	var other_squad: int = sim.stage_squad_ids[plain]
	var enemy_squad: int = sim.stage_squad_ids[enemy]
	var attacker: int = sim.squad_leader[attacker_squad]
	var ally: int = sim.squad_leader[other_squad]
	var target: int = sim.squad_leader[enemy_squad]
	var hp: PackedFloat32Array = sim.native.get_hp()
	var stock: Dictionary = Loader.load_json("res://data/units.json").archer
	var ally_type: Dictionary = sim.types[sim.utype[ally]]
	var troop := -1
	for member: int in sim.squad_members[attacker_squad]:
		if member != attacker:
			troop = member
			break
	_check(troop >= 0 and is_equal_approx(hp[attacker], float(stock.hp) + 32.0)
		and is_equal_approx(hp[ally], float(stock.hp)) and is_equal_approx(hp[troop], float(stock.hp))
		and sim.utype[ally] == sim.utype[troop] and is_equal_approx(float(ally_type.range), float(stock.range)),
		"実際の戦闘で装備の体力補正が合算され、同じ兵種の別の隊長と配下は元の値で出る")

	sim.set_auto(0, false)
	sim.set_auto(1, false)
	sim.want_events = true
	var native_hp := hp[target]
	var long_hit := false
	var plain_hit := false
	for step in 180:
		sim.step()
		for event: Dictionary in sim.events:
			if event.type != "hit" or event.to != target:
				continue
			if event.from == attacker and sim.pos[attacker].distance_to(sim.pos[target]) > float(stock.range) + 1.0:
				long_hit = true
			if event.from == ally:
				plain_hit = true
		if long_hit:
			break
	_check(long_hit and not plain_hit and sim.hp[target] < native_hp,
		"射程が伸びた隊長の弓が元の射程外で命中し、相手の体力が減る")
	_check_fire_resistance(sim, attacker, ally)
	game.set_process(false)
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	await create_timer(0.2).timeout
	game.queue_free()
	await process_frame


# 同じ兵種の二人に同じ効果をかけ、最初の燃焼ダメージだけを比べる。
func _check_fire_resistance(sim, wearer: int, plain: int) -> void:
	var burn: int = sim.effect_ids.find("burn")
	if not _check(burn >= 0, "戦闘に火の効果が読み込まれている"):
		return
	var initial_wearer: float = sim.hp[wearer]
	var initial_plain: float = sim.hp[plain]
	sim.native.apply_effect(wearer, burn, 1)
	sim.native.apply_effect(plain, burn, 1)
	var bare_loss := 0.0
	for step in 60:
		sim.step()
		bare_loss = initial_plain - sim.hp[plain]
		if bare_loss > 0.0:
			break
	var protected_loss: float = initial_wearer - sim.hp[wearer]
	_check(is_equal_approx(bare_loss, 4.0) and absf(protected_loss - bare_loss * 0.6) < 0.01,
		"火に40%の耐性がある装備の隊長だけ、最初の燃焼ダメージが4から2.4に減る")


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok


func _cleanup(path: String) -> void:
	for child: String in DirAccess.get_directories_at(path):
		_cleanup(path.path_join(child))
	for file: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)


func _finish() -> void:
	_cleanup(_folder)
	print("作品の初期装備　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))
