# 戦闘の技の画面で回復を作り、対象と体力の下見・割り当て・保存を確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	current_scene = editor
	if not _check(_press(editor, "技を作る…"), "技の制作画面を開く"):
		_finish()
		return
	await process_frame
	var dialog := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	if not _check(dialog != null and _press(dialog, "回復を追加"), "回復を別の技として追加する"):
		_finish()
		return
	var id: String = dialog._active
	var skill: Dictionary = editor.doc.data.battle_skills[id]
	var reach := dialog.find_child("SkillReach", true, false) as SpinBox
	var amount := dialog.find_child("SkillHealAmount", true, false) as SpinBox
	var seek := dialog.find_child("SkillPreviewTime", true, false) as HSlider
	var preview := dialog.find_child("SkillPreview", true, false) as Control
	if not _check(reach != null and amount != null and seek != null and preview != null,
			"回復の射程・回復量・再生位置を操作できる"):
		_finish()
		return
	_check(skill.kind == "ally_heal" and reach.value == 6.0 and amount.value == 25.0
		and amount.min_value == 1.0 and amount.max_value == 10000.0 and amount.step == 0.01,
		"初期値は射程6・回復25で、1～10000の回復量を小数でも入力できる")
	_check(dialog.find_child("SkillWindup", true, false) == null
		and dialog.find_child("SkillPulseCount", true, false) == null, "回復には溜めや連続発動の項目を出さない")
	var title := dialog.find_child("SkillName", true, false) as LineEdit
	title.text = "野戦の手当て"
	title.text_changed.emit(title.text)
	reach.value = 8.5
	amount.value = 12.75
	_check(skill.name == "野戦の手当て" and skill.reach == 8.5 and skill.amount == 12.75,
		"入力した名前・射程・回復量が技の内容になる")

	seek.value = 0.02
	var before: PackedFloat64Array = preview.call("heal_preview_health")
	seek.value = 0.04
	var after: PackedFloat64Array = preview.call("heal_preview_health")
	_check(before == PackedFloat64Array([40.0, 100.0, 40.0, 100.0])
		and after == PackedFloat64Array([52.75, 100.0, 40.0, 100.0]),
		"最初の1刻みで傷ついた味方だけが回復し、無傷の味方と敵に変化がない")
	amount.value = 10000.0
	var limited: PackedFloat64Array = preview.call("heal_preview_health")
	_check(limited == PackedFloat64Array([100.0, 100.0, 40.0, 100.0]),
		"回復量が大きくても最大体力で止まる")
	var capture := OS.get_environment("VAHREN_HEAL_EDITOR_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		dialog.get_texture().get_image().save_png(capture)
	seek.value = 0.0
	_check(preview.call("heal_preview_health") == before, "再生位置を戻すと回復前の体力に戻る")
	amount.value = 12.75
	await _check_target_selection(dialog, seek, preview, skill)
	_check(_press(dialog, "選んだ人材に割り当てる")
		and editor.doc.data.persons[0].get("battle_skill") == id, "作った回復を人材に割り当てる")
	var path := "user://heal-skill-%d.json" % Time.get_ticks_usec()
	var restored := Editor.Document.new()
	var roundtrip := editor.doc.save(path) == OK and restored.open(path) == OK
	DirAccess.remove_absolute(path)
	if _check(roundtrip, "回復を含むシナリオを保存して開き直す"):
		var saved: Dictionary = restored.data.battle_skills[id]
		_check(saved.kind == "ally_heal" and saved.reach == 8.5 and saved.amount == 12.75
			and restored.data.persons[0].get("battle_skill") == id, "回復の内容と人材への割り当てを保つ")
	if _check(_press(dialog, "貫通弾を追加"), "別の技に切り替えられる"):
		_check(dialog.find_child("SkillHealAmount", true, false) == null,
			"貫通弾の設定に回復量が混ざらない")
	_finish()


func _check_target_selection(dialog: Node, seek: HSlider, preview: Control, skill: Dictionary) -> void:
	var fold := dialog.find_child("SkillHealPreviewInputs", true, false) as FoldableContainer
	if not _check(fold != null and fold.folded, "下見の入力は必要な時だけ展開できる"):
		return
	fold.folded = false
	var snapshot := skill.duplicate(true)
	var caster := _sample(dialog, "Hp3")
	var ally1 := _sample(dialog, "Hp0")
	var ally2 := _sample(dialog, "Hp1")
	var gap1 := _sample(dialog, "Gap0")
	var gap2 := _sample(dialog, "Gap1")
	seek.value = 0.04
	caster.value = 30.0
	_check(preview.call("heal_preview_target") == 3 and preview.call("heal_preview_health")[3] == 42.75
		and not _sample(dialog, "Gap3").editable, "一番傷が深い術者自身を距離0で回復できる")
	var capture := OS.get_environment("VAHREN_HEAL_TARGETS_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		_check(dialog.get_texture().get_image().save_png(capture) == OK, "術者自身を回復する下見を撮影する")
	caster.value = 100.0
	ally1.value = 40.0
	ally2.value = 40.0
	gap1.value = 3.0
	gap2.value = 3.0
	_check(preview.call("heal_preview_target") == 0, "傷と距離が同じなら先の味方を選ぶ")
	gap2.value = 2.0
	_check(preview.call("heal_preview_target") == 1, "負傷量が同じなら体の縁が近い味方を選ぶ")
	ally1.value = 20.0
	gap1.value = float(skill.reach)
	_check(preview.call("heal_preview_target") == 0, "射程と等しい重傷の味方も対象にできる")
	gap1.value += 0.05
	_check(preview.call("heal_preview_target") == 1, "射程を超えた重傷の味方を飛ばす")
	ally2.value = 0.0
	_check(preview.call("heal_preview_target") == -1, "倒れた味方と傷ついた敵を回復しない")
	if not _check(_press(dialog, "条件を書く…"), "回復に発動条件を設定できる"):
		return
	var lua := dialog.find_child("SkillCastLuaDialog", true, false) as ConfirmationDialog
	var source := lua.find_child("SkillCastLuaSource", true, false) as CodeEdit
	var condition := "return target_hp() >= 200 or battle_tick() >= 44"
	source.text = condition
	lua.confirmed.emit()
	await process_frame
	var current := dialog.find_child("SkillPreview", true, false) as Control
	var current_seek := dialog.find_child("SkillPreviewTime", true, false) as HSlider
	current_seek.value = 0.04
	for i in [0, 1, 3]:
		_sample(dialog, "Max%d" % i).value = 250
	_sample(dialog, "Hp0").value = 175
	_sample(dialog, "Hp1").value = 225
	_sample(dialog, "Hp3").value = 250
	var current_amount := dialog.find_child("SkillHealAmount", true, false) as SpinBox
	current_amount.value = 25.0
	_sample(dialog, "Tick").value = 43
	var held: Dictionary = current.call("heal_preview_sample")
	_check(held.target == 0 and String(held.status).contains("保留")
		and held.health[0] == 175.0 and held.health[1] == 225.0,
		"第一候補のLuaが偽なら、条件に通る次点へ回復を移さない")
	_sample(dialog, "Tick").value = 44
	_check(current.call("heal_preview_health")[0] == 200.0
		and current.call("heal_preview_health")[1] == 225.0, "次の刻みに条件が通れば第一候補だけが回復する")
	current_amount.value = snapshot.amount
	snapshot["cast_lua"] = condition
	_check(skill == snapshot, "下見の体力・距離・刻みを作品に保存しない")


func _sample(parent: Node, suffix: String) -> SpinBox:
	return parent.find_child("SkillHealSample" + suffix, true, false) as SpinBox


func _press(parent: Node, value: String) -> bool:
	for button in parent.find_children("*", "Button", true, false):
		if button.text == value:
			button.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(parent, value)


func _check(ok: bool, title: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + title)
	return ok


func _finish() -> void:
	print("回復の制作　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))
