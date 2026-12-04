# 地面に残る技を作り、下見・保存と通常戦闘の判定を確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const BATTLE_LEADER := "ground_test_archer"

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	if not _check(_press(editor, "技を作る…"), "技を作る画面を開く"):
		_finish()
		return
	var dialog := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	if not _check(_press(dialog, "地面に残る技を追加"), "地面に残る技を範囲技とは別に作る"):
		_finish()
		return
	var id: String = dialog._active
	var skill: Dictionary = editor.doc.data.battle_skills[id]
	var reach := dialog.find_child("SkillReach", true, false) as SpinBox
	var radius := dialog.find_child("SkillRadius", true, false) as SpinBox
	var duration := dialog.find_child("SkillGroundDuration", true, false) as SpinBox
	var interval := dialog.find_child("SkillGroundInterval", true, false) as SpinBox
	var status := dialog.find_child("SkillOnHitEffect", true, false) as OptionButton
	var timeline := dialog.find_child("SkillPreviewTime", true, false) as HSlider
	var preview := dialog.find_child("SkillPreview", true, false) as Control
	if not _check(reach != null and radius != null and duration != null and interval != null
			and status != null and timeline != null and preview != null, "射程・半径・残る時間・間隔・命中時の状態を選べる"):
		_finish()
		return
	_check(skill.kind == "ground_field" and reach.value == 7.0 and radius.value == 2.0
		and duration.value == 3.0 and interval.value == 1.0 and radius.min_value == 0.25
		and radius.max_value == 8.0 and duration.min_value == 0.1 and duration.max_value == 20.0
		and interval.min_value == 0.1 and interval.max_value == 3.0,
		"初期値と半径・時間の設定範囲が合う")
	_check(preview.call("ground_pulse_times") == PackedFloat64Array([0.0, 1.0, 2.0]),
		"発動した瞬間にも判定があり、消える時刻の判定は無い")
	timeline.value = 0.0
	var first: Dictionary = preview.call("ground_sample")
	timeline.value = 1.0
	var again: Dictionary = preview.call("ground_sample")
	timeline.value = 1.55
	var between: Dictionary = preview.call("ground_sample")
	timeline.value = 3.0
	var expired: Dictionary = preview.call("ground_sample")
	timeline.value = 0.0
	_check(first.live and first.hit == 0 and again.live and again.hit == 1 and between.live and between.hit == -1
		and not expired.live and expired.hit == -1 and preview.call("ground_sample") == first,
		"判定の合間にも円が残り、消滅後から巻き戻すと初回に戻る")
	duration.value = 0.8
	_check(is_equal_approx(interval.max_value, 0.8) and is_equal_approx(interval.value, 0.8)
		and is_equal_approx(float(skill.interval), 0.8)
		and preview.call("ground_pulse_times") == PackedFloat64Array([0.0]),
		"時間を短くしたとき、間隔を収めて消滅時の判定を足さない")
	duration.value = 8.0
	_check(interval.max_value == 5.0, "長い技でも間隔の上限は5秒")
	duration.value = 0.99
	interval.value = 0.35
	var fractional: PackedFloat64Array = preview.call("ground_pulse_times")
	_check(fractional.size() == 3 and is_equal_approx(fractional[1], 11.0 / 30.0)
		and is_equal_approx(fractional[2], 21.0 / 30.0), "端数の間隔では各回の時刻を個別に刻みへ合わせる")
	var track: Rect2 = preview.call("_pulse_track")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(track.position.x + track.size.x * fractional[1] / timeline.max_value, track.get_center().y)
	preview.emit_signal("gui_input", click)
	_check(preview.call("ground_sample").hit == 1, "時間軸の点を押すと端数のある判定の刻みへ移動できる")
	duration.value = 2.5
	interval.value = 0.5
	radius.value = 2.75
	_check(_pick(status, "chill"), "各回の命中で付く冷えを指定できる")
	var title := dialog.find_child("SkillName", true, false) as LineEdit
	title.text = "凍る地面"
	title.text_changed.emit(title.text)
	_check(_press(dialog, "選んだ人材に割り当てる"), "作った技を人材に割り当てる")
	var invalid := skill.duplicate()
	invalid.radius = 0.2
	_check(not Skill.valid(invalid), "狭すぎる半径は保存できない")
	invalid = skill.duplicate()
	invalid.interval = 4.0
	_check(not Skill.valid(invalid), "消滅より長い間隔は保存できない")
	timeline.value = 1.0
	var capture := OS.get_environment("VAHREN_GROUND_EDITOR_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		_check(dialog.get_texture().get_image().save_png(capture) == OK, "範囲が残った三回目の下見を画面写真にする")
	var path := "user://ground-skill-%d.json" % Time.get_ticks_usec()
	var saved := Editor.Document.new()
	var loaded := editor.doc.save(path) == OK and saved.open(path) == OK
	DirAccess.remove_absolute(path)
	if not _check(loaded and saved.data.persons[0].battle_skill == id, "通常の保存と再読込で割り当てが戻る"):
		_finish()
		return
	var reopened: Dictionary = saved.data.battle_skills[id]
	_check(reopened.name == "凍る地面" and reopened.radius == 2.75 and reopened.duration == 2.5
		and reopened.interval == 0.5 and reopened.on_hit_effect == "chill", "地面に残る設定と冷えが読み直しても残る")
	var previous := Skill.apply({}, Skill.chain_shot("前の技"))
	var replacement := Skill.apply(previous, reopened)
	_check(replacement.has("ground_field") and not replacement.has("chain_shot"), "技を変えると前の攻撃方式が重ならない")
	editor.queue_free()
	await process_frame
	if "--author-only" not in OS.get_cmdline_user_args():
		await _battle(reopened)
	_finish()


# 既存の通常戦闘を使い、保存した技が固定の場所に残って再度判定するのを見る。
func _battle(skill: Dictionary) -> void:
	var stage: Dictionary = Loader.load_json("res://data/stage_motion.json")
	stage._seed = randi() & 0x7fffffff
	var base: Dictionary = Loader.load_json("res://data/units.json").archer.duplicate(true)
	base.cooldown = 20.0
	stage.unit_defs = {BATTLE_LEADER: base}
	stage.squads[0].leader = BATTLE_LEADER
	stage.squads[0].leader_skill = skill
	stage.squads[0].hold = true
	stage.squads[1].hold = true
	var outside: Dictionary = stage.squads[1].duplicate(true)
	outside.x = 23.5
	stage.squads.append(outside)
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	if not _check(change_scene_to_file("res://scenes/main.tscn") == OK, "通常の戦闘画面を開く"):
		bridge.battle_request.clear()
		return
	await scene_changed
	bridge.battle_request.clear()
	var game := current_scene
	game.paused = true
	var sim = game.sim
	if _check(sim != null and sim.native.has_method("get_ground_fields") and game.view._ground_field_layer != null,
			"地面に残る技の計算と描画を読み込む"):
		sim.set_auto(0, false)
		sim.set_auto(1, false)
		var original_hp: float = sim.hp[1]
		var outside_hp: float = sim.hp[2]
		var instant := PackedFloat32Array()
		for step in 750:
			sim.step()
			game.view.on_step()
			instant = sim.native.get_ground_fields()
			if instant.size() >= 7:
				break
		game.view._ground_field_layer.refresh()
		var first_hp: float = sim.hp[1]
		_check(instant.size() == 7 and int(instant[0]) == 0 and absf(instant[4]) < 0.01
			and Vector2(instant[1], instant[2]).distance_to(sim.pos[1]) < 0.08
			and first_hp < original_hp and sim.hp[2] == outside_hp,
			"最初の判定が着いた瞬間に中心を固定し、範囲内だけに当たる")
		_check(instant.size() == 7 and game.view._ground_field_layer.fields == instant,
			"発生場所・半径・時間がそのまま描画へ届く")
		var latest := PackedFloat32Array()
		for step in 15:
			sim.step()
			game.view.on_step()
			latest = sim.native.get_ground_fields()
		_check(latest.size() == 7 and instant.size() == 7 and latest[1] == instant[1] and latest[2] == instant[2]
			and is_equal_approx(latest[4], 0.5) and sim.hp[1] < first_hp and sim.hp[2] == outside_hp,
			"通常戦闘でも同じ場所に残り、0.5秒後にもう一度判定する")
		for step in 60:
			sim.step()
			game.view.on_step()
		game.view._ground_field_layer.refresh()
		_check(sim.native.get_ground_fields().is_empty() and game.view._ground_field_layer.fields.is_empty(),
			"残る時間が終わると戦闘上の判定も描画も消える")
	game.set_process(false)
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	await create_timer(0.2).timeout
	game.queue_free()
	await process_frame


func _pick(menu: OptionButton, value: String) -> bool:
	for i in menu.item_count:
		if menu.get_item_metadata(i) == value:
			menu.select(i)
			menu.item_selected.emit(i)
			return true
	return false


func _press(parent: Node, label: String) -> bool:
	if parent == null:
		return false
	for button in parent.find_children("*", "Button", true, false):
		if button.text == label:
			button.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(parent, label)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok


func _finish() -> void:
	print("地面に残る技の制作　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))
