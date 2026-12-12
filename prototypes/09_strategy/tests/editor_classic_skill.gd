# #1492 原作式の技 段階1（#1497 で専用の画面に）：技の制作画面で原作式の技を開いても、欄を書き足して壊さない。保存し直しても同じ。
# 使い方：godot --headless --path . --script res://tests/editor_classic_skill.gd
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const Check := preload("res://tests/check_classic_skill.gd")

var ok := 0
var ng := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	if not data.has("battle_skills"):
		data["battle_skills"] = {}
	data.battle_skills["bolt"] = Check.bolt()
	data.battle_skills["slash_kit"] = Check.slash_kit()
	var editor := Editor.new()
	editor.initial_data = data
	root.add_child(editor)
	await process_frame
	var opened := _press(editor, "技を作る…")
	_check(opened, "技の制作画面を開ける")
	if opened:
		var window: Window = editor.get_child(editor.get_child_count() - 1)
		window._show_skill("bolt")
		await process_frame
		_check(window.find_child("ClassicSkillEditor", true, false) != null, "原作式の技の専用の欄を出す（#1497）")
		_check(window.find_child("SkillReach", true, false) == null, "今の種類の欄は出さない")
		var skill: Dictionary = editor.doc.data.battle_skills.bolt
		_check(skill == Check.bolt() and Skill.valid(skill), "開いただけでは技が変わらない")
		var field := window.find_child("SkillName", true, false) as LineEdit
		field.text = "直した雷の矢"
		field.text_changed.emit(field.text)
		_check(skill.name == "直した雷の矢" and Skill.valid(skill), "名前は直せて、技は壊れない")
		var file := "user://classic-skill-roundtrip-%d.json" % Time.get_ticks_usec()
		var reopened := Editor.Document.new()
		_check(editor.doc.save(file) == OK and reopened.open(file) == OK, "作品を保存して開き直せる")
		var back: Dictionary = reopened.data.battle_skills.get("bolt", {})
		# JSON に書くと整数は小数として読み戻るので、同じ書き方で比べる。
		var expected: Variant = JSON.parse_string(JSON.stringify(Check.bolt().parts))
		_check(JSON.stringify(back.get("parts"), "", true) == JSON.stringify(expected, "", true)
			and back.get("name") == "直した雷の矢", "部品の木がそのまま残る：%s" % JSON.stringify(back.get("parts"), "", true))
	print("editor_classic_skill: %d passed, %d failed" % [ok, ng])
	quit(1 if ng > 0 else 0)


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
		print("  失敗：", title)
