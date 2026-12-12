extends SceneTree
# #1581：今の技の編集画面に、新方式の戦闘の欄（威力の元 str・属性 attr・使う魔力 mp・掛ける状態 add・状態の確率 add_per）。
#   欄を直す → 保存 → 開き直しで同じ値。str の種類の誤りは作品の検査で知らせる。原作式・補助・召喚の技には出さない。

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Authoring := preload("res://scripts/strategy/scenario_authoring.gd")
const UnitStats := preload("res://scripts/unit_stats.gd")

var ok := 0
var ng := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	# 旧方式の作品では今までの画面のまま（欄を出さない）
	var old_editor := Editor.new()
	old_editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(old_editor)
	if _press(old_editor, "技を作る…"):
		var old_window: Window = old_editor.get_child(old_editor.get_child_count() - 1)
		_check(_press(old_window, "槍突きを追加") and old_window.find_child("SkillVtStrType", true, false) == null,
			"旧方式の作品では新方式の欄を出さない")
	else:
		_check(false, "旧方式の作品で技の制作画面を開く")
	old_editor.queue_free()
	await process_frame
	var editor := Editor.new()
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	data["combat"] = "vt"
	editor.initial_data = data
	root.add_child(editor)
	if not _press(editor, "技を作る…"):
		_check(false, "技の制作画面を開く")
		_finish()
		return
	var window: Window = editor.get_child(editor.get_child_count() - 1)
	var skill_editor: Node = _skill_editor(window)
	_check(_press(window, "槍突きを追加"), "槍突きを追加する")
	var skills: Dictionary = editor.doc.data.battle_skills
	var id: String = skills.keys()[0]
	var skill: Dictionary = skills[id]
	# 欄が出ていて、初めは何も書かない
	var kind := window.find_child("SkillVtStrType", true, false) as OptionButton
	var pct := window.find_child("SkillVtStrPct", true, false) as SpinBox
	var attr := window.find_child("SkillVtAttr", true, false) as OptionButton
	var mp := window.find_child("SkillVtMp", true, false) as SpinBox
	var add := window.find_child("SkillVtAdd", true, false) as LineEdit
	var per := window.find_child("SkillVtAddPer", true, false) as SpinBox
	_check(kind != null and pct != null and attr != null and mp != null and add != null and per != null, "新方式の欄が5つ出る")
	if kind == null or pct == null or attr == null or mp == null or add == null or per == null:
		_finish()
		return
	_check(kind.selected == 0 and not pct.editable and per.value == 100.0, "初めは「指定なし」で%は直せず、確率は100")
	_check(not skill.has("str") and not skill.has("attr") and not skill.has("mp") and not skill.has("add") and not skill.has("add_per"),
		"直す前は技に欄を書かない")
	# 直す
	_select(kind, "magic")
	pct.value = 150
	_check(pct.editable and skill.get("str") == {"type": "magic", "pct": 150.0}, "威力の元を魔力の150%にする")
	var fire := _select(attr, "fire")
	_check(fire and skill.get("attr") == "fire", "属性を一覧から選ぶ")
	mp.value = 12
	_check(skill.get("mp") == 12, "使う魔力を12にする")
	add.text = "毒、麻痺,毒"
	add.text_changed.emit(add.text)
	_check(skill.get("add") == ["毒", "麻痺"], "掛ける状態を区切って並べる（同じ名前は1つ）")
	per.value = 40
	_check(skill.get("add_per") == 40, "状態の確率を40%にする")
	_check(Authoring.validate(editor.doc.data).is_empty(), "直した作品は検査を通る")
	# 保存して開き直す
	var file := "user://vt-skill-fields-%d.json" % Time.get_ticks_usec()
	var reopened := Editor.Document.new()
	_check(editor.doc.save(file) == OK and reopened.open(file) == OK, "保存して開き直す")
	var back: Dictionary = reopened.data.battle_skills.get(id, {})
	_check(UnitStats.parse_str(back.get("str")) == {"type": 1, "pct": 150.0}, "開き直しても威力の元が同じ")
	_check(back.get("attr") == "fire" and int(back.get("mp", 0)) == 12 and back.get("add") == ["毒", "麻痺"]
		and int(back.get("add_per", 0)) == 40, "開き直しても属性・魔力・状態・確率が同じ")
	DirAccess.remove_absolute(file)
	# 開き直した値が画面に出る
	skill_editor.scenario = reopened.data
	skill_editor.call("_show_skill", id)
	kind = window.find_child("SkillVtStrType", true, false) as OptionButton
	attr = window.find_child("SkillVtAttr", true, false) as OptionButton
	add = window.find_child("SkillVtAdd", true, false) as LineEdit
	_check(kind.get_item_metadata(kind.selected) == "magic" and attr.get_item_metadata(attr.selected) == "fire"
		and add.text == "毒、麻痺", "開き直した値が画面に出る")
	# 戻す：指定なし・0・空・100 で欄が消える
	skill = reopened.data.battle_skills[id]
	_select(kind, "")
	attr.select(0)
	attr.item_selected.emit(0)
	(window.find_child("SkillVtMp", true, false) as SpinBox).value = 0
	add.text = ""
	add.text_changed.emit("")
	(window.find_child("SkillVtAddPer", true, false) as SpinBox).value = 100
	_check(not skill.has("str") and not skill.has("attr") and not skill.has("mp") and not skill.has("add") and not skill.has("add_per"),
		"既定に戻すと欄を消す")
	# 文字の書き方 "attack*80" と表示名の属性も読める
	skill["str"] = "attack*80"
	skill["attr"] = "火"
	skill_editor.call("_show_skill", id)
	kind = window.find_child("SkillVtStrType", true, false) as OptionButton
	pct = window.find_child("SkillVtStrPct", true, false) as SpinBox
	attr = window.find_child("SkillVtAttr", true, false) as OptionButton
	_check(kind.get_item_metadata(kind.selected) == "attack" and pct.value == 80.0, "文字の書き方の威力の元を読む")
	_check(attr.get_item_metadata(attr.selected) == "fire", "表示名で書いた属性を一覧の項目として選ぶ")
	attr.item_selected.emit(attr.selected)
	_check(skill.get("attr") == "火", "同じ属性を選び直しても作者の書き方を残す")
	# 作品の検査
	skill["str"] = {"type": "punch", "pct": 100}
	var problem := Authoring.validate(reopened.data)
	_check(problem.contains("威力の元"), "威力の元の種類の誤りを作品の検査で知らせる：" + problem)
	skill["str"] = "magic*abc"
	_check(Authoring.validate(reopened.data).contains("威力の元"), "%の誤りも知らせる")
	skill["str"] = {"type": "fixed", "pct": 30}
	skill["add_per"] = 140
	_check(Authoring.validate(reopened.data).contains("状態の確率"), "確率が100を超えると知らせる")
	skill["add_per"] = 50
	skill["mp"] = -3
	_check(Authoring.validate(reopened.data).contains("使う魔力"), "−1 より小さい魔力を知らせる")
	skill["mp"] = -1
	_check(Authoring.validate(reopened.data).is_empty(), "原作の −1（魔力なしでも撃てる）は通る")
	# 旧方式に戻しても、欄が書いてある技では出す（書いた値が見えなくならないように）
	reopened.data.erase("combat")
	skill_editor.call("_show_skill", id)
	_check(window.find_child("SkillVtStrType", true, false) != null, "旧方式でも欄を書いた技には出す")
	reopened.data["combat"] = "vt"
	# 補助・召喚・原作式の技には出さない、回復には出す
	_check(_press(window, "補助を追加"), "補助を追加する")
	_check(window.find_child("SkillVtStrType", true, false) == null, "補助の技には威力の元を出さない")
	_check(_press(window, "回復を追加"), "回復を追加する")
	_check(window.find_child("SkillVtStrType", true, false) != null, "回復の技には威力の元を出す")
	editor.queue_free()
	_finish()


func _skill_editor(window: Window) -> Node:
	if window.has_method("_show_skill"):
		return window
	for node in window.find_children("*", "", true, false):
		if node.has_method("_show_skill"):
			return node
	return null


func _select(options: OptionButton, value: String) -> bool:
	for index in options.item_count:
		if options.get_item_metadata(index) == value:
			options.select(index)
			options.item_selected.emit(index)
			return true
	return false


func _press(parent: Node, title: String) -> bool:
	for node in parent.find_children("*", "Button", true, false):
		if node.text == title:
			node.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(parent, title)


func _check(result: bool, title: String) -> void:
	if result:
		ok += 1
	else:
		ng += 1
		print("NG: " + title)


func _finish() -> void:
	print("editor_vt_skill_fields: %d passed, %d failed" % [ok, ng])
	quit(int(ng != 0))
