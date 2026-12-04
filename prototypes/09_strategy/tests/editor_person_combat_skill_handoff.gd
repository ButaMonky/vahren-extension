# 人材と戦闘の技の画面を、同じ人材の保存済みIDで往復する。
extends SceneTree

const MapEditor := preload("res://scripts/strategy/strategy_map_editor.gd")
const SkillEditor := preload("res://scripts/strategy/combat_skill_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const PERSON := "escort"
const OTHER_PERSON := "pilot"
const OLD_SKILL := "shore_strike"
const NEW_SKILL := "gate_strike"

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
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	data.persons[0].name = "浜の案内役"
	data.persons[1].name = "浜の案内役"
	data.persons[0].erase("battle_skill")
	data.persons[1].battle_skill = OLD_SKILL
	data["battle_skills"] = {NEW_SKILL: Skill.spear("門の構え"), OLD_SKILL: Skill.spear("浜の構え")}
	map.initial_data = data
	root.add_child(map)
	await process_frame
	await _visit(map)
	map.queue_free()
	await process_frame
	print("人材と戦闘の技　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


# 実際のデータメニューから人材を開き、同名の二人目を選ぶ。
func _visit(map: Control) -> void:
	var menu := map.find_child("StrategyDataMenu", true, false) as MenuButton
	var popup := menu.get_popup()
	for i in popup.item_count:
		if popup.get_item_text(i) == "人材…":
			popup.id_pressed.emit(popup.get_item_id(i))
			break
	await process_frame
	var people := map.get_child(-1) as AcceptDialog
	var list := people.find_child("StrategyPersonList", true, false) as ItemList
	var search := people.find_child("StrategyPersonSearch", true, false) as LineEdit
	var troops := people.find_child("StrategyPersonTroops", true, false) as SpinBox
	var handoff := people.find_child("StrategyPersonCombatSkill", true, false) as Button
	if not _check(handoff != null and not handoff.disabled, "保存済みの人材から戦闘の技へ移れる"):
		return
	search.text = "浜の案内役"
	search.text_changed.emit(search.text)
	_check(list.item_count == 2, "同名の二人を表示する")
	list.select(1)
	list.item_selected.emit(1)
	_check(people._draft.id == PERSON, "同名でも別IDの二人目を選ぶ")
	await _capture("person-skill-person.png")

	var saved := int(troops.value)
	troops.value = saved - 1 if saved > 0 else 1
	handoff.pressed.emit()
	var prompt := people.find_child("StrategyPersonPending", true, false) as ConfirmationDialog
	if not _check(prompt != null and people.visible and _skills(map) == null, "移動前に未適用の入力を確認する"):
		return
	prompt.canceled.emit()
	_check(people.visible and people._has_pending() and int(troops.value) != saved, "編集を続けると入力と選択が残る")
	handoff.pressed.emit()
	prompt = people.find_child("StrategyPersonPending", true, false) as ConfirmationDialog
	prompt.custom_action.emit(&"discard")
	await process_frame
	await process_frame
	var skills := _skills(map)
	if not _check(skills != null and skills.visible and not people.visible, "変更を捨てて技の画面だけを開く"):
		return
	_check(skills._people.get_selected_metadata() == PERSON and skills._active == OLD_SKILL
		and skills._people.get_item_text(0) != skills._people.get_item_text(1), "正しい人材と割当済みの技が選ばれ、同名者を区別できる")
	await _capture("person-skill-assignment.png")
	skills._skills.select(0)
	skills._skills.item_selected.emit(0)
	_check(_press(skills, "選んだ人材に割り当てる") and map.doc.data.persons[1].battle_skill == NEW_SKILL
		and map.doc.data.persons[0].id == OTHER_PERSON and not map.doc.data.persons[0].has("battle_skill"),
		"選んだ人材だけに技を割り当てる")
	skills.confirmed.emit()
	await process_frame
	await process_frame
	_check(people.visible and people._draft.id == PERSON and people._draft.battle_skill == NEW_SKILL
		and search.text == "浜の案内役" and list.is_selected(1) and int(troops.value) == saved,
		"同じ人材・検索・選択に戻り、捨てた値は残さない")

	var updated := saved - 1 if saved > 0 else 1
	troops.value = updated
	handoff.pressed.emit()
	prompt = people.find_child("StrategyPersonPending", true, false) as ConfirmationDialog
	prompt.confirmed.emit()
	await process_frame
	await process_frame
	skills = _skills(map)
	if _check(skills != null and skills._active == NEW_SKILL and int(map.doc.data.persons[1].troops) == updated,
			"適用して進むと兵数を保存し、更新した技を選ぶ"):
		skills.confirmed.emit()
		await process_frame
		await process_frame
	if not _check(_press(people, "人材を追加") and handoff.disabled, "未保存の新規人材から技の画面へ移さない"):
		return
	var name_field := people.find_child("StrategyPersonName", true, false) as LineEdit
	name_field.text = "浜の案内役・新人"
	name_field.text_changed.emit(name_field.text)
	var base := people.find_child("StrategyPersonBase", true, false) as OptionButton
	base.select(1)
	base.item_selected.emit(1)
	var apply := people.find_child("StrategyPersonApply", true, false) as Button
	var new_id: String = people._draft.id
	if not _check(not apply.disabled, "新しい人材の名前と初期配置を決める"):
		return
	apply.pressed.emit()
	_check(not handoff.disabled, "追加した直後に技の画面へ進める")
	handoff.pressed.emit()
	await process_frame
	await process_frame
	skills = _skills(map)
	if _check(skills != null and skills._people.get_selected_metadata() == new_id,
			"作った直後の人材を技の画面で選ぶ"):
		skills.confirmed.emit()
		await process_frame
		await process_frame
		_check(people.visible and people._draft.id == new_id, "新しく作った人材に戻れる")


func _skills(map: Node) -> AcceptDialog:
	for child: Node in map.get_children():
		if child is SkillEditor and not child.is_queued_for_deletion():
			return child
	return null


func _press(parent: Node, label: String) -> bool:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == label and not button.disabled:
			button.pressed.emit()
			return true
	return false


func _capture(name: String) -> void:
	var dir := OS.get_environment("VAHREN_PERSON_SKILL_CAPTURE")
	if DisplayServer.get_name() == "headless" or dir.is_empty():
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image.get_size() == Vector2i(1920, 1080) and image.save_png(dir.path_join(name)) == OK, "1920×1080の画面を保存する")


func _check(ok: bool, detail: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", detail)
	return ok
