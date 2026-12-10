# 技エディターで扇と散布を作り、作品と実際の下見を比較用に返す。
extends SceneTree

const PatternEditor := preload("res://scripts/strategy/strategy_map_editor.gd")
const PatternLoader := preload("res://scripts/data_loader.gd")
const PatternMenu := preload("res://tests/strategy_menu_test_input.gd")

const PATTERN_TICK_RATE := 30.0
const PATTERN_NAMES := {"fan": "森番の扇矢", "spread": "岸守の散らし矢"}
const PATTERN_FIELDS := {
	"SkillReach": 5.0,
	"SkillShotDistance": 9.0,
	"SkillShotSpeed": 12.0,
	"SkillShotMaxHits": 1.0,
	"SkillVolleyShotCount": 3.0,
	"SkillVolleyWindup": 0.2,
	"SkillVolleyShotInterval": 0.25,
	"SkillVolleyRecovery": 0.3,
	"SkillVolleyFanDegrees": 60.0,
}

var passed := 0
var failed := 0


func author_patterns(folder: String) -> Dictionary:
	root.size = Vector2i(1920, 1080)
	var editor := PatternEditor.new()
	editor.initial_data = PatternLoader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await process_frame
	var result := await _edit_patterns(editor, folder)
	editor.queue_free()
	await process_frame
	return result


func _edit_patterns(editor: Node, folder: String) -> Dictionary:
	if not _check(_pattern_press(editor, "技を作る…"), "戦略地図から技エディターを開く"):
		return {}
	await process_frame
	var dialog := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	if not _check(dialog != null and dialog.visible, "技エディターが実際に開いている"):
		return {}
	var ids := {}
	var previews := {}
	for id: String in PATTERN_NAMES:
		var label: String = PATTERN_NAMES[id]
		if not _check(_pattern_press(dialog, "貫通弾を追加"), label + "の技を追加する"):
			return {}
		await process_frame
		var name_field := dialog.find_child("SkillName", true, false) as LineEdit
		var toggle := dialog.find_child("SkillVolleyEnabled", true, false) as CheckButton
		var pattern := dialog.find_child("SkillVolleyDirectionPattern", true, false) as OptionButton
		if not _check(name_field != null and toggle != null and pattern != null, "名前・連射・発射方向の欄を確認する"):
			return {}
		name_field.text = label
		name_field.text_changed.emit(label)
		toggle.button_pressed = true
		if not _check(pattern.is_visible_in_tree() and pattern.item_count == 2
				and pattern.get_item_text(0) == "等間隔の扇" and pattern.get_item_text(1) == "ランダム散布",
				"連射の発射方向を二方式から指定できる"):
			return {}
		var choice := int(id == "spread")
		pattern.select(choice)
		pattern.item_selected.emit(choice)
		for field_name: String in PATTERN_FIELDS:
			var field := dialog.find_child(field_name, true, false) as SpinBox
			if not _check(field != null and field.editable, label + "の設定欄を編集できる " + field_name):
				return {}
			field.value = PATTERN_FIELDS[field_name]
		ids[id] = dialog.get("_active")
		previews[id] = await _pattern_preview(dialog, id)
		if previews[id].is_empty():
			return {}
	var path := folder.path_join("projectile-patterns.json")
	var reopened := PatternEditor.Document.new()
	if not _check(editor.doc.save(path) == OK and reopened.open(path) == OK, "作品を保存して別の文書として開き直す"):
		return {}
	var saved: Dictionary = reopened.data.get("battle_skills", {})
	var skills := {}
	for id: String in ids:
		var skill: Dictionary = saved.get(ids[id], {})
		var volley: Dictionary = skill.get("projectile_volley", {})
		if not _check(skill.get("name") == PATTERN_NAMES[id] and skill.get("kind") == "piercing_shot"
				and is_equal_approx(float(skill.get("reach", 0.0)), 5.0)
				and is_equal_approx(float(skill.get("distance", 0.0)), 9.0)
				and is_equal_approx(float(skill.get("speed", 0.0)), 12.0) and int(skill.get("max_hits", 0)) == 1
				and int(volley.get("shot_count", 0)) == 3 and is_equal_approx(float(volley.get("windup", 0.0)), 0.2)
				and is_equal_approx(float(volley.get("shot_interval", 0.0)), 0.25)
				and is_equal_approx(float(volley.get("recovery", 0.0)), 0.3)
				and is_equal_approx(float(volley.get("fan_degrees", 0.0)), 60.0)
				and bool(volley.get("fan_random", false)) == (id == "spread"), "再読込で発射方向と共通条件を保つ " + id):
			return {}
		skills[id] = skill
	return {"document": reopened, "skills": skills, "preview": previews}


func _pattern_preview(dialog: AcceptDialog, id: String) -> Dictionary:
	var seek := dialog.find_child("SkillPreviewTime", true, false) as HSlider
	var preview := dialog.find_child("SkillPreview", true, false) as Control
	var guide := dialog.find_child("SkillHitGuide", true, false) as CheckButton
	if not _check(seek != null and preview != null and guide != null and guide.is_visible_in_tree(), "下見と命中表示の操作を確認する"):
		return {}
	guide.button_pressed = true
	if not _check(bool(preview.get("show_hit_guide")), "判定の重ね表示を有効にできる " + id):
		return {}
	var angles := PackedFloat64Array()
	var hits: Array[int] = []
	var capture_tick := -1
	var most_shots := 0
	var reference := {}
	var ticks := floori(seek.max_value * PATTERN_TICK_RATE + 0.0001)
	for tick: int in range(ticks + 1):
		_pattern_seek(seek, tick)
		var frame: Dictionary = preview.call("volley_flight_frame")
		if frame.is_empty():
			continue
		var caster: Vector2 = frame.caster
		var facing: Vector2 = frame.target - caster
		var shots: PackedVector2Array = frame.shots
		for position in shots:
			var flight := position - caster
			# 発射直後の一刻みだけ拾う。12マス/秒なら移動量は0.4マス。
			if absf(flight.length() - 12.0 / PATTERN_TICK_RATE) < 0.005:
				angles.append(rad_to_deg(facing.angle_to(flight)))
		if frame.hit_center != null:
			hits.append(tick)
		if shots.size() > most_shots:
			most_shots = shots.size()
			capture_tick = tick
			reference = frame.duplicate(true)
	if not _check(angles.size() == 3 and capture_tick >= 0,
			"下見から各弾の発射角を読み取る %s: %s" % [id, angles]):
		return {}
	_pattern_seek(seek, 0)
	_pattern_seek(seek, capture_tick)
	_check(preview.call("volley_flight_frame") == reference, "巻き戻しても下見の位置が一致する " + id)
	var capture := OS.get_environment("VAHREN_PATTERN_AUTHOR_CAPTURE")
	if id == "fan" and not hits.is_empty() and not capture.is_empty() and DisplayServer.get_name() != "headless":
		_pattern_seek(seek, hits[0])
		await process_frame
		await RenderingServer.frame_post_draw
		_check(dialog.get_texture().get_image().save_png(capture) == OK, "扇の命中コマと判定表示を撮影する")
	return {"angles": angles, "hits": hits}


func _pattern_seek(seek: HSlider, tick: int) -> void:
	seek.value = ceilf(float(tick) / PATTERN_TICK_RATE / seek.step - 0.0001) * seek.step


func _pattern_press(parent: Node, label: String) -> bool:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == label:
			button.pressed.emit()
			return true
	return PatternMenu.press_item(parent, label)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok
