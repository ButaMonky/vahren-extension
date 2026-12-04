# 兵種と配属で確認する部隊・装備の表示を、保存後の戦闘データと照合する。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const MapEditor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Authoring := preload("res://scripts/strategy/scenario_authoring.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const Equipment := preload("res://scripts/strategy/scenario_equipment.gd")
const MOTION := "res://library/共通/motions/workshop_spearman/motion.json"
const PERSON := "pilot"
const CAPTAIN := "tidal_knight"
const SKILL := "tidal_thrust"
var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		root.borderless = true
		root.size = Vector2i(1920, 1080)
	var map := MapEditor.new()
	map.initial_data = _sample()
	root.add_child(map)
	await process_frame
	await _inspect(map)
	map.queue_free()
	await process_frame
	print("配属した部隊の比較　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


# 作品用の騎兵と、その隊長だけへの装備・技・動きを指定する。
func _sample() -> Dictionary:
	var sample: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	var unit: Dictionary = Loader.units_for(sample).knight.duplicate(true)
	unit.merge({"name": "潮渡りの騎兵", "hp": 105, "atk": 21, "def": 9, "speed": 2.0, "move": "horse"}, true)
	sample["unit_defs"] = {CAPTAIN: unit}
	sample["battle_skills"] = {SKILL: Skill.spear("潮切りの槍")}
	var gear := Equipment.defaults("潮明かりの槍")
	gear.bonuses = {"hp": 25, "atk": 5, "def": -2, "speed": 0.25}
	sample["equipment_defs"] = {"tide_spear": gear}
	sample.persons[0].merge({"leader": CAPTAIN, "troop": "archer", "troops": 9, "level": 3,
		"leader_motion": MOTION, "battle_skill": SKILL, "equipment": {"weapon": "tide_spear"}}, true)
	return sample


# 作った部隊を見てから配属を変え、保存した作品の戦闘準備でも同じ値を確認する。
func _inspect(map: Control) -> void:
	var menu := map.find_child("StrategyDataMenu", true, false) as MenuButton
	var popup := menu.get_popup()
	for i in popup.item_count:
		if popup.get_item_text(i) == "兵種と配属…":
			popup.id_pressed.emit(popup.get_item_id(i))
			break
	await process_frame
	var roster := map.get_child(-1) as AcceptDialog
	var panel := roster.find_child("RosterFormation", true, false) as Control
	if not _check(panel != null and panel.is_visible_in_tree(), "選んだ人材の部隊の確認欄を表示する"):
		return
	var strip: Control = panel.find_child("RosterFormationChips", true, false)
	var summary: Label = panel.find_child("RosterFormationSummary", true, false)
	var overrides: Label = panel.find_child("RosterFormationOverrides", true, false)
	_check(strip.slot_count() == 10 and strip.leader_texture != null,
		"隊長と実際の兵9人分のチップを並べる")
	_check("潮渡りの騎兵" in summary.text and "騎馬" in summary.text and "9人" in summary.text and "西の渡し場" in summary.text,
		"隊長・配下と移動、初期配置を確認する")
	_check("潮切りの槍" in overrides.text and "人材指定" in overrides.text and "潮明かりの槍" in overrides.text,
		"人材に指定した技・動き・装備を兵種の基本設定と見分ける")
	_check(_value(panel, "hp", "Base") == "105" and _value(panel, "hp", "Equipped") == "130"
		and _value(panel, "atk", "Base") == "21" and _value(panel, "atk", "Equipped") == "26"
		and _value(panel, "def", "Equipped") == "7" and _value(panel, "speed", "Equipped") == "2.25",
		"兵種の値と装備込みの値を、実際の加算結果で比較する")
	var scroll := roster.find_child("RosterFieldsScroll", true, false) as ScrollContainer
	scroll.ensure_control_visible(panel)
	await process_frame
	await _capture()
	var search := roster.find_child("RosterPersonSearch", true, false) as LineEdit
	search.text = "該当しない人材"
	search.text_changed.emit(search.text)
	_check(not panel.visible, "絞り込みに選択肢がないときは以前の部隊を表示しない")
	search.text = ""
	search.text_changed.emit("")
	_check(panel.visible and strip.slot_count() == 10, "絞り込みを解除すると元の部隊が戻る")
	var people := roster.find_child("RosterPerson", true, false) as OptionButton
	_pick(people, "escort")
	_check("兵種の攻撃" in overrides.text and "装備なし" in overrides.text
		and _value(panel, "hp", "Base") == _value(panel, "hp", "Equipped"),
		"指定のない人材は既定の攻撃・装備のない値を表示する")
	_pick(people, PERSON)
	var troops := roster.find_child("RosterTroop", true, false) as OptionButton
	_pick(troops, "soldier")
	_check(strip.slot_count() == 10 and "歩兵" in summary.text, "配下を変えると兵種の表示がその場で変わる")

	var file := "user://roster-comparison-%d.json" % OS.get_process_id()
	var opened := Authoring.new()
	if _check(map.doc.save(file) == OK and opened.open(file) == OK, "作者の保存と再読込を通る"):
		var core = Strategy.make_core(opened.data)
		core.new_game(677)
		var stage := Battle.build_stage(core, core.make_attack([PERSON], "workshop_city"), "attack")
		var squad: Dictionary = stage.squads[0]
		_check(squad.leader == CAPTAIN and squad.troops == [{"type": "soldier", "count": 9}]
			and squad.leader_equipment[0].name == "潮明かりの槍" and squad.leader_skill.name == "潮切りの槍"
			and squad.leader_motion == MOTION and core.unit_defs[CAPTAIN].hp == 105,
			"再読込後の通常出撃は同じ隊長・配下・装備・技・動きと元の兵種を使う")
	if FileAccess.file_exists(file):
		DirAccess.remove_absolute(file)


func _pick(picker: OptionButton, id: String) -> void:
	for index in picker.item_count:
		if picker.get_item_metadata(index) == id:
			picker.select(index)
			picker.item_selected.emit(index)
			return


func _value(panel: Node, key: String, variant: String) -> String:
	var label: Label = panel.find_child("RosterFormation" + key + variant, true, false)
	return label.text if label != null else ""


func _capture() -> void:
	var dir := OS.get_environment("VAHREN_ROSTER_COMPARISON_CAPTURE")
	if dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image.get_size() == Vector2i(1920, 1080) and image.save_png(dir) == OK, "配属した部隊を1920×1080で保存")


func _check(ok: bool, detail: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", detail)
	return ok
