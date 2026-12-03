# 技エディターの使いやすさ（#495）：一覧・追加の窓・複製・削除の確認・再生位置の表示。
extends SceneTree

const SkillEditor := preload("res://scripts/strategy/combat_skill_editor.gd")
const DataLoader := preload("res://scripts/data_loader.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var scenario := {"persons": [{"id": "isa", "name": "イサ"}, {"id": "rui", "name": "ルイ"}]}
	var editor := SkillEditor.new()
	editor.scenario = scenario
	editor.unit_defs = DataLoader.units_for(scenario)
	var edits := [0]
	editor.edited.connect(func(): edits[0] += 1)
	root.add_child(editor)
	editor.popup_centered()
	await process_frame
	var list := editor.find_child("SkillList", true, false) as ItemList
	var add := editor.find_child("SkillAddMenu", true, false) as Button
	var panel := editor.find_child("SkillAddPanel", true, false) as PopupPanel
	var duplicate := editor.find_child("SkillDuplicate", true, false) as Button
	var remove := editor.find_child("SkillDelete", true, false) as Button
	_check(list != null and add != null and panel != null and duplicate != null and remove != null,
		"技の一覧・追加・複製・削除がある")
	_check(duplicate.disabled and remove.disabled, "技がないときは複製と削除を押せない")
	var visible_kinds := 0
	for button: Button in editor.find_children("*", "Button", true, false):
		if button.text.ends_with("を追加") and button.is_visible_in_tree():
			visible_kinds += 1
	_check(visible_kinds == 0, "種類ごとの追加ボタンは、ふだんは並べない")
	add.pressed.emit()
	await process_frame
	_check(panel.visible, "「＋ 技を追加…」で種類を選ぶ窓が開く")
	var kinds := 0
	var described := true
	for button: Button in panel.find_children("*", "Button", true, false):
		kinds += 1
		described = described and not button.tooltip_text.is_empty()
	_check(kinds == 10 and described, "10種類の技それぞれに説明が付く")
	_press(panel, "追尾弾を追加")
	await process_frame
	_check(not panel.visible and scenario.battle_skills.has("homing_1") and list.item_count == 1
		and list.is_selected(0) and not duplicate.disabled, "種類を選ぶと窓が閉じ、新しい技が一覧で選ばれる")
	var seek := editor.find_child("SkillPreviewTime", true, false) as HSlider
	var time_label := editor.find_child("SkillPreviewTimeLabel", true, false) as Label
	_check(seek != null and time_label != null and time_label.text.contains("秒") and time_label.text.contains("コマ"),
		"再生位置の横に秒とコマを出す")
	seek.value = seek.max_value
	_check(time_label.text.begins_with("%.2f" % seek.max_value), "横棒を動かすと秒の表示も変わる")
	var name_field := editor.find_child("SkillName", true, false) as LineEdit
	name_field.text = "炎の矢"
	name_field.text_changed.emit("炎の矢")
	_check(list.get_item_text(0) == "炎の矢", "名前を変えると一覧の名前も変わる")
	scenario.battle_skills.homing_1["speed"] = 7.5
	duplicate.pressed.emit()
	await process_frame
	var copy: Dictionary = scenario.battle_skills.get("homing_2", {})
	_check(copy.get("name", "") == "炎の矢（複製）" and float(copy.get("speed", 0.0)) == 7.5
		and editor._active == "homing_2" and list.item_count == 2, "複製すると設定を写した技が選ばれる")
	copy["speed"] = 3.0
	_check(float(scenario.battle_skills.homing_1.speed) == 7.5, "複製した技を直しても元の技は変わらない")
	scenario.persons[1]["battle_skill"] = "homing_2"
	var confirm := editor.find_child("SkillDeleteConfirm", true, false) as ConfirmationDialog
	remove.pressed.emit()
	await process_frame
	_check(confirm.visible and confirm.dialog_text.contains("ルイ") and scenario.battle_skills.has("homing_2"),
		"消す前に確認し、使っている人材を知らせる")
	confirm.hide()
	confirm.canceled.emit()
	_check(scenario.battle_skills.has("homing_2"), "やめると消さない")
	remove.pressed.emit()
	await process_frame
	confirm.hide()
	confirm.confirmed.emit()
	await process_frame
	_check(not scenario.battle_skills.has("homing_2") and not scenario.persons[1].has("battle_skill")
		and list.item_count == 1, "消すと一覧から外れ、使っていた人材は兵種の既定の攻撃に戻る")
	_check(edits[0] > 0, "変更は作品の未保存として知らせる")
	var capture := OS.get_environment("VAHREN_SKILL_EDITOR_UX_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		add.pressed.emit()
		await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var window_image := editor.get_texture().get_image()
		_check(window_image.save_png(capture) == OK and image != null, "技エディターを写す")
	editor.queue_free()
	await process_frame
	print("技エディターの使いやすさ　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _press(parent: Node, caption: String) -> void:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == caption:
			button.pressed.emit()
			return


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + label)
