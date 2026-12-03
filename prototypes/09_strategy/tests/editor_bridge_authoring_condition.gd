# 作者がギミック欄で設定した条件を二画面と通常戦闘で点検する。
extends "res://tests/editor_gimmick_bridge_preview.gd"

const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const EVENT := "工房で設定した木橋の崩落"
const BRIDGE := "水路の木橋"
const RECT := Rect2i(22, 10, 3, 10)
const CONDITION := "return units_on_footing() >= 20"


func _initialize() -> void:
	await launch()
	ed._open_path("res://data/maps/town_workshop_bridge.json")
	ed.set_mode("gimmick")
	ed.split_view.restore({"enabled": true, "active": "iso", "linked": false, "ratio": 0.43,
		"centers": {"top": Vector2(23, 14), "iso": Vector2(23, 14)},
		"zooms": {"top": 0.95, "iso": 0.88}})
	ed.minimap.hide()
	await settle()
	var tool = ed.tools[ed._tool_numbers.tool_gimmick]
	var list := ed.find_child("GimmickEventList", true, false) as ItemList
	check("見本の雨と崩落を別々の行から選べる", list != null and list.item_count == 2)
	if list == null or list.item_count != 2:
		await finish("木橋の条件の制作点検")
		return
	list.item_selected.emit(1)
	_push("GimmickEventDuplicate")
	check("複製のボタンで選んだ台本を複製", list.item_count == 3)
	var name_field := ed.find_child("GimmickEventName", true, false) as LineEdit
	name_field.text = EVENT
	name_field.text_submitted.emit(name_field.text)
	list.item_selected.emit(1)
	_push("GimmickEventRemove")
	check("雨と新しい名前の崩落だけが残る", list.item_count == 2 and tool.doc().name == EVENT)
	var source := ed.find_child("GimmickTriggerLua", true, false) as CodeEdit
	var area := ed.find_child("GimmickTriggerArea", true, false) as OptionButton
	var object_field := ed.find_child("GimmickTriggerObject", true, false) as OptionButton
	source.text = ""
	area.select(0)
	object_field.select(0)
	_push("GimmickTriggerApply")
	check("条件の適用ボタンで複製元の条件を外せる", not tool.doc().has("trigger"))
	check("橋の区域と物を選択欄から指定できる", _select(area, "木橋") and _select(object_field, BRIDGE))
	source.text = CONDITION
	_push("GimmickTriggerApply")
	check("台本の条件が画面の設定に更新される", _condition_is_set(tool.doc()))
	await scrub(tool, 0.6)
	var before := await view_bytes()
	check("崩落前の橋が残り、判定がまだ出ない", _bridge_at("bridge_wood", true) and _hazards(tool).is_empty())
	await scrub(tool, 1.15)
	var after := await view_bytes()
	check("真上と斜めの両方の絵が変わる", before[0] != after[0] and before[1] != after[1])
	check("崩落後に足場が消え、そのコマの判定が出る", _bridge_at("bridge_debris", false) and _hazards(tool).size() == 1)
	await scrub(tool, 0.6)
	check("戻すと両方の絵・足場・判定が元に戻る",
		await view_bytes() == before and _bridge_at("bridge_wood", true) and _hazards(tool).is_empty())
	tool.stop()
	var work_path := temp_dir.path_join("木橋の作業.json")
	var exported := temp_dir.path_join("木橋の試戦.json")
	check("地図と新しい台本の作業ファイルを保存", ed._save(work_path))
	ed.close_tab(ed.doc_i, true)
	check("作業ファイルを開き直せる", ed.open_tab(work_path) >= 0)
	ed.set_mode("gimmick")
	list = ed.find_child("GimmickEventList", true, false) as ItemList
	list.item_selected.emit(1)
	check("開き直した台本に条件・雨・橋の配置が残る", _condition_is_set(tool.doc())
		and list.item_count == 2 and ed.map.areas["木橋"] == RECT and _bridge_at("bridge_wood", true))
	check("通常戦闘用に書き出せる", ed._export_map(exported))
	if FileAccess.file_exists(exported):
		await _play_battle(exported)
	await finish("木橋の条件の制作点検")


func _push(control_name: String) -> void:
	var button := ed.find_child(control_name, true, false) as Button
	button.pressed.emit()


func _select(control: OptionButton, item: String) -> bool:
	for i in control.item_count:
		if control.get_item_metadata(i) == item:
			control.select(i)
			return true
	return false


func _condition_is_set(doc: Dictionary) -> bool:
	return doc.name == EVENT and doc.get("trigger") == {"area": "木橋", "object": BRIDGE, "lua": CONDITION}


func _bridge_at(id: String, passable: bool) -> bool:
	return ed.map.object_by_event_name(BRIDGE).get("id") == id \
		and ed.map.can_step(Vector2i(21, 14), Vector2i(22, 14), "foot") == passable


func _hazards(tool) -> Array:
	return tool.tracks().filter(func(tr): return tr.type == "hazard" and Schema.hazard_active_at(tr, tool._ptick, 30))


func _play_battle(path: String) -> void:
	ed.hide()
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	game._open_city_workshop(true)
	game._start_new("blue")
	var intro: Control = game._story_view
	intro._advance()
	intro._advance()
	intro._footer.get_child(1).pressed.emit()
	intro._footer.get_child(1).pressed.emit()
	var core = game.core
	var attack: Dictionary = core.make_attack(["pilot", "escort"], "workshop_city")
	attack.seed = 41902
	core.weather["center"] = "clear"
	var stage := Battle.build_stage(core, attack, "attack")
	stage.map = path
	game._fight(attack, stage)
	await scene_changed
	var battle := current_scene
	battle.paused = true
	var sim = battle.sim
	var bridge: Dictionary = sim.map.object_by_event_name(BRIDGE)
	var buildings := {}
	for building: Dictionary in sim.structures.list:
		buildings[building.unit] = true
	var start := -1
	var teams := Vector2i.ZERO
	var fired := 0
	while sim.winner == -1 and sim.tick < 9200:
		var footing: Vector2i = sim.gimmicks._count_units(RECT, bridge, buildings)[2]
		sim.step()
		for cue: Dictionary in sim.gimmicks.gimmicks:
			if cue.data.name == EVENT and cue.start == sim.tick:
				start = cue.start
				teams = footing
				fired += 1
	check("実戦で攻守の部隊が合計20人以上になって一度だけ発動",
		fired == 1 and teams.x > 0 and teams.y > 0 and teams.x + teams.y >= 20)
	check("実戦で橋が崩落して青が勝利", bridge.id == "bridge_debris" and sim.winner == 0)
	print("木橋の発動 %d刻み（攻%d・守%d）、決着 %d刻み" % [start, teams.x, teams.y, sim.tick])
	root.get_node("Bridge").core = null
