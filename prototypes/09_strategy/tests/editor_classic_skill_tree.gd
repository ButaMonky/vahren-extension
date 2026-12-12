# #1497 原作式の技 段階7：専用の編集画面（部品の木・選んだ部品の欄・再生と「Lua で書くと」）。
# 自作の見本（check_classic_skill.gd の bolt・slash_kit）だけを使う。
# 使い方：xvfb-run -a godot --path . --script res://tests/editor_classic_skill_tree.gd
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const Classic := preload("res://scripts/classic_skill.gd")
const Authoring := preload("res://scripts/strategy/scenario_authoring.gd")
const Check := preload("res://tests/check_classic_skill.gd")

var ok := 0
var ng := 0
var window: Window
var editor: Node
var edits := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	if not data.has("battle_skills"):
		data["battle_skills"] = {}
	data.battle_skills["bolt"] = Check.bolt()
	data.battle_skills["slash_kit"] = Check.slash_kit()
	editor = Editor.new()
	editor.initial_data = data
	root.add_child(editor)
	await process_frame
	if not _check(_press(editor, "技を作る…"), "技の制作画面を開ける"):
		_finish()
		return
	window = editor.get_child(editor.get_child_count() - 1)
	window.edited.connect(func(): edits += 1)
	window._show_skill("bolt")
	await process_frame
	var skills: Dictionary = editor.doc.data.battle_skills
	var classic := window.find_child("ClassicSkillEditor", true, false)
	_check(classic != null and window.find_child("ClassicSkillSide", true, false) != null, "3つの列の部品が出る")
	_check(skills.bolt == Check.bolt(), "開いただけでは技が変わらない")
	await _tree_and_lua(classic, skills)
	await _fields(classic, skills)
	await _parts(classic, skills)
	classic = window.find_child("ClassicSkillEditor", true, false)
	await _playback(classic, skills)
	await _add_menu(skills)
	_roundtrip()
	_finish()


func _finish() -> void:
	print("editor_classic_skill_tree: %d passed, %d failed" % [ok, ng])
	quit(1 if ng > 0 else 0)


func _tree_and_lua(classic: Node, _skills: Dictionary) -> void:
	var tree := classic.tree as Tree
	var top := tree.get_root().get_first_child()
	_check(top != null and top.get_text(0).begins_with("［入口］shot") and top.get_metadata(0) == "shot", "木の一番上は入口の部品")
	var spark := top.get_first_child() if top != null else null
	_check(spark != null and spark.get_metadata(0) == "spark" and spark.get_text(0).contains("当たったら"), "入口の下に、当たったら出す部品")
	var other := spark.get_first_child() if spark != null else null
	_check(other != null and other.get_text(0).contains("slash_kit#cut") and other.get_text(0).contains("別の技"),
		"別の技の部品も木に出る：%s" % (other.get_text(0) if other != null else ""))
	var lua := (window.find_child("ClassicLuaText", true, false) as TextEdit).text
	_check(lua.contains("local p_shot = shot{ func = \"missile\", attr = \"thunder\", str = {type = \"attack\", pct = 100}"),
		"Lua の部品は shot{...}：%s" % lua)
	_check(lua.contains("p_shot:next{ p_spark }") and lua.contains("p_spark:next{ skill_part(\"slash_kit#cut\") }"),
		"つなぎは 部品:next{...}、別の技は skill_part")
	_check(lua.contains("fire(p_shot)") and lua.contains("-- 矢をまっすぐ飛ばす"), "入口を撃つ行と説明の行")
	_check(lua == Classic.lua_text(Check.bolt(), "bolt"), "画面の Lua は classic_skill.gd の lua_text と同じ")
	# 木で選ぶ
	spark.select(0)
	await process_frame
	_check(classic.selected == "spark" and (window.find_child("ClassicPartName", true, false) as LineEdit).text == "spark",
		"木で選んだ部品の欄が出る")


