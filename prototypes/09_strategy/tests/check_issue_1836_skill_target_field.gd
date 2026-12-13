# #1836：技の編集画面の「対象の選び方」（範囲の技・回復の技の target）の欄を、画面なしで確かめる。
#   - 欄の読み分け（今までどおり／指定する／詳細）。
#   - 欄を変えると target に書き、既定と同じ値は書かない。「今までどおり」に戻すと target を消す。
#   - 作品を保存して開き直すと同じ値に戻り、欄にも同じ値が出る。消した技は開き直しても target が無い。
#   - 欄で表せない手書きの target（扇など）は「詳細」と出し、選び直すまで書き換えない。
# 使い方：godot --headless --audio-driver Dummy --path . --script res://tests/check_issue_1836_skill_target_field.gd
extends SceneTree

const Field := preload("res://scripts/strategy/combat_skill_target_field.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Skill := preload("res://scripts/combat_skill.gd")

var passed := 0
var failed := 0
var effects := {}
var changes := 0


func check(label: String, condition: bool) -> bool:
	if condition:
		passed += 1
	else:
		failed += 1
		print("NG ", label)
	return condition


func _initialize() -> void:
	await process_frame
	effects = Loader.load_all().effects
	_check_classify()
	_check_area_field()
	_check_heal_field()
	_check_detail()
	_check_roundtrip()
	await process_frame
	print("技の対象の選び方の欄（#1836）　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _burst(target: Variant = null) -> Dictionary:
	var skill := Skill.area_burst("火球")
	if target != null:
		skill["target"] = target
	return skill


func _heal(target: Variant = null) -> Dictionary:
	var skill := Skill.ally_heal("手当て")
	if target != null:
		skill["target"] = target
	return skill


func _persons() -> Array:
	return [{"id": "king", "name": "王"}, {"id": "knight", "name": "騎士"}]


# 欄を作り、名前で部品を引ける表を返す。
func _build(skill: Dictionary) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	root.add_child(grid)
	Field.add_to(grid, skill, _persons(), effects, func(): changes += 1)
	return grid


func _part(grid: Node, name: String) -> Node:
	return grid.find_child(name, true, false)


func _choose(options: OptionButton, meta: Variant) -> void:
	for i in options.item_count:
		if options.get_item_metadata(i) == meta or (meta is int and options.get_item_id(i) == meta):
			options.select(i)
			options.item_selected.emit(i)
			return


func _meta(options: OptionButton) -> Variant:
	return options.get_item_metadata(options.selected) if options.selected >= 0 else null


func _check_classify() -> void:
	check("target の無い技は「今までどおり」", Field.classify(_burst()) == Field.UNSET and Field.classify(_heal()) == Field.UNSET)
	var set_cases := [_burst({}), _burst({"base": "mark", "base_mark": "石碑", "radius": 1.0}),
		_burst({"pick": "nearest", "count": 2, "roles": ["leader"]}), _burst({"shape": "all", "hp_below": 40}),
		_heal({"pick": "hurt"}), _heal({"base": "person", "base_person": "king", "shape": "all"}),
		_heal({"include_self": false, "hp_below": 50, "roles": ["troop"]})]
	check("欄で表せる target は「指定する」", set_cases.all(func(skill: Dictionary) -> bool: return Field.classify(skill) == Field.SET))
	var detail_cases := [_burst({"shape": "fan", "angle": 90}), _burst({"unit_types": ["soldier"]}),
		_burst({"include_self": true}), _heal({"roles": ["building"]}), _heal({"pick": "lua", "pick_lua": "return {}"}),
		_heal({"with_status": "poison"}), _burst("円"), _heal({"base": "impact"})]
	check("欄で表せない target は「詳細」", detail_cases.all(func(skill: Dictionary) -> bool: return Field.classify(skill) == Field.DETAIL))


func _check_area_field() -> void:
	var skill := _burst()
	var grid := _build(skill)
	var mode := _part(grid, "SkillTargetMode") as OptionButton
	var base := _part(grid, "SkillTargetBase") as OptionButton
	var pick := _part(grid, "SkillTargetPick") as OptionButton
	var count := _part(grid, "SkillTargetCount") as SpinBox
	var radius := _part(grid, "SkillTargetRadius") as SpinBox
	var mark := _part(grid, "SkillTargetBaseMark") as LineEdit
	var building := _part(grid, "SkillTargetRole_building") as CheckBox
	var leader := _part(grid, "SkillTargetRole_leader") as CheckBox
	if not check("範囲の技に対象の欄がそろう", mode != null and base != null and pick != null and count != null
			and radius != null and mark != null and building != null and leader != null):
		return
	check("範囲の技は自分の欄を出さない（include_self は書けない）", _part(grid, "SkillTargetSelf") == null)
	check("最初は「今までどおり」で、細かい欄は隠れている", mode.selected == Field.UNSET and not base.visible and not pick.visible)
	changes = 0
	_choose(mode, Field.SET)
	check("「指定する」で空の target（既定）を書き、欄が出る", skill.get("target") == {} and base.visible and changes == 1)
	check("基準の既定は着弾した地点、役割は3つとも選ばれている",
		_meta(base) == "impact" and building.button_pressed and leader.button_pressed)
	_choose(pick, "nearest")
	check("選び方を変えると人数の欄が出る", skill.target == {"pick": "nearest"} and count.visible)
	count.value = 2
	radius.value = 1.5
	building.button_pressed = false
	check("人数・半径・役割を書く：%s" % [skill.target],
		skill.target == {"pick": "nearest", "count": 2, "radius": 1.5, "roles": ["leader", "troop"]})
	building.button_pressed = true
	count.value = 1
	radius.value = 0.0
	check("既定に戻した値は書かない：%s" % [skill.target], skill.target == {"pick": "nearest"})
	_choose(base, "mark")
	check("基準を目印にすると名前の欄が出る", mark.visible and skill.target.get("base") == "mark" and skill.target.has("base_mark"))
	var problem := _part(grid, "SkillTargetProblem") as Label
	check("目印の名前が空なら誤りを出す", not problem.text.is_empty())
	mark.text = "石碑"
	mark.text_changed.emit(mark.text)
	check("目印の名前を書くと正しい技になる", skill.target.base_mark == "石碑" and problem.text.is_empty() and Skill.valid(skill, effects))
	_choose(base, "impact")
	check("基準を既定に戻すと base と base_mark を消す", not skill.target.has("base") and not skill.target.has("base_mark"))
	_choose(pick, "all")
	check("選び方を全員に戻すと pick と count を消す", skill.target == {})
	_choose(mode, Field.UNSET)
	check("「今までどおり」に戻すと target を消す", not skill.has("target") and not base.visible)
	grid.queue_free()


func _check_heal_field() -> void:
	var skill := _heal()
	var grid := _build(skill)
	var mode := _part(grid, "SkillTargetMode") as OptionButton
	var base := _part(grid, "SkillTargetBase") as OptionButton
	var person := _part(grid, "SkillTargetBasePerson") as OptionButton
	var shape := _part(grid, "SkillTargetShape") as OptionButton
	var radius := _part(grid, "SkillTargetRadius") as SpinBox
	var self_check := _part(grid, "SkillTargetSelf") as CheckBox
	var hp_below := _part(grid, "SkillTargetHpBelow") as SpinBox
	if not check("回復の技に対象の欄がそろう", mode != null and base != null and person != null and shape != null
			and self_check != null and hp_below != null):
		return
	check("回復の技は基準に着弾した地点を出さず、役割に建物を出さない",
		Field._meta_index(base, "impact") < 0 and _part(grid, "SkillTargetRole_building") == null)
	_choose(mode, Field.SET)
	check("回復の基準の既定は使う人", _meta(base) == "self" and self_check.button_pressed)
	_choose(base, "person")
	check("基準を人材にすると最初の人材を書く", skill.target == {"base": "person", "base_person": "king"} and person.visible)
	_choose(person, "knight")
	_choose(shape, "all")
	self_check.button_pressed = false
	hp_below.value = 50
	check("人材・形・自分・体力の割合を書く：%s" % [skill.target], skill.target == {"base": "person", "base_person": "knight",
		"shape": "all", "include_self": false, "hp_below": 50.0} and not radius.visible and Skill.valid(skill, effects))
	self_check.button_pressed = true
	check("自分を選び直すと include_self を消す", not skill.target.has("include_self"))
	grid.queue_free()


func _check_detail() -> void:
	var target := {"shape": "fan", "angle": 90.0, "pick": "nearest", "count": 1}
	var skill := _burst(target.duplicate(true))
	var grid := _build(skill)
	var mode := _part(grid, "SkillTargetMode") as OptionButton
	check("手書きの扇は「詳細」と出し、欄を隠す", mode.selected == Field.DETAIL and mode.is_item_disabled(Field.DETAIL)
		and not (_part(grid, "SkillTargetBase") as Control).visible)
	var radius := _part(grid, "SkillTargetRadius") as SpinBox
	radius.value = 3.0
	check("「詳細」の間は欄の信号で書き換えない", skill.target == target)
	_choose(mode, Field.UNSET)
	check("「詳細」から「今までどおり」を選ぶと target を消す", not skill.has("target"))
	grid.queue_free()


# 作品に技を入れて保存し、開き直して同じ値に戻ることを確かめる。
func _check_roundtrip() -> void:
	var doc := Document.new()
	doc.begin_trial_edit(Loader.load_json("res://data/strategy/city_workshop.json"), {})
	var area := _burst()
	var heal := _heal()
	var cleared := _burst({"pick": "random", "count": 3})
	var area_grid := _build(area)
	_choose(_part(area_grid, "SkillTargetMode") as OptionButton, Field.SET)
	_choose(_part(area_grid, "SkillTargetPick") as OptionButton, "hp_low")
	(_part(area_grid, "SkillTargetCount") as SpinBox).value = 3
	(_part(area_grid, "SkillTargetRole_troop") as CheckBox).button_pressed = false
	var heal_grid := _build(heal)
	_choose(_part(heal_grid, "SkillTargetMode") as OptionButton, Field.SET)
	_choose(_part(heal_grid, "SkillTargetPick") as OptionButton, "hurt")
	(_part(heal_grid, "SkillTargetRadius") as SpinBox).value = 5.5
	(_part(heal_grid, "SkillTargetSelf") as CheckBox).button_pressed = false
	var cleared_grid := _build(cleared)
	_choose(_part(cleared_grid, "SkillTargetMode") as OptionButton, Field.UNSET)
	var expected_area := {"pick": "hp_low", "count": 3, "roles": ["leader", "building"]}
	var expected_heal := {"pick": "hurt", "radius": 5.5, "include_self": false}
	check("保存の前の target：%s／%s" % [area.get("target"), heal.get("target")],
		area.get("target") == expected_area and heal.get("target") == expected_heal and not cleared.has("target"))
	var skills: Dictionary = doc.data.get("battle_skills", {})
	skills["t1836_area"] = area
	skills["t1836_heal"] = heal
	skills["t1836_cleared"] = cleared
	skills["t1836_plain"] = _heal()
	doc.data["battle_skills"] = skills
	var path := "user://issue-1836-%d.json" % Time.get_ticks_usec()
	var saved := doc.save(path)
	if not check("技の対象を入れた作品を保存できる（%s）" % doc.problem, saved == OK):
		return
	var restored := Document.new()
	var opened := restored.open(path)
	DirAccess.remove_absolute(path)
	if not check("保存した作品を開き直せる（%s）" % restored.problem, opened == OK):
		return
	var back: Dictionary = restored.data.battle_skills
	check("開き直すと範囲の技の target が同じ：%s" % [back.t1836_area.get("target")], _same(back.t1836_area.get("target"), expected_area))
	check("開き直すと回復の技の target が同じ：%s" % [back.t1836_heal.get("target")], _same(back.t1836_heal.get("target"), expected_heal))
	check("消した技と書かなかった技には target が無い", not back.t1836_cleared.has("target") and not back.t1836_plain.has("target"))
	var again := _build(back.t1836_area)
	check("開き直した技の欄に同じ値が出る",
		(_part(again, "SkillTargetMode") as OptionButton).selected == Field.SET
		and _meta(_part(again, "SkillTargetPick") as OptionButton) == "hp_low"
		and int((_part(again, "SkillTargetCount") as SpinBox).value) == 3
		and not (_part(again, "SkillTargetRole_troop") as CheckBox).button_pressed
		and (_part(again, "SkillTargetRole_building") as CheckBox).button_pressed)
	var heal_again := _build(back.t1836_heal)
	check("開き直した回復の欄に同じ値が出る",
		_meta(_part(heal_again, "SkillTargetPick") as OptionButton) == "hurt"
		and is_equal_approx((_part(heal_again, "SkillTargetRadius") as SpinBox).value, 5.5)
		and not (_part(heal_again, "SkillTargetSelf") as CheckBox).button_pressed)
	var plain_again := _build(back.t1836_plain)
	check("target の無い技は開き直しても「今までどおり」",
		(_part(plain_again, "SkillTargetMode") as OptionButton).selected == Field.UNSET)
	for grid: Node in [area_grid, heal_grid, cleared_grid, again, heal_again, plain_again]:
		grid.queue_free()


# JSON を通ると整数が小数になるので、数は値で比べる。
func _same(a: Variant, b: Variant) -> bool:
	if (a is int or a is float) and (b is int or b is float):
		return is_equal_approx(float(a), float(b))
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size():
			return false
		for key: Variant in a:
			if not b.has(key) or not _same(a[key], b[key]):
				return false
		return true
	if a is Array and b is Array:
		if a.size() != b.size():
			return false
		for i in a.size():
			if not _same(a[i], b[i]):
				return false
		return true
	return a == b
