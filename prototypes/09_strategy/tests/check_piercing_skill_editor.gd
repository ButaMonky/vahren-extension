# 貫通弾を制作し、直進する弾の下見とシナリオの保存を確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	current_scene = editor
	if not _check(_press(editor, "技を作る…"), "技の制作画面を開く"):
		_finish()
		return
	await process_frame
	var dialog := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	if not _check(dialog != null and _press(dialog, "貫通弾を追加"), "貫通弾を独立した技として追加する"):
		_finish()
		return
	var id: String = dialog._active
	var skill: Dictionary = editor.doc.data.battle_skills[id]
	var reach := dialog.find_child("SkillReach", true, false) as SpinBox
	var speed := dialog.find_child("SkillShotSpeed", true, false) as SpinBox
	var distance := dialog.find_child("SkillShotDistance", true, false) as SpinBox
	var hits := dialog.find_child("SkillShotMaxHits", true, false) as SpinBox
	var seek := dialog.find_child("SkillPreviewTime", true, false) as HSlider
	var preview := dialog.find_child("SkillPreview", true, false) as Control
	if not _check(reach != null and speed != null and distance != null and hits != null
			and seek != null and preview != null, "射程・速さ・総距離と命中数を編集できる"):
		_finish()
		return
	_check(skill.kind == "piercing_shot" and hits.value == 3 and hits.min_value == 1
		and hits.max_value == 32 and hits.step == 1, "命中の上限は初期値3体・1〜32体の整数")
	var title := dialog.find_child("SkillName", true, false) as LineEdit
	title.text = "直進する銀の矢"
	title.text_changed.emit(title.text)
	reach.value = 3
	speed.value = 10
	distance.value = 12
	hits.value = 2
	_check(skill.name == "直進する銀の矢" and skill.reach == 3 and skill.speed == 10
		and skill.distance == 12 and skill.max_hits is int and skill.max_hits == 2,
		"編集した値が貫通弾の技に入る")
	var marks: PackedFloat64Array = preview.call("piercing_marks")
	_check(marks == PackedFloat64Array([3.0, 7.5]) and seek.max_value > 1.2,
		"直線に2体を並べ、終点の後まで時間を動かせる")
	seek.value = 0.1
	var early: bool = int(preview.get("piercing_hit_count")) == 0
	seek.value = 0.4
	var first: bool = int(preview.get("piercing_hit_count")) == 1
	seek.value = 0.9
	var second: bool = int(preview.get("piercing_hit_count")) == 2
	var capture := OS.get_environment("VAHREN_PIERCING_EDITOR_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		dialog.get_texture().get_image().save_png(capture)
	seek.value = 0.4
	var rewind: bool = int(preview.get("piercing_hit_count")) == 1
	seek.value = 0.0
	_check(early and first and second and rewind and int(preview.get("piercing_hit_count")) == 0,
		"時刻を前後させると当たった標的も同じ順で変わる")
	hits.value = 32
	marks = preview.call("piercing_marks")
	_check(marks.size() == 32 and marks[0] > 0 and marks[-1] < float(skill.distance),
		"上限32体でも標的は飛距離の内側に並ぶ")
	hits.value = 2
	_check(_press(dialog, "選んだ人材に割り当てる")
		and editor.doc.data.persons[0].get("battle_skill") == id, "貫通弾を人材に割り当てる")
	var path := "user://piercing-skill-%d.json" % Time.get_ticks_usec()
	var restored := Editor.Document.new()
	var roundtrip := editor.doc.save(path) == OK and restored.open(path) == OK
	DirAccess.remove_absolute(path)
	if _check(roundtrip, "貫通弾を保存して開き直す"):
		var saved: Dictionary = restored.data.battle_skills[id]
		_check(saved.kind == "piercing_shot" and saved.max_hits == 2 and saved.distance == 12
			and restored.data.persons[0].get("battle_skill") == id, "貫通弾の内容と割り当てが保存される")
	if _check(_press(dialog, "追尾弾を追加"), "続けて追尾弾を選べる"):
		var following: Dictionary = editor.doc.data.battle_skills[dialog._active]
		_check(following.kind == "homing_shot" and not following.has("max_hits")
			and dialog.find_child("SkillShotMaxHits", true, false) == null,
			"追尾弾に貫通の設定が混ざらない")
	_finish()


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
	print("貫通弾の制作　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))