func _fields(classic: Node, skills: Dictionary) -> void:
	var spark: Dictionary = skills.bolt.parts.spark
	var speed := window.find_child("ClassicField_speed", true, false) as LineEdit
	_check(speed != null and speed.text == "0", "数の欄に今の値")
	var before := edits
	speed.text = "15"
	speed.text_changed.emit(speed.text)
	_check(spark.speed == 15 and edits > before, "数を直すと技に入り、作品の変更として知らせる")
	_check((window.find_child("ClassicLuaText", true, false) as TextEdit).text.contains("speed = 15"), "Lua の表示も直る")
	speed.text = "速い"
	speed.text_changed.emit(speed.text)
	_check(spark.speed == 15 and speed.modulate != Color.WHITE, "読めない数は入れず、欄を赤くする")
	speed.text = ""
	speed.text_changed.emit(speed.text)
	_check(not spark.has("speed"), "空にすると欄を消す")
	var onehit := window.find_child("ClassicField_onehit", true, false) as CheckBox
	onehit.button_pressed = true
	_check(spark.get("onehit") == true, "真偽の欄を入れる")
	onehit.button_pressed = false
	_check(not spark.has("onehit"), "真偽の欄を外すと消す")
	var power := window.find_child("ClassicField_str", true, false)
	var kind := power.get_node("Type") as OptionButton
	kind.select(Classic.STR_TYPES.find("attack") + 1)
	kind.item_selected.emit(kind.selected)
	(power.get_node("Pct") as SpinBox).value = 70
	_check(spark.str == {"type": "attack", "pct": 70}, "威力の元の種類と%%：%s" % [spark.get("str")])
	var func_choice := window.find_child("ClassicField_func", true, false) as OptionButton
	func_choice.select(Classic.FUNCS.find("sword") + 1)
	func_choice.item_selected.emit(func_choice.selected)
	_check(spark.func == "sword", "働きを選べる")
	func_choice.select(Classic.FUNCS.find("missile") + 1)
	func_choice.item_selected.emit(func_choice.selected)
	var hard := window.find_child("ClassicField_hard", true, false) as LineEdit
	hard.text = "true"
	hard.text_changed.emit(hard.text)
	_check(spark.hard == true, "数・真偽・文字の欄は true を真偽で入れる")
	hard.text = "3"
	hard.text_changed.emit(hard.text)
	_check(spark.hard == 3, "数・真偽・文字の欄は数も入れる")
	var next := window.find_child("ClassicField_next", true, false) as LineEdit
	_check(next.text == "slash_kit#cut", "部品を指す欄に今の参照")
	next.text = "nothing"
	next.text_changed.emit(next.text)
	var problem := window.find_child("ClassicSkillProblem", true, false) as Label
	_check(problem.text.contains("nothing") and not Skill.valid(skills.bolt) or problem.text.contains("ありません"),
		"指した先が無いと知らせる：%s" % problem.text)
	next.text = "slash_kit#cut、shot"
	next.text_changed.emit(next.text)
	_check(spark.next == ["slash_kit#cut", "shot"] and problem.text.contains("誤りはありません"), "、で並べて書ける（輪も通る）")
	var image := window.find_child("ClassicField_image", true, false) as LineEdit
	image.text = "a\"b"
	image.text_changed.emit(image.text)
	_check((window.find_child("ClassicLuaText", true, false) as TextEdit).text.contains("image = \"a\\\"b\""), "Lua の文字は \" を逃がす")
	image.text = ""
	image.text_changed.emit(image.text)
	var later := window.find_child("ClassicGroup_大きな機能", true, false) as FoldableContainer
	_check(later != null and later.title.contains("保存だけ") and later.folded, "後の段階の欄は「保存だけ」と出し、畳んでおく")
	spark["mystery"] = 5
	classic.select_part("spark")
	classic._after_edit()
	await process_frame
	var unknown := window.find_child("ClassicUnknownFields", true, false) as Label
	_check(unknown != null and unknown.text.contains("mystery") and spark.mystery == 5, "表に無い欄は残して知らせる")
	_check((window.find_child("ClassicLuaText", true, false) as TextEdit).text.contains("mystery = 5"), "表に無い欄も Lua に出す")
	spark.erase("mystery")
	spark.next = ["slash_kit#cut"]
	classic.select_part("spark")


func _parts(classic: Node, skills: Dictionary) -> void:
	var bolt: Dictionary = skills.bolt
	var added: String = classic.add_part()
	_check(bolt.parts.has(added) and classic.selected == added, "部品を足すと選ばれる")
	var away := _find_item(classic.tree, "入口から届かない部品")
	_check(away != null and away.get_first_child() != null and away.get_first_child().get_metadata(0) == added, "つないでいない部品は別にまとめる")
	bolt.parts.shot.next = ["spark", added]
	classic.select_part("shot")
	classic._after_edit()
	_check(_find_item(classic.tree, "入口から届かない部品") == null, "つなぐと入口の下に入る")
	_check(classic.rename_part("spark", "zap") and bolt.parts.has("zap") and not bolt.parts.has("spark")
		and bolt.parts.shot.next == ["zap", added], "名前を変えると指していた所も直る")
	_check(not classic.rename_part("zap", "shot") and not classic.rename_part("zap", "名前") and bolt.parts.has("zap"),
		"重なる名前・使えない字の名前にはしない")
	_check((window.find_child("ClassicLuaText", true, false) as TextEdit).text.contains("p_shot:next{ p_zap, p_%s }" % added), "Lua も新しい名前")
	# 別の技の部品の名前を変えると、それを指す技も直る
	window._show_skill("slash_kit")
	await process_frame
	var kit := window.find_child("ClassicSkillEditor", true, false)
	_check(kit.rename_part("cut", "chop") and bolt.parts.zap.next == ["slash_kit#chop"] and skills.slash_kit.entry == "chop",
		"別の技から指された部品も直る（入口も）")
	_check(not kit.delete_part("chop") and skills.slash_kit.parts.has("chop"), "入口の部品は消せない")
	window._show_skill("bolt")
	await process_frame
	classic = window.find_child("ClassicSkillEditor", true, false)
	_check(classic.delete_part(added) and not bolt.parts.has(added) and bolt.parts.shot.next == ["zap"], "部品を消すと指していた所から外す")
	classic.make_entry("zap")
	_check(bolt.entry == "zap", "入口を変えられる")
	classic.make_entry("shot")
	_check(Skill.valid(bolt) and Classic.reference_problem(bolt, skills).is_empty(), "直した後も技は正しい")
	_check(Authoring.validate(editor.doc.data).is_empty() or not Authoring.validate(editor.doc.data).contains("原作式"),
		"作品の確認でも原作式の技の誤りが出ない：%s" % Authoring.validate(editor.doc.data))


func _playback(classic: Node, skills: Dictionary) -> void:
	var view: Control = window.find_child("ClassicPlayback", true, false)
	var play := window.find_child("ClassicPlay", true, false) as Button
	play.pressed.emit()
	await process_frame
	var record: RefCounted = view.current()
	_check(record != null and record.problem.is_empty() and record.frames.size() == 150, "再生で5秒ぶんを記録する")
	var seen := false
	if record != null:
		for shots: PackedFloat32Array in record.frames:
			seen = seen or not shots.is_empty()
	_check(seen and record.hits[-1] > 0, "弾が飛んで的に当たる（当たり %d 回）" % (record.hits[-1] if record != null else -1))
	_check(play.text == "止める", "再生中は「止める」")
	await create_timer(0.3).timeout
	_check(view.frame > 0, "時間とともに進む（%d 刻み）" % view.frame)
	var seek := window.find_child("ClassicSeek", true, false) as HSlider
	seek.value = 40
	_check(view.frame == 40 and (window.find_child("ClassicPlaybackInfo", true, false) as Label).text.contains("1.37 秒"), "刻みを選んで見られる")
	var speed := LineEdit.new()
	classic.select_part("shot")
	speed = window.find_child("ClassicField_speed", true, false) as LineEdit
	speed.text = "20"
	speed.text_changed.emit(speed.text)
	_check(view.current() == null and play.text == "再生", "直すと記録を捨てて止まる")
	skills.bolt.parts.zap.next = ["nothing"]
	play.pressed.emit()
	_check((window.find_child("ClassicPlaybackInfo", true, false) as Label).text.contains("再生できません"), "誤りのある技は再生できないと出す")
	skills.bolt.parts.zap.next = ["slash_kit#chop"]
	classic._after_edit()
	speed.text = "12"
	speed.text_changed.emit(speed.text)


func _add_menu(skills: Dictionary) -> void:
	var before := skills.size()
	var button := window.find_child("SkillAddClassic", true, false) as Button
	_check(button != null, "技の追加に原作式の技がある")
	if button == null:
		return
	button.pressed.emit()
	await process_frame
	_check(skills.size() == before + 1 and skills.has("classic_1"), "原作式の技を足せる")
	var made: Dictionary = skills.get("classic_1", {})
	_check(Skill.valid(made) and Classic.reference_problem(made, skills).is_empty(), "足した技はそのまま正しい")
	_check(window.find_child("ClassicSkillEditor", true, false) != null, "足した技の専用の画面が開く")


func _roundtrip() -> void:
	var file := "user://classic-skill-tree-%d.json" % Time.get_ticks_usec()
	var reopened := Editor.Document.new()
	_check(editor.doc.save(file) == OK and reopened.open(file) == OK, "作品を保存して開き直せる")
	var back: Dictionary = reopened.data.battle_skills.get("bolt", {})
	var now: Variant = JSON.parse_string(JSON.stringify(editor.doc.data.battle_skills.bolt))
	_check(JSON.stringify(back, "", true) == JSON.stringify(now, "", true), "直した部品がそのまま保存される")
	_check(back.parts.zap.get("speed") == null and back.parts.shot.get("speed") == 12.0, "欄の値が残る")


func _find_item(tree: Tree, text: String) -> TreeItem:
	var item := tree.get_root().get_first_child()
	while item != null:
		if item.get_text(0) == text:
			return item
		item = item.get_next()
	return null


func _press(parent: Node, title: String) -> bool:
	for node in parent.find_children("*", "Button", true, false):
		if node.text == title:
			node.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(parent, title)


func _check(result: bool, title: String) -> bool:
	if result:
		ok += 1
	else:
		ng += 1
		print("  失敗：", title)
	return result
