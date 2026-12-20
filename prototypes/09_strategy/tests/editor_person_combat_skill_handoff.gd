# 人材と戦闘の技の画面を、同じ人材の保存済みIDで往復する。
extends SceneTree

const MapEditor := preload("res://scripts/strategy/strategy_map_editor.gd")
const SkillEditor := preload("res://scripts/strategy/combat_skill_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const PERSON := "escort"
const OTHER_PERSON := "pilot"
const OLD_SKILL := "gate_strike_" + "very_long_shared_skill_id_tail_2"
const NEW_SKILL := "gate_strike_" + "very_long_shared_skill_id_tail_1"
const LONG_NAME := "Twin strike 非常に長い日本語技名非常に長い日本語技名非常に長い日本語技名非常に長い日本語技名非常に長い日本語技名非常に長い日本語技名"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		root.borderless = true
		root.size = Vector2i(1366, 768) if OS.get_environment("VAHREN_SKILL_NARROW") == "1" else Vector2i(1920, 1080)
	var map := MapEditor.new()
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	data.persons[0].name = "浜の案内役"
	data.persons[1].name = "浜の案内役"
	data.persons[0].erase("battle_skill")
	data.persons[1].battle_skill = OLD_SKILL
	data["battle_skills"] = {NEW_SKILL: Skill.spear(LONG_NAME), OLD_SKILL: Skill.spear(LONG_NAME), "unique_skill": Skill.spear("Unique strike")}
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

	# 作った人材の値は打ったその場で作品に入るので、技の画面へは確認なしで移る（#846）。
	var saved := int(troops.value)
	var changed := saved - 1 if saved > 0 else 1
	troops.value = changed
	_check(int(map.doc.data.persons[1].troops) == changed and not people._has_pending(), "兵数はその場で作品に入り、未適用にならない")
	handoff.pressed.emit()
	await process_frame
	await process_frame
	var skills := _skills(map)
	if not _check(skills != null and skills.visible and not people.visible, "確認なしで技の画面だけを開く"):
		return
	_check(skills._people.get_selected_metadata() == PERSON and skills._active == OLD_SKILL
		and skills._people.get_item_text(0) != skills._people.get_item_text(1), "正しい人材と割当済みの技が選ばれ、同名者を区別できる")
	await _capture("person-skill-assignment.png")
	var skill_list := skills.find_child("SkillList", true, false) as ItemList
	var first := skill_list.get_item_text(0)
	var second := skill_list.get_item_text(1)
	_check(first == LONG_NAME and second == LONG_NAME and _badges_are_distinct(skill_list),
		"同名の技だけ名前の前に短い区別がある")
	_check(skill_list.get_item_tooltip(0) == NEW_SKILL and skill_list.get_item_tooltip(1) == OLD_SKILL,
		"同じ接頭記号を持つ長い技IDも省略せず案内する")
	_check(skill_list.get_item_text(2) == "Unique strike" and skill_list.get_item_tooltip(2).is_empty()
		and skill_list.get_item_icon(2) == null,
		"固有名の表示と案内は従来のまま")
	_check(skill_list.get_item_metadata(0) == NEW_SKILL and skill_list.get_item_metadata(1) == OLD_SKILL
		and skill_list.get_item_metadata(2) == "unique_skill" and skill_list.is_selected(1),
		"技IDと取り込み順、割り当て済みの選択は変わらない")
	if DisplayServer.get_name() != "headless" and OS.get_environment("VAHREN_SKILL_NARROW") == "1":
		var font := skill_list.get_theme_font("font")
		var font_size := skill_list.get_theme_font_size("font_size")
		var first_width := font.get_string_size(first, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var badge: Texture2D = skill_list.get_item_icon(0)
		var prefix_width := badge.get_width() if badge != null else 0
		_check(root.size.x <= 1366 and prefix_width > 0 and prefix_width < skill_list.size.x and first_width > skill_list.size.x,
			"狭幅では末尾が見切れる長名でも、左の番号が幅内に残る")
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		var badge_origin := Vector2(skills.position) + skill_list.get_global_rect().position
		_check(_has_badge_pixels(frame, badge_origin, skill_list.get_item_rect(0))
			and _has_badge_pixels(frame, badge_origin, skill_list.get_item_rect(1))
			and not _has_badge_pixels(frame, badge_origin, skill_list.get_item_rect(2)),
			"Both duplicate rows show rendered badge pixels at the left; the unique row does not")
	var first_badge := skill_list.get_item_icon(0)
	var second_badge := skill_list.get_item_icon(1)
	skills._reload()
	await process_frame
	await process_frame
	_check(first == skill_list.get_item_text(0) and second == skill_list.get_item_text(1)
		and skill_list.get_item_icon(0) == first_badge and skill_list.get_item_icon(1) == second_badge
		and skill_list.is_selected(1),
		"同じ一覧を組み直しても番号と選択が揺れない")
	if DisplayServer.get_name() != "headless":
		skill_list.select(2)
		skill_list.grab_focus()
		await process_frame
		for down in [true, false]:
			var key := InputEventKey.new()
			key.keycode = KEY_T
			key.physical_keycode = KEY_T
			key.unicode = "t".unicode_at(0) if down else 0
			key.pressed = down
			skills.push_input(key, true)
		await process_frame
		_check(skill_list.is_selected(0) and skills._active == NEW_SKILL, "T key uses native name search and selects the first matching ID")
	var viewport_click := DisplayServer.get_name() != "headless" and OS.get_environment("VAHREN_SKILL_NARROW") != "1"
	if viewport_click:
		skill_list.select(2)
		skill_list.item_selected.emit(2)
		await process_frame
		_check(skill_list.is_selected(2) and skills._active == "unique_skill",
			"Pointer test starts from a different row and ID than the earlier T search")
		var point := Vector2(skills.position) + skill_list.get_global_rect().position 			+ Vector2(14, skill_list.get_item_rect(0).get_center().y)
		for down in [true, false]:
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
			event.pressed = down
			event.position = point
			event.global_position = point
			root.push_input(event, true)
	else:
		skill_list.select(0)
		skill_list.item_selected.emit(0)
	await process_frame
	_check(skills._active == NEW_SKILL and skill_list.is_selected(0), "先頭の行で同じ技IDが選ばれる")
	var rename := skills.find_child("SkillName", true, false) as LineEdit
	rename.text = "Renamed strike"
	rename.text_changed.emit(rename.text)
	_check(skill_list.get_item_text(0) == "Renamed strike" and skill_list.get_item_text(1) == LONG_NAME
		and skill_list.get_item_tooltip(0).is_empty() and skill_list.get_item_tooltip(1).is_empty()
		and skill_list.get_item_icon(0) == null and skill_list.get_item_icon(1) == null
		and skill_list.is_selected(0), "改名で同名が解消されたら両方の番号と案内を外す")
	rename.text = LONG_NAME
	rename.text_changed.emit(rename.text)
	_check(skill_list.get_item_text(0) == LONG_NAME and skill_list.get_item_text(1) == LONG_NAME
		and skill_list.get_item_icon(0) == first_badge and skill_list.get_item_icon(1) == second_badge
		and skill_list.get_item_tooltip(0) == NEW_SKILL and skill_list.get_item_tooltip(1) == OLD_SKILL
		and skill_list.is_selected(0), "改名で同名に戻ると両方を付け直し、同じ技を選んだまま")
	_check(_press(skills, "選んだ人材に割り当てる") and map.doc.data.persons[1].battle_skill == NEW_SKILL
		and map.doc.data.persons[0].id == OTHER_PERSON and not map.doc.data.persons[0].has("battle_skill"),
		"選んだ人材だけに技を割り当てる")
	skills.confirmed.emit()
	await process_frame
	await process_frame
	_check(people.visible and people._draft.id == PERSON and people._draft.battle_skill == NEW_SKILL
		and search.text == "浜の案内役" and list.is_selected(1) and int(troops.value) == changed,
		"同じ人材・検索・選択に戻り、変えた兵数も残る")
	# 窓の中の「元に戻す」で兵数を戻しても、技の画面で割り当てた技は消さない。
	_press(people, "元に戻す")
	_check(int(map.doc.data.persons[1].troops) == saved and map.doc.data.persons[1].battle_skill == NEW_SKILL
		and int(troops.value) == saved, "元に戻すで兵数だけ戻り、割り当てた技は残る")
	var redo := people.find_child("StrategyPersonRedo", true, false) as Button
	redo.pressed.emit()
	_check(int(map.doc.data.persons[1].troops) == changed and map.doc.data.persons[1].battle_skill == NEW_SKILL
		and int(troops.value) == changed, "Redo restores the troop edit without replacing the assigned skill ID")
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


func _has_badge_pixels(frame: Image, origin: Vector2, row: Rect2) -> bool:
	var center := Vector2i(root.get_stretch_transform() * (origin + Vector2(row.position.x, row.get_center().y)))
	var background := Color("#34465a")
	var count := 0
	var region := Rect2i(center + Vector2i(0, -8), Vector2i(26, 16)).intersection(Rect2i(Vector2i.ZERO, frame.get_size()))
	for y in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var pixel := frame.get_pixel(x, y)
			if absf(pixel.r - background.r) < 0.02 and absf(pixel.g - background.g) < 0.02 \
					and absf(pixel.b - background.b) < 0.02:
				count += 1
	return count >= 24


func _badges_are_distinct(list: ItemList) -> bool:
	var first := list.get_item_icon(0)
	var second := list.get_item_icon(1)
	return list.icon_mode == ItemList.ICON_MODE_LEFT and first != null and second != null \
		and first.get_image().get_data() != second.get_image().get_data()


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
