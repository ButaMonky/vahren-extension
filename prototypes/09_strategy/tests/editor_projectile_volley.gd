# 弾の溜め・連射・硬直を制作し、保存した間隔で通常戦闘から発射することを確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const Flight := preload("res://scripts/strategy/projectile_volley_preview.gd")
const FIXTURE_TYPE := "volley_test_archer"

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	var unit: Dictionary = Loader.load_json("res://data/units.json").soldier.duplicate(true)
	unit.cooldown = 1.0
	editor.initial_data["unit_defs"] = {"preview_interval": unit}
	editor.initial_data["equipment_defs"] = {"preview_glove": {"name": "早撃ちの手袋", "slot": "armor",
		"bonuses": {"cooldown": -0.5}, "resist": {}}}
	editor.initial_data.persons[0].leader = "preview_interval"
	editor.initial_data.persons[0]["equipment"] = {"armor": "preview_glove"}
	root.add_child(editor)
	if not _check(_press(editor, "技を作る…"), "技を作る画面を開く"):
		_finish()
		return
	var dialog := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	for label: String in ["追尾弾を追加", "跳ね返る弾を追加", "連鎖弾を追加", "貫通弾を追加"]:
		if not _check(_press(dialog, label) and _toggle(dialog) != null and not _toggle(dialog).button_pressed,
				label + "：最初は従来の弾のまま"):
			_finish()
			return
	var id: String = dialog._active
	var skill: Dictionary = editor.doc.data.battle_skills[id]
	var toggle := _toggle(dialog)
	var timeline := dialog.find_child("SkillPreviewTime", true, false) as HSlider
	var preview := dialog.find_child("SkillPreview", true, false) as Control
	_check(not skill.has("projectile_volley") and preview.call("volley_state").phase == "legacy",
		"連射が無効な技を開いただけでは、保存形式も元の下見も変わらない")
	toggle.button_pressed = true
	var windup := _number(dialog, "Windup")
	var count := _number(dialog, "ShotCount")
	var interval := _number(dialog, "ShotInterval")
	var recovery := _number(dialog, "Recovery")
	var strip := dialog.find_child("SkillVolleyTimeline", true, false) as Control
	if not _check(windup != null and count != null and interval != null and recovery != null
			and strip != null and strip.visible, "溜め・発数・間隔・硬直と専用の目盛りが出る"):
		_finish()
		return
	_check(windup.value == 0.35 and count.value == 3 and interval.value == 0.2 and recovery.value == 0.45
		and windup.min_value == 0.0 and windup.max_value == 10.0 and recovery.min_value == 0.0
		and recovery.max_value == 10.0 and count.min_value == 1 and count.max_value == 8
		and count.step == 1 and interval.min_value == 0.1 and interval.max_value == 5.0,
		"各項目の初期値と上下限を保つ")
	interval.value = 0.35
	recovery.value = 0.6
	dialog.find_child("SkillShotSpeed", true, false).value = 5.0
	var release: PackedFloat64Array = preview.call("volley_shot_times")
	_check(release == PackedFloat64Array([11.0 / 30.0, 21.0 / 30.0, 32.0 / 30.0]),
		"端数の溜めと間隔から各発射を独立に刻みへ切り上げる")
	timeline.value = 0.20
	var before: Dictionary = preview.call("volley_state")
	timeline.value = 0.45
	var first: Dictionary = preview.call("volley_state")
	timeline.value = 0.71
	var second: Dictionary = preview.call("volley_state")
	timeline.value = 1.10
	var after: Dictionary = preview.call("volley_state")
	timeline.value = 1.68
	var complete: Dictionary = preview.call("volley_state")
	timeline.value = 0.20
	_check(before.phase == "windup" and before.age < 0 and first.fired == 1 and second.fired == 2
		and second.age < first.age and after.phase == "recovery" and after.fired == 3
		and complete.phase == "finished" and preview.call("volley_state") == before,
		"目盛りで溜め・連射・硬直・終了をたどり、巻き戻すと元に戻る")
	await _check_reuse_preview(dialog, timeline, preview, skill)
	await _check_interruption_preview(dialog, timeline, preview, skill)
	_check_flight_after_target_change(skill)
	var path := "user://volley-editor-%d.json" % Time.get_ticks_usec()
	toggle.button_pressed = false
	_check(not strip.visible and not skill.has("projectile_volley")
		and editor.doc.save(path) == OK and not Loader.load_json(path).battle_skills[id].has("projectile_volley"),
		"無効に戻した設定は空の値としても保存しない")
	toggle.button_pressed = true
	_check(strip.visible and is_equal_approx(interval.value, 0.35) and is_equal_approx(recovery.value, 0.6)
		and int(skill.projectile_volley.shot_count) == 3, "同じ編集の間は有効に戻すと入力した数値が戻る")
	var invalid := skill.duplicate(true)
	invalid.projectile_volley.shot_count = 1.5
	_check(not Skill.valid(invalid), "連射の発数が端数の技を保存しない")
	var title := dialog.find_child("SkillName", true, false) as LineEdit
	title.text = "灯りの三連射"
	title.text_changed.emit(title.text)
	_check(_press(dialog, "選んだ人材に割り当てる"), "作った技を人材に付ける")
	timeline.value = 0.78
	var capture := OS.get_environment("VAHREN_VOLLEY_EDITOR_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		_check(dialog.get_texture().get_image().save_png(capture) == OK, "軌道と発射時刻を写す")
	var restored := Editor.Document.new()
	var loaded := editor.doc.save(path) == OK and restored.open(path) == OK
	DirAccess.remove_absolute(path)
	if not _check(loaded and restored.data.persons[0].battle_skill == id, "保存して開き直しても技の割り当てを保つ"):
		_finish()
		return
	var reopened: Dictionary = restored.data.battle_skills[id]
	_check(reopened.name == "灯りの三連射" and is_equal_approx(float(reopened.projectile_volley.windup), 0.35)
		and int(reopened.projectile_volley.shot_count) == 3
		and is_equal_approx(float(reopened.projectile_volley.shot_interval), 0.35)
		and is_equal_approx(float(reopened.projectile_volley.recovery), 0.6),
		"四つの設定を保存して開き直せる")
	await _check_homing_hit_guide(editor, dialog)
	editor.queue_free()
	await process_frame
	if "--author-only" not in OS.get_cmdline_user_args():
		await _battle(reopened)
	_finish()



# 標的が動く実際のコマをたどり、保存に下見の状態を混ぜない。
func _check_homing_hit_guide(editor: Node, dialog: Node) -> void:
	if not _check(_press(dialog, "追尾弾を追加"), "判定を調べる追尾弾を作る"):
		return
	_toggle(dialog).button_pressed = true
	_number(dialog, "Windup").value = 0.2
	_number(dialog, "ShotInterval").value = 0.4
	dialog.find_child("SkillReach", true, false).value = 4.0
	dialog.find_child("SkillShotSpeed", true, false).value = 6.0
	dialog.find_child("SkillShotDistance", true, false).value = 12.0
	dialog.find_child("SkillImpactSplash", true, false).button_pressed = true
	dialog.find_child("SkillImpactRadius", true, false).value = 2.0
	var original: Dictionary = editor.doc.data.duplicate(true)
	var seek := dialog.find_child("SkillPreviewTime", true, false) as HSlider
	var preview := dialog.find_child("SkillPreview", true, false) as Control
	var guide := dialog.find_child("SkillHitGuide", true, false) as CheckButton
	var choice := dialog.find_child("SkillVolleyPreviewTarget", true, false) as OptionButton
	var tick := dialog.find_child("SkillVolleyPreviewTargetTick", true, false) as SpinBox
	var path := "user://volley-hit-guide-%d.json" % Time.get_ticks_usec()
	_check(editor.doc.save(path) == OK, "下見を始める前の作品を保存できる")
	var saved := FileAccess.get_file_as_string(path)
	guide.button_pressed = true
	choice.select(1)
	choice.item_selected.emit(1)
	tick.value = 18
	var next := dialog.find_child("SkillFrameNext", true, false) as Button
	var back := dialog.find_child("SkillFrameBack", true, false) as Button
	var hits: Array[int] = []
	seek.value = 0.0
	for frame in range(floori(seek.max_value * 30.0) + 1):
		if preview.get("active"):
			hits.append(frame)
		if not next.disabled:
			next.pressed.emit()
	_check(hits == [48], "動いた標的への命中は48コマ目だけ: " + str(hits))
	if hits == [48]:
		seek.value = 1.6
		next.pressed.emit()
		_check(not preview.get("active"), "命中の翌コマは判定なし")
		back.pressed.emit()
		var frame: Dictionary = preview.call("volley_flight_frame")
		_check(preview.get("active") and frame.get("hit_center") == frame.target and frame.target.y > 26.5,
			"巻き戻すと実際に動いた標的の位置へ命中を表示する")
		var capture := OS.get_environment("VAHREN_VOLLEY_HIT_GUIDE_CAPTURE")
		if not capture.is_empty() and DisplayServer.get_name() != "headless":
			await process_frame
			await RenderingServer.frame_post_draw
			_check(dialog.get_texture().get_image().save_png(capture) == OK, "移動した標的への命中コマを撮影する")
		guide.button_pressed = false
		_check(not preview.get("show_hit_guide") and preview.get("active"), "表示だけを切り替えても命中は同じ")
		guide.button_pressed = true
	choice.select(2)
	choice.item_selected.emit(2)
	seek.value = 18.0 / 30.0
	var dead: Dictionary = preview.call("volley_flight_frame")
	_check(not dead.alive and dead.shots.is_empty() and not preview.get("active"), "標的の死亡で弾が消えても命中扱いにしない")
	seek.value = 25.0 / 30.0
	_check(not preview.get("active"), "死亡後に固定標的の命中を表示しない")
	_check(editor.doc.data == original and editor.doc.save(path) == OK and FileAccess.get_file_as_string(path) == saved,
		"重ね表示と巻き戻しは保存される作品を変えない")
	DirAccess.remove_absolute(path)


func _check_reuse_preview(dialog: Node, seek: HSlider, preview: Control, skill: Dictionary) -> void:
	var cooldown := dialog.find_child("SkillVolleyPreviewCooldown", true, false) as SpinBox
	if not _check(cooldown != null and cooldown.value == 0.5, "下見の初期値は兵種1秒に装備の-0.5秒を反映する"):
		return
	var windup := _number(dialog, "Windup")
	var interval := _number(dialog, "ShotInterval")
	var recovery := _number(dialog, "Recovery")
	var count := _number(dialog, "ShotCount")
	var original := Vector4(windup.value, interval.value, recovery.value, count.value)
	windup.value = 0.35
	interval.value = 0.25
	recovery.value = 0.4
	count.value = 4
	var authored := skill.duplicate(true)
	seek.value = 1.57
	var waiting: Dictionary = preview.call("volley_state")
	_check(waiting.phase == "finished" and waiting.waiting_for_reuse
		and is_equal_approx(waiting.recovery_end * 30, 45) and is_equal_approx(waiting.reuse_ready_at * 30, 49),
		"0.5秒の攻撃間隔では硬直終了45刻みから再使用の49刻みまで待つ")
	seek.value = 1.64
	_check(not preview.call("volley_state").waiting_for_reuse, "最短再使用の印より後では再使用待ちを表示しない")
	var capture := OS.get_environment("VAHREN_VOLLEY_REUSE_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		seek.value = 1.57
		await process_frame
		await RenderingServer.frame_post_draw
		_check(dialog.get_texture().get_image().save_png(capture) == OK, "硬直終了と最短再使用を撮影する")
	cooldown.value = 0.25
	recovery.value = 0.6
	seek.value = 1.65
	var recovery_limited: Dictionary = preview.call("volley_state")
	_check(recovery_limited.phase == "recovery" and is_equal_approx(recovery_limited.reuse_ready_at * 30, 51),
		"攻撃間隔より硬直が長いときは51刻み目まで待つ")
	recovery.value = 0.4
	cooldown.value = 8.0
	_check(is_equal_approx(float(preview.call("volley_state").reuse_ready_at) * 30, 274)
		and seek.max_value > 9.0 and skill == authored,
		"長い攻撃間隔でも再生位置を伸ばし、下見の数値を技に保存しない")
	var people := dialog.find_child("SkillAssignmentPerson", true, false) as OptionButton
	people.select(1)
	people.item_selected.emit(1)
	people.select(0)
	people.item_selected.emit(0)
	_check(cooldown.value == 0.5, "人材を選び直すと装備込みの間隔に戻る")
	windup.value = original.x
	interval.value = original.y
	recovery.value = original.z
	count.value = original.w


# 移動と死亡で弾の行方が変わり、発射と同じ刻みも中断できる。
func _check_flight_after_target_change(source: Dictionary) -> void:
	for kind: String in ["homing_shot", "piercing_shot", "ricochet_shot", "chain_shot"]:
		var data := source.merged({"kind": kind, "reach": 4.0, "speed": 6.0, "distance": 12.0,
			"hop_range": 3.0, "max_hops": 2, "max_bounces": 2,
			"projectile_volley": {"windup": 0.2, "shot_count": 3, "shot_interval": 0.4, "recovery": 0.5}}, true)
		var follows := kind == "homing_shot" or kind == "chain_shot"
		var moving := Flight.new(data, 7, false, 1)
		var before := moving.sample(6)
		var moved := moving.sample(12)
		var late := moving.sample(19)
		_check(before.alive and before.target == moving.aim and before.shots.size() == 1
			and moved.alive and moved.target.y > moving.aim.y + 4.0 and moved.shots.size() == 1
			and (moved.shots[0].y > moving.aim.y + 0.05) == follows and late.shots.size() == 1,
			kind + "：射程外で残弾を止め、発射済みの弾だけが飛び続ける")
		_check(moving.sample(6) == before and moving.sample(12) == moved,
			kind + "：前後に動かしても同じ位置を読み戻せる")
		var dying := Flight.new(data, 18, true, 1)
		var dead := dying.sample(18)
		var before_death := dying.sample(17)
		_check(before_death.alive and before_death.shots.size() == 1 and not dead.alive
			and dead.shots.size() == (0 if follows else 1),
			kind + "：発射の刻みに倒れると、その刻みの弾は出さず、前の弾は種類どおりに動く")
		if follows:
			var exact := Flight.new(data, 18, false, 1)
			var advancing := exact.sample(18)
			var previous := exact.sample(17)
			var expected: Vector2 = previous.shots[0].move_toward(advancing.target, 6.0 / 30.0)
			_check(is_equal_approx(previous.shots[0].y, exact.aim.y)
				and advancing.shots[0].is_equal_approx(expected),
				kind + "：発射と重なる移動でも、指定した刻みから正しい距離だけ向きを変える")
			var end_frame := ceili((0.2 + Flight.flight_seconds(data)) * 30.0)
			_check(exact.sample(end_frame).shots.is_empty(), kind + "：延長した終端で弾の飛行が終わる")
		var no_launch := Flight.new(data, 6, false, 0)
		_check(no_launch.sample(5).target == no_launch.aim and no_launch.sample(6).shots.is_empty()
			and no_launch.sample(20).shots.is_empty(), kind + "：最初の発射と同時に射程外なら一発も出ない")


func _check_interruption_preview(dialog: Node, seek: HSlider, preview: Control, skill: Dictionary) -> void:
	var choice := dialog.find_child("SkillVolleyPreviewTarget", true, false) as OptionButton
	var tick := dialog.find_child("SkillVolleyPreviewTargetTick", true, false) as SpinBox
	if not _check(choice != null and tick != null and not tick.editable,
			"連射の下見には対象の変化を指定する欄があり、初期状態では刻み欄を無効にする"):
		return
	var windup := _number(dialog, "Windup")
	var interval := _number(dialog, "ShotInterval")
	var recovery := _number(dialog, "Recovery")
	var original := Vector3(windup.value, interval.value, recovery.value)
	# 実戦試験 check_projectile_volley の中断例と同じ時刻で比べる。
	windup.value = 0.2
	interval.value = 0.4
	recovery.value = 0.5
	var data := skill.duplicate(true)
	tick.value = 7
	for cause in [1, 2]:
		choice.select(cause)
		choice.item_selected.emit(cause)
		seek.value = 0.59
		var waiting: Dictionary = preview.call("volley_state")
		seek.value = 0.60
		var canceled: Dictionary = preview.call("volley_state")
		_check(waiting.fired == 1 and not waiting.canceled and canceled.fired == 1
			and canceled.canceled and canceled.cancel_tick == 18 and canceled.phase == "recovery"
			and is_equal_approx(canceled.age, 12.0 / 30.0) and is_equal_approx(canceled.recovery_end, 33.0 / 30.0),
			"対象の無効化の後、次の発射で中断し、発射済みの数を保つ: " + choice.text)
		seek.value = 1.10
		var recovered: Dictionary = preview.call("volley_state")
		_check(recovered.phase == "finished" and recovered.waiting_for_reuse and is_equal_approx(recovered.reuse_ready_at * 30, 34),
			"中断した18刻みから硬直は33刻み、再使用は34刻みまで待つ")
		seek.value = 0.20
		_check(preview.call("volley_state").fired == 1 and not preview.call("volley_target_is_invalid"),
			"巻き戻せば対象が有効だった最初の発射を再現する")
	seek.value = 0.72
	var shot: Dictionary = preview.call("volley_flight_frame")
	_check(shot.get("alive") == false and not shot.get("shots", PackedVector2Array()).is_empty(),
		"画面の倒れる設定を読むと、標的だけ消え、発射済みの貫通弾は残る")
	var capture := OS.get_environment("VAHREN_VOLLEY_INTERRUPTION_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		seek.value = 0.72
		await process_frame
		await RenderingServer.frame_post_draw
		_check(dialog.get_texture().get_image().save_png(capture) == OK, "中断した連射の画面を保存する")
	tick.value = 1800
	_check(seek.max_value >= 60.0, "最後の発射から時間がたった対象の変化も下見できる")
	tick.value = 6
	seek.value = 0.20
	var before_first: Dictionary = preview.call("volley_state")
	_check(before_first.fired == 0 and before_first.canceled and before_first.age < 0.0,
		"最初の発射と同じ刻みに対象を失っても弾は出ない")
	choice.select(0)
	choice.item_selected.emit(0)
	_check(not tick.editable and preview.call("volley_state").fired == 1 and skill == data,
		"対象を元に戻せば通常の発射になり、下見の操作では技のデータを変えない")
	windup.value = original.x
	interval.value = original.y
	recovery.value = original.z


# 制作して保存した技を通常戦闘で使い、発射した弾の数と硬直を読む。
func _battle(skill: Dictionary) -> void:
	var stage: Dictionary = Loader.load_json("res://data/stage_motion.json")
	stage._seed = randi() & 0x7fffffff
	var archer: Dictionary = Loader.load_json("res://data/units.json").archer.duplicate(true)
	archer.cooldown = 20.0
	stage.unit_defs = {FIXTURE_TYPE: archer}
	stage.squads[0].leader = FIXTURE_TYPE
	stage.squads[0].leader_skill = skill
	stage.squads[0].hold = true
	stage.squads[1].hold = true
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
	if _check(sim != null and sim.native.has_method("get_projectile_volleys") and game.view._volley_layer != null,
			"通常戦闘で連射の計算と表示が使える"):
		sim.set_auto(0, false)
		sim.set_auto(1, false)
		var first := PackedInt32Array()
		var start := -1
		var recovery_end := -1
		var gone := -1
		var marked := false
		var released: Array[int] = []
		for step in 800:
			sim.step()
			game.view.on_step()
			var state: PackedInt32Array = sim.native.get_projectile_volleys()
			if state.size() < 6:
				if recovery_end >= 0:
					gone = sim.tick
					break
				continue
			if first.is_empty():
				first = state
				start = int(first[2])
			if state[5] >= 0:
				recovery_end = int(state[5])
			if sim.native.get_piercing_shots().size() > released.size() * 4:
				released.append(sim.tick - start)
			if not marked:
				game.view._volley_layer.refresh()
				marked = game.view._volley_layer.volleys == state
		_check(first.size() == 6 and int(first[0]) == 0 and int(first[1]) == 1 and first[4] == 3
			and int(first[3]) - start == 11 and marked, "溜めの状態・標的・最初の発射時刻が描画に届く")
		_check(released == [11, 21, 32], "制作した3発が通常戦闘で11・21・32刻みに発射される")
		_check(recovery_end - start == 50 and gone == recovery_end, "最終発射から18刻みの硬直が終わると表示も消える")
	game.set_process(false)
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	await create_timer(0.2).timeout
	game.queue_free()
	await process_frame


func _toggle(parent: Node) -> CheckButton:
	return parent.find_child("SkillVolleyEnabled", true, false) as CheckButton


func _number(parent: Node, suffix: String) -> SpinBox:
	return parent.find_child("SkillVolley" + suffix, true, false) as SpinBox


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
	print("弾の溜め・連射・硬直の制作　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))
