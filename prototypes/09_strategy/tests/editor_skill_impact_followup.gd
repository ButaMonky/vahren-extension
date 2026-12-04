# 制作画面から通常出撃し、作品を移した先から着弾の予約を再開する。
extends "res://tests/editor_active_battle_save.gd"

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const FollowupSim := preload("res://scripts/battle_sim.gd")
const Presets := preload("res://scripts/strategy/cutscene_particle_presets.gd")
const WORK := "user://impact-followup-529-work/"
const MAP_FILE := "user://impact-followup-529-map.json"
const MOVED := "user://impact-followup-moved/"
var _authored_work: Dictionary = {}
var _parent := ""
var _projectile_child := ""
var _alternate_child := ""
var _expiry_from_homing := OS.get_environment("VAHREN_FOLLOWUP_GROUND_EXPIRY") == "2"
var _ground_expiry := _expiry_from_homing or OS.get_environment("VAHREN_FOLLOWUP_GROUND_EXPIRY") == "1"
var _chain := OS.get_environment("VAHREN_FOLLOWUP_CHAIN") == "1"
var _mixed := OS.get_environment("VAHREN_FOLLOWUP_MIXED") == "1"
var _terminal_children := OS.get_environment("VAHREN_FOLLOWUP_TERMINAL_CHILD") == "1"
var _field_options := OS.get_environment("VAHREN_FOLLOWUP_FIELDS") == "1"
var _child_options := OS.get_environment("VAHREN_FOLLOWUP_CHILD") == "2"
var _flight_child := _child_options or OS.get_environment("VAHREN_FOLLOWUP_CHILD") == "1"
var _child := ""
var _expiry_child := ""
var _landing := -1
var _created_preset := ""
var _expiry_with_hit := OS.get_environment("VAHREN_FOLLOWUP_RANGE_END") == "2"
var _range_end := _expiry_with_hit or OS.get_environment("VAHREN_FOLLOWUP_RANGE_END") == "1"
var _expiry_radius := 5.0 if _expiry_with_hit or _field_options else 1.25
var _flight := OS.get_environment("VAHREN_FOLLOWUP_FLIGHT") == "1"


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	node_added.connect(_use_inner_file_dialog)
	_bridge = root.get_node("Bridge")
	_bridge.settings["auto_battle_default"] = false
	_folder = ProjectSettings.globalize_path(WORK).trim_suffix("/")
	var moved := ProjectSettings.globalize_path(MOVED).trim_suffix("/")
	var path: String = _bridge.save_path(0)
	if _check(not FileAccess.file_exists(path) and not FileAccess.file_exists(MAP_FILE)
			and not DirAccess.dir_exists_absolute(_folder) and not DirAccess.dir_exists_absolute(moved),
			"空の試験用保存枠と移設先"):
		await _author()
		if _failed == 0:
			await _begin()
		if _failed == 0 and _check(DirAccess.rename_absolute(_folder, moved) == OK
				and not DirAccess.dir_exists_absolute(_folder), "元の場所を消して作品を移設"):
			await _resume()
		DirAccess.remove_absolute(path)
		DirAccess.remove_absolute(MAP_FILE)
		if not _created_preset.is_empty():
			DirAccess.remove_absolute(_created_preset)
		if DirAccess.dir_exists_absolute(_folder):
			_remove_tree(_folder)
		if DirAccess.dir_exists_absolute(moved):
			_folder = moved
			_remove_tree(moved)
	_bridge.core = null
	_bridge.battle_request.clear()
	_bridge.battle_result.clear()
	print("着弾後の技を制作し通常戦闘から再開　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


func _author() -> void:
	var preset := {"format": Presets.FORMAT, "version": float(Presets.VERSION),
		"name": "着弾後の試験の煙 %d" % OS.get_process_id(), "span": 0.48,
		"emitter": {"rate": 1.0, "lifetime": 0.48, "angle": 0.0, "spread": 0.0,
			"speed": 0.0, "gravity": 0.0, "seed": 352.0},
		"properties": {"color": "#a0e8d3", "size": 28.0}, "keys": {}}
	if not _check(Presets.save_new(Presets.DIRECTORY, preset).is_empty(), "設置技の粒子を用意"):
		return
	_created_preset = Presets.DIRECTORY.path_join(String(preset.name).to_lower().sha256_text() + ".json")
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await process_frame
	if not _check(_press(editor, "技を作る…"), "戦略エディターから技の画面を開く"):
		editor.queue_free()
		return
	var dialog := editor.get_child(editor.get_child_count() - 1) as Window
	if not _check(_press(dialog, "技を追加", true) and _press(dialog, "地面に残る技を追加"), "設置技を画面で追加する"):
		editor.queue_free()
		return
	_child = dialog._active
	if _field_options or _mixed:
		_set_field_name(dialog, "灯の円")
	for key in ["GroundPlaceParticles", "GroundHitParticles"]:
		var particles := dialog.find_child(key, true, false) as OptionButton
		var chosen := false
		if particles != null:
			for index in particles.item_count:
				if particles.get_item_text(index) == preset.name:
					particles.select(index)
					particles.item_selected.emit(index)
					chosen = true
					break
		_check(chosen, "設置技の設定画面で粒子を選ぶ " + key)
	if not _check(_press(dialog, "複製"), "射程切れ用の設置技を別に作る"):
		editor.queue_free()
		return
	_expiry_child = dialog._active
	if _field_options or _mixed:
		_set_field_name(dialog, "余光の輪")
	(dialog.find_child("SkillRadius", true, false) as SpinBox).value = _expiry_radius
	if _ground_expiry:
		await _author_ground_expiry(editor, dialog)
		return
	if not _check(_press(dialog, "技を追加", true) and _press(dialog, "追尾弾を追加"), "着弾させる追尾弾も画面で追加する"):
		editor.queue_free()
		return
	if _flight_child or _terminal_children or _mixed or _chain:
		_projectile_child = dialog._active
		if _terminal_children or _mixed or _chain:
			_set_field_name(dialog, "潮のつぶて")
		(dialog.find_child("SkillShotSpeed", true, false) as SpinBox).value = 30.0
		(dialog.find_child("SkillShotDistance", true, false) as SpinBox).value = 10.0
		if _child_options or _terminal_children:
			if not _check(_press(dialog, "複製"), "別速度の子弾候補を作る"):
				editor.queue_free()
				return
			_alternate_child = dialog._active
			if _terminal_children:
				_set_field_name(dialog, "砂のつぶて")
			(dialog.find_child("SkillShotSpeed", true, false) as SpinBox).value = 24.0
		if _chain:
			if not _check(_press(dialog, "複製"), "孫弾を画面で作る"):
				editor.queue_free()
				return
			_alternate_child = dialog._active
			_set_field_name(dialog, "孫弾の火花")
			_select_followup(dialog, "SkillImpactFollowup", _child)
			var field_delay := dialog.find_child("SkillImpactFollowupDelay", true, false) as SpinBox
			field_delay.value = 0.15
			dialog._active = _projectile_child
			dialog._reload()
			_select_followup(dialog, "SkillImpactChild", _alternate_child)
		if not _check(_press(dialog, "技を追加", true) and _press(dialog, "追尾弾を追加"), "子弾とは別に親の追尾弾を作る"):
			editor.queue_free()
			return
	_parent = dialog._active
	var picker := dialog.find_child("SkillImpactFollowup", true, false) as OptionButton
	var delay := dialog.find_child("SkillImpactFollowupDelay", true, false) as SpinBox
	var preview := dialog.find_child("SkillPreview", true, false)
	var seek := dialog.find_child("SkillPreviewTime", true, false) as Slider
	var selected := -1
	if picker != null:
		for index in picker.item_count:
			if picker.get_item_metadata(index) == _child:
				selected = index
	if not _check(selected > 0 and delay != null and not delay.editable and seek != null,
			"作品の設置技が選べ、未選択では遅れを指定できない"):
		editor.queue_free()
		return
	picker.select(selected)
	picker.item_selected.emit(selected)
	delay.value = 0.4
	(dialog.find_child("SkillReach", true, false) as SpinBox).value = 8.0
	(dialog.find_child("SkillShotSpeed", true, false) as SpinBox).value = 30.0
	(dialog.find_child("SkillShotDistance", true, false) as SpinBox).value = 10.0
	_check(delay.editable and preview.followup_state() == {"active": 0, "pending": 0},
		"設置技を選ぶと遅れを編集でき、発射前には予約も円もない")
	seek.value = 0.35
	_check(preview.followup_state() == {"active": 0, "pending": 1}, "命中の後、発動までの待ち時間を下見")
	seek.value = 0.70
	_check(preview.followup_state() == {"active": 1, "pending": 0}, "遅れが過ぎると設置技の円を下見")
	var expiry := dialog.find_child("SkillRangeEndFollowup", true, false) as OptionButton
	var expiry_delay := dialog.find_child("SkillRangeEndFollowupDelay", true, false) as SpinBox
	var example := dialog.find_child("SkillFollowupPreview", true, false) as OptionButton
	var expiry_index := -1
	for index in expiry.item_count:
		if expiry.get_item_metadata(index) == _expiry_child:
			expiry_index = index
	if not _check(expiry_index > 0 and expiry_delay != null and not expiry_delay.editable and example != null,
			"射程切れ用には別の設置技を選べる"):
		editor.queue_free()
		return
	expiry.select(expiry_index)
	expiry.item_selected.emit(expiry_index)
	expiry_delay.value = 0.2
	example.select(1)
	example.item_selected.emit(1)
	seek.value = 0.40
	_check(preview.followup_state() == {"active": 0, "pending": 1}, "射程切れの後に予約が始まる")
	seek.value = 0.65
	_check(preview.followup_state() == {"active": 1, "pending": 0}
		and preview.impact_followup.field.radius == _expiry_radius, "射程切れの範囲と発動時刻を下見")
	if not _range_end:
		example.select(0)
		example.item_selected.emit(0)
		seek.value = 0.70
		_check(preview.followup_state() == {"active": 1, "pending": 0}
			and preview.impact_followup.field.radius != _expiry_radius, "下見を命中へ切り替えると元の設置になる")
	if _flight:
		var trail := dialog.find_child("SkillFlightFollowup", true, false) as OptionButton
		var interval := dialog.find_child("SkillFlightFollowupInterval", true, false) as SpinBox
		if not _check(trail != null and interval != null and not interval.editable, "飛行中の設置技と間隔を画面で設定できる"):
			editor.queue_free()
			return
		for index in trail.item_count:
			if trail.get_item_metadata(index) == _expiry_child:
				trail.select(index)
				trail.item_selected.emit(index)
				break
		interval.value = 0.1
		seek.value = 0.22
		_check(interval.editable and preview.flight_followup_centers() == PackedFloat32Array([3, 6]),
			"3刻みごとに弾が通った位置に円が表示される")
	if _flight_child:
		var child := dialog.find_child("SkillFlightChild", true, false) as OptionButton
		var interval := dialog.find_child("SkillFlightChildInterval", true, false) as SpinBox
		var power := dialog.find_child("SkillFlightChildPower", true, false) as SpinBox
		if not _check(child != null and interval != null and power != null, "子弾の設定が画面にそろう"):
			editor.queue_free()
			return
		for index in child.item_count:
			if child.get_item_metadata(index) == _projectile_child:
				child.select(index)
				child.item_selected.emit(index)
				break
		interval.value = 0.1
		power.value = 50.0
		if _child_options:
			var mode := dialog.find_child("SkillFlightChildMode", true, false) as OptionButton
			var candidates := dialog.find_child("SkillFlightChildCandidate", true, false) as OptionButton
			var order := dialog.find_child("SkillFlightChildOrder", true, false) as ItemList
			for index in candidates.item_count:
				if candidates.get_item_metadata(index) == _alternate_child:
					candidates.select(index)
					break
			var add := dialog.find_child("SkillFlightChildAdd", true, false) as Button
			add.pressed.emit()
			_check(order.item_count == 2, "2種類目の子弾を候補として追加する")
			var up := dialog.find_child("SkillFlightChildUp", true, false) as Button
			up.pressed.emit()
			_check(order.get_item_metadata(0) == _alternate_child and order.get_item_metadata(1) == _projectile_child,
				"候補順を画面で入れ替える")
			for mode_index in [0, 1]:
				mode.select(mode_index)
				mode.item_selected.emit(mode_index)
				seek.value = 0.16
				var result: Dictionary = preview.volley_flight_frame()
				var slots: PackedInt32Array = result.get("child_slots", PackedInt32Array())
				_check(slots.size() == 2 and slots[0] == -1 and slots[1] in [0, 1]
					and (mode_index != 0 or slots[1] == 0), "順番・抽選の下見は候補を1つ出す")
			mode.select(2)
			mode.item_selected.emit(2)
			var panel := mode.get_parent()
			while panel != null and not panel is ScrollContainer:
				panel = panel.get_parent()
			if panel is ScrollContainer:
				panel.ensure_control_visible(order)
		(dialog.find_child("SkillShotSpeed", true, false) as SpinBox).value = 15.0
		seek.value = 0.16
		var sample: Dictionary = preview.volley_flight_frame()
		var shots: PackedVector2Array = sample.get("shots", PackedVector2Array())
		if _child_options:
			_check(sample.get("child_slots", PackedInt32Array()) == PackedInt32Array([-1, 0, 1]),
				"同時発射の下見で候補全部が出る")
		else:
			_check(sample.get("children", PackedByteArray()) == PackedByteArray([0, 1])
				and shots.size() == 2 and shots[0].distance_to(shots[1]) > 0.1,
				"下見で飛行中の親弾から異なる速さの子弾が出る")
	if _field_options:
		for branch: Array in [["SkillImpactFollowup", _expiry_child, 0], ["SkillRangeEndFollowup", _child, 1]]:
			var prefix: String = branch[0]
			var add_picker := dialog.find_child(prefix + "Candidate", true, false) as OptionButton
			var add_button := dialog.find_child(prefix + "Add", true, false) as Button
			var mode := dialog.find_child(prefix + "Mode", true, false) as OptionButton
			var options := dialog.find_child(prefix + "Order", true, false) as ItemList
			var toggle := mode.get_parent().get_parent().get_child(0) as CheckButton
			toggle.button_pressed = true
			for index in add_picker.item_count:
				if add_picker.get_item_metadata(index) == branch[1]:
					add_picker.select(index)
					break
			add_button.pressed.emit()
			mode.select(2)
			mode.item_selected.emit(2)
			example.select(branch[2])
			example.item_selected.emit(branch[2])
			_check(options.item_count == 2, "発生条件ごとに2種類の設置技を登録")
			var found := false
			for frame in 36:
				seek.value = float(frame) / 30.0
				var snapshot: Dictionary = preview.volley_flight_frame()
				if snapshot.get("field_slots") == PackedInt32Array([0, 1]):
					found = true
					break
			_check(found, "選んだ発生条件の下見で全候補が出る")
			var panel: Node = options.get_parent()
			while panel != null and not panel is ScrollContainer:
				panel = panel.get_parent()
			if panel is ScrollContainer:
				panel.ensure_control_visible(options)
	if _terminal_children:
		for branch in 2:
			var prefix: String = ["SkillImpactChild", "SkillRangeEndChild"][branch]
			var add_picker := dialog.find_child(prefix + "Candidate", true, false) as OptionButton
			var add_button := dialog.find_child(prefix + "Add", true, false) as Button
			var mode := dialog.find_child(prefix + "Mode", true, false) as OptionButton
			var list := dialog.find_child(prefix + "Order", true, false) as ItemList
			var toggle := mode.get_parent().get_parent().get_child(0) as CheckButton
			toggle.button_pressed = true
			for candidate: String in [_projectile_child, _alternate_child]:
				for index in add_picker.item_count:
					if add_picker.get_item_metadata(index) == candidate:
						add_picker.select(index)
						add_button.pressed.emit()
						break
			mode.select(2)
			mode.item_selected.emit(2)
			_check(list.item_count == 2, "終点ごとに追尾子弾の候補を画面で登録")
			example.select(branch)
			example.item_selected.emit(branch)
			var observed := false
			for frame in 40:
				seek.value = float(frame) / 30.0
				var snapshot: Dictionary = preview.volley_flight_frame()
				var first_slot := (branch + 1) * 8
				if snapshot.get("child_slots") == PackedInt32Array([first_slot, first_slot + 1]):
					observed = true
					break
			_check(observed, "発生条件を切り替えると対応する追尾子弾の下見が出る")
			var panel: Node = list.get_parent()
			while panel != null and not panel is ScrollContainer:
				panel = panel.get_parent()
			if panel is ScrollContainer:
				await process_frame
				panel.ensure_control_visible(list)
	if _mixed:
		var open := dialog.find_child("SkillMixedOpen", true, false) as CheckButton
		var branch := dialog.find_child("SkillMixedBranch", true, false) as OptionButton
		open.button_pressed = true
		for channel in 2:
			branch.select(channel)
			branch.item_selected.emit(channel)
			var prefix: String = ["SkillMixedImpact", "SkillMixedExpiry"][channel]
			var picker_add := dialog.find_child(prefix + "Candidate", true, false) as OptionButton
			var add := dialog.find_child(prefix + "Add", true, false) as Button
			var mode := dialog.find_child(prefix + "Mode", true, false) as OptionButton
			var options := dialog.find_child(prefix + "Order", true, false) as ItemList
			for id: String in [_child if channel == 0 else _expiry_child, _projectile_child]:
				for index in picker_add.item_count:
					if picker_add.get_item_metadata(index) == id:
						picker_add.select(index)
						add.pressed.emit()
						break
			mode.select(2)
			mode.item_selected.emit(2)
			_check(options.item_count == 2, "同じ一覧に設置技と追尾子弾を登録した")
			example.select(channel)
			example.item_selected.emit(channel)
			var found := false
			for frame in 40:
				seek.value = float(frame) / 30.0
				var snapshot: Dictionary = preview.volley_flight_frame()
				if snapshot.get("field_slots") == PackedInt32Array([0]) \
						and snapshot.get("child_slots") == PackedInt32Array([8 * (channel + 1)]):
					found = true
					break
			_check(found, "下見で設置技と子弾が同じ刻みに出る")
			var panel: Node = options.get_parent()
			while panel != null and not panel is ScrollContainer:
				panel = panel.get_parent()
			if panel is ScrollContainer:
				await process_frame
				panel.ensure_control_visible(options)
	if _chain:
		_select_followup(dialog, "SkillRangeEndChild", _projectile_child)
		var chain_toggle := dialog.find_child("SkillContinueHomingChain", true, false) as CheckButton
		chain_toggle.button_pressed = true
		example.select(1)
		example.item_selected.emit(1)
		var has_grandchild := false
		var has_field := false
		for frame in 70:
			seek.value = float(frame) / 30.0 + 0.005
			var snapshot: Dictionary = preview.volley_flight_frame()
			has_grandchild = has_grandchild or 1 in snapshot.get("chain_shots", PackedInt32Array())
			has_field = has_field or 0 in snapshot.get("chain_fields", PackedInt32Array())
			if has_field:
				break
		_check(has_grandchild and has_field, "下見で子弾、孫弾、設置技の順に表示する")
		var panel: Node = chain_toggle.get_parent()
		while panel != null and not panel is ScrollContainer:
			panel = panel.get_parent()
		if panel is ScrollContainer:
			await process_frame
			panel.ensure_control_visible(chain_toggle)
	var capture := OS.get_environment("VAHREN_FOLLOWUP_CAPTURE")
	if not capture.is_empty():
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "1920×1080の制作画面を撮影")
	seek.value = 0.0
	if _field_options or _mixed or _chain:
		_check(preview.volley_flight_frame().fields.is_empty(), "下見を戻すと設置候補も消える")
	else:
		_check(preview.followup_state() == {"active": 0, "pending": 0}, "下見を戻すと発動状態も戻る")
	var distance := dialog.find_child("SkillShotDistance", true, false) as SpinBox
	distance.value = 2.0
	example.select(0)
	example.item_selected.emit(0)
	seek.value = 0.60
	if not _field_options and not _mixed and not _chain:
		_check(preview.followup_state() == {"active": 1, "pending": 0},
			"射程より飛距離が短くても、命中する例は弾が届く位置で下見できる")
	if not _range_end:
		distance.value = 10.0
	if _flight or _flight_child:
		(dialog.find_child("SkillShotSpeed", true, false) as SpinBox).value = 15.0
	if _field_options:
		dialog._reload()
		var restored_delay := dialog.find_child("SkillImpactFollowupDelay", true, false) as SpinBox
		var restored_interval := dialog.find_child("SkillRangeEndFollowupDelay", true, false) as SpinBox
		_check(restored_delay.editable and restored_interval.editable, "候補を登録した技を開き直してすぐに遅れを編集できる")
	var parent: Dictionary = editor.doc.data.battle_skills[_parent]
	var label: String = parent.name
	parent.name = ""
	dialog._delete_skill(_child)
	_check(editor.doc.data.battle_skills.has(_child), "参照している技の名前が空でも設置技を削除できない")
	parent.name = label
	var captain: Dictionary = editor.doc.data.persons.filter(func(person: Dictionary) -> bool: return person.id == "pilot")[0]
	_check(_press(dialog, "選んだ人材に割り当てる") and captain.get("battle_skill") == _parent,
		"制作画面で実際に出撃するイサへ追尾弾を割り当てる")
	_authored_work = editor.doc.data.duplicate(true)
	editor.queue_free()
	await process_frame


func _author_ground_expiry(editor: Node, dialog: Window) -> void:
	_set_field_name(dialog, "残り火")
	if not _check(_press(dialog, "技を追加", true) and _press(dialog, "追尾弾を追加"), "消えた後の追尾弾を画面で追加"):
		editor.queue_free()
		return
	_projectile_child = dialog._active
	_set_field_name(dialog, "火のつぶて")
	dialog._active = _child
	dialog._reload()
	_parent = _child
	_set_field_name(dialog, "はじめの焚き火")
	(dialog.find_child("SkillGroundInterval", true, false) as SpinBox).value = 0.1
	(dialog.find_child("SkillGroundDuration", true, false) as SpinBox).value = 0.2
	_select_followup(dialog, "SkillGroundExpiry", _expiry_child)
	var add := dialog.find_child("SkillGroundExpiryAdd", true, false) as Button
	var picker := dialog.find_child("SkillGroundExpiryCandidate", true, false) as OptionButton
	for index in picker.item_count:
		if picker.get_item_metadata(index) == _projectile_child:
			picker.select(index)
			add.pressed.emit()
			break
	var mode := dialog.find_child("SkillGroundExpiryMode", true, false) as OptionButton
	mode.select(2)
	mode.item_selected.emit(2)
	if _expiry_from_homing:
		if not _check(_press(dialog, "技を追加", true) and _press(dialog, "追尾弾を追加"), "設置技を置く追尾弾を作る"):
			editor.queue_free()
			return
		_parent = dialog._active
		_set_field_name(dialog, "焚き火の種")
		_select_followup(dialog, "SkillImpactFollowup", _child)
		var example := dialog.find_child("SkillFollowupPreview", true, false) as OptionButton
		example.select(0)
		example.item_selected.emit(0)
	var preview := dialog.find_child("SkillPreview", true, false)
	var seek := dialog.find_child("SkillPreviewTime", true, false) as Slider
	var found := false
	var shot_seen := false
	for frame in 90:
		seek.value = float(frame) / 30.0 + 0.005
		var snapshot: Dictionary = preview.volley_flight_frame()
		shot_seen = shot_seen or 1 in snapshot.get("chain_shots", PackedInt32Array())
		if 0 in snapshot.get("chain_fields", PackedInt32Array()):
			found = true
			break
	_check(found and shot_seen, "下見で最初の設置が消えた後、残り火と追尾弾が出る")
	var capture := OS.get_environment("VAHREN_FOLLOWUP_CAPTURE")
	if not capture.is_empty():
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "消えたときの候補一覧と下見を撮影")
	var captain: Dictionary = editor.doc.data.persons.filter(func(person: Dictionary) -> bool: return person.id == "pilot")[0]
	_check(_press(dialog, "選んだ人材に割り当てる") and captain.get("battle_skill") == _parent,
		"制作した設置技を出撃する人材に割り当てる")
	_authored_work = editor.doc.data.duplicate(true)
	editor.queue_free()
	await process_frame


func _set_field_name(dialog: Window, title: String) -> void:
	var label := dialog.find_child("SkillName", true, false) as LineEdit
	label.text = title
	label.text_changed.emit(title)


func _select_followup(dialog: Window, field: String, id: String) -> void:
	var choice := dialog.find_child(field, true, false) as OptionButton
	for index in choice.item_count:
		if choice.get_item_metadata(index) == id:
			choice.select(index)
			choice.item_selected.emit(index)
			break


func _install_fixture(game: Node) -> bool:
	var work := _authored_work.duplicate(true)
	# 出撃画面の試験では行動順のばらつきで先攻が変わらないようにする。
	for faction: Dictionary in work.factions:
		if faction.id == "blue":
			faction.initiative = 100
	var tile_map := Map.blank_dict(16, 12)
	tile_map.deploy = [
		{"name": "西", "role": "attack", "dir": "west", "rect": [[2, 5], [3, 7]]},
		{"name": "東", "role": "defend", "rect": [[7, 5], [8, 7]]},
	]
	var file := FileAccess.open(MAP_FILE, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(Map.dict_to_text(tile_map))
	file.close()
	for base: Dictionary in work.bases:
		if base.id == "workshop_city":
			base.maps = {"default": ProjectSettings.globalize_path(MAP_FILE)}
			base.battle_gimmicks = []
	var defs: Dictionary = Loader.load_json("res://data/units.json")
	work.unit_defs = {
		"followup_archer": defs.archer.merged({"speed": 0.0, "atk": 32, "cooldown": 8.0}, true),
		"followup_guard": defs.soldier.merged({"speed": 0.0, "hp": 260, "atk": 0, "def": 0}, true),
	}
	for person: Dictionary in work.persons:
		if person.id == "pilot":
			person.leader = "followup_archer"
			person.troops = 0
		elif person.id == "keeper":
			person.leader = "followup_guard"
			person.troops = 0
	var writer := Authoring.new()
	writer.begin_trial_edit(work, {})
	if writer.export_portable(_folder) != OK:
		print(writer.problem)
		return false
	var scenario_path := _folder.path_join(SCENARIO_FILE)
	var receiver := Authoring.new()
	if receiver.open(scenario_path) != OK:
		print(receiver.problem)
		return false
	game._workshop_scenario = receiver.data
	game._workshop_portable_work = BundleAssets.portable_identity(scenario_path)
	var parent: Dictionary = receiver.data.battle_skills[_parent]
	if _ground_expiry:
		var field: Dictionary = receiver.data.battle_skills[_child]
		return field.get("field_expiry_followup") == {"skills": [_expiry_child, _projectile_child], "mode": "together", "power": 0.5} \
			and (not _expiry_from_homing or parent.get("impact_followup", {}).get("skill") == _child)
	var expected_child := {"skill": _projectile_child, "interval": 0.1, "power": 0.5}
	if _child_options:
		expected_child = {"skills": [_alternate_child, _projectile_child], "mode": "together", "interval": 0.1, "power": 0.5}
	var expected_hit := {"skill": _child, "delay": 0.4}
	var expected_expiry := {"skill": _expiry_child, "delay": 0.2}
	if _field_options:
		expected_hit = {"skills": [_child, _expiry_child], "delay": 0.4, "mode": "together"}
		expected_expiry = {"skills": [_expiry_child, _child], "delay": 0.2, "mode": "together"}
	if _chain:
		_check(parent.get("continue_homing_chain") == true
			and parent.range_end_child_followup.skills == [_projectile_child]
			and receiver.data.battle_skills[_projectile_child].impact_child_followup.skills == [_alternate_child]
			and receiver.data.battle_skills[_alternate_child].impact_followup.skill == _child,
			"作品を保存して開き直すと、子弾の先をたどれる")
	return parent.impact_followup == expected_hit \
		and parent.range_end_followup == expected_expiry \
		and (not _flight or parent.flight_followup == {"skill": _expiry_child, "interval": 0.1}) \
		and (not _flight_child or parent.flight_child_followup == expected_child) \
		and (not _terminal_children or (parent.impact_child_followup == _expected_terminal_children() \
			and parent.range_end_child_followup == _expected_terminal_children())) \
		and (not _mixed or parent.get("mixed_followup") == {
			"impact": {"skills": [_child, _projectile_child], "power": 0.5, "mode": "together"},
			"range_end": {"skills": [_expiry_child, _projectile_child], "power": 0.5, "mode": "together"}})


func _expected_terminal_children() -> Dictionary:
	return {"skills": [_projectile_child, _alternate_child], "power": 0.5, "mode": "together"}


func _begin() -> void:
	var game := await _title()
	if not _check(_press(game.dialog, "水路の街の見本を遊ぶ") and _install_fixture(game)
			and _press(game.dialog, "渡し場の評議会　（", true), "保存した作品をタイトルから選ぶ"):
		return
	var story: Control = game._story_view
	story._advance()
	story._advance()
	if not _check(_press(story._footer, "街へ進む") and _press(story._footer, "戦略地図へ"), "作品の会話から戦略地図へ"):
		return
	await process_frame
	game.on_map_click(game.base_pos("workshop_west"), MOUSE_BUTTON_LEFT)
	for row in game.person_list.item_count:
		if game.person_list.get_item_metadata(row) == "pilot":
			game.person_list.select(row)
			game.person_list.item_selected.emit(row)
			break
	await process_frame
	var attack: Button = game.buttons["attack"]
	var launched: bool = game.selected_base == "workshop_west" and not attack.disabled
	if launched:
		attack.pressed.emit()
		launched = game.mode == "attack" and "pilot" in game.picked
	if not launched:
		print("出撃直前の状態 ", game.selected_base, " / ", game._my_selected(), " / ", game.mode,
			" / dialog=", game.dialog != null, " / disabled=", attack.disabled)
	if not _check(launched, "作品で技を使う人材が出撃する"):
		return
	game.on_map_click(game.base_pos("workshop_city"), MOUSE_BUTTON_LEFT)
	await process_frame
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "通常の戦闘を開始する"):
		return
	await scene_changed
	var battle := current_scene
	battle.paused = true
	battle.sim.set_auto(0, true)
	var seen_flight := false
	var saw_trail := false
	for step in 280:
		battle.sim.step()
		battle.view.on_step()
		if _ground_expiry and not battle.sim.native.get_ground_fields().is_empty():
			_landing = battle.sim.tick
			break
		if (_mixed or _chain) and not battle.sim.native.get_homing_shots().is_empty():
			_landing = battle.sim.tick
			break
		if _flight:
			saw_trail = saw_trail or 2 in battle.sim.native.get_ground_field_channels()
		if _range_end:
			var flying: bool = not battle.sim.native.get_homing_shots().is_empty()
			if _flight_child or _terminal_children:
				flying = 0 in battle.sim.native.get_homing_shot_children()
			if seen_flight and not flying:
				_landing = battle.sim.tick
				break
			seen_flight = flying
			continue
		var events: PackedFloat32Array = battle.sim.native.get_events()
		for row in range(0, events.size(), 5):
			if int(events[row]) == 0 and int(events[row + 1]) == battle.sim.squad_leader[0] \
					and (int(events[row + 3]) & (FollowupSim.HIT_IMPACT_FIELD | FollowupSim.HIT_SECONDARY | FollowupSim.HIT_HOMING_CHILD)) == 0:
				_landing = battle.sim.tick
				break
		if _landing >= 0:
			break
	if _flight:
		_check(saw_trail, "通常戦闘で飛行中に別の円が出た")
	if not _check(_landing > 0 and (_ground_expiry or _terminal_fields(battle).is_empty()),
			"混在候補の親弾が飛行中の刻みを選ぶ" if _mixed or _chain else "通常戦闘で弾が消え、設置技がまだ出ていない刻みを選ぶ"):
		return
	if not _flight and not _ground_expiry:
		_check(battle.view._ground_skill_particles != null and battle.view._ground_skill_particles.plays.is_empty(),
			"親の直撃で子の粒子を先に出さない")
	_key(KEY_F5)
	var saved: Dictionary = Loader.load_json(_bridge.save_path(0))
	_check(int(saved.get("active_battle", {}).get("tick", -1)) == _landing, "親弾の飛行中に通常のF5で保存" if _mixed or _chain else "飛行終了直後の予約を通常のF5で保存")
	if not _check(_press(battle, "保存してタイトルへ"), "通常の操作で戦闘を中断する"):
		return
	await scene_changed


func _resume() -> void:
	var game := await _title()
	if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true)
			and _press(game.dialog, "作品ファイルを選ぶ…"), "通常ロードで移設先の作品を要求される"):
		return
	var picker := _last_file(game)
	if not _check(picker != null, "移設した作品を選べる"):
		return
	picker.file_selected.emit(ProjectSettings.globalize_path(MOVED.path_join(SCENARIO_FILE)))
	await process_frame
	if not _check(current_scene != game and current_scene.sim.tick == _landing, "移設先から正しい刻みで再開"):
		return
	var battle := current_scene
	var reference: Object = ClassDB.instantiate("BattleNative")
	if not _check(reference.restore_checkpoint(battle.sim.native.capture_checkpoint()), "同じ予約を描画なしの戦闘にも復元"):
		return
	if _ground_expiry:
		_check_ground_expiry_resume(battle, reference)
		return
	if _chain:
		_check_chain_resume(battle, reference)
		return
	if _mixed:
		_check_mixed_resume(battle, reference)
		return
	var visible := PackedInt32Array()
	var child_hit := false
	var child_slots := {}
	var correct := true
	var same := true
	var placed_particle := false
	var hit_particle := false
	var enemies_in_field := 0
	var delay_ticks := 6 if _range_end else 12
	for delta in range(1, delay_ticks + 3):
		battle.sim.step()
		battle.view.on_step()
		reference.step()
		if _flight_child or _terminal_children:
			var events: PackedFloat32Array = battle.sim.native.get_events()
			for row in range(0, events.size(), 5):
				if int(events[row]) == 0 and (int(events[row + 3]) & FollowupSim.HIT_HOMING_CHILD) != 0:
					child_hit = true
					child_slots[FollowupSim.homing_child_slot(int(events[row + 3]))] = true
		same = same and reference.checksum() == battle.sim.checksum() and reference.get_events() == battle.sim.native.get_events()
		var fields := _terminal_fields(battle)
		if not fields.is_empty():
			visible.append(delta)
			if _field_options:
				var slots: PackedInt32Array = battle.sim.native.get_ground_field_slots()
				correct = correct and slots == PackedInt32Array([0, 1]) and fields.size() == 14 \
					and ((fields[3] == _expiry_radius) == _range_end) and fields[3] != fields[10]
			else:
				correct = correct and fields.size() == 7 and ((fields[3] == _expiry_radius) == _range_end)
		if delta == delay_ticks and battle.view._ground_skill_particles != null:
			var phases: Array = battle.view._ground_skill_particles.plays.map(func(play: Dictionary) -> String: return play.phase)
			placed_particle = "place" in phases
			hit_particle = "hit" in phases
			if fields.size() >= 7:
				var center := Vector2(fields[1], fields[2])
				var positions: PackedVector2Array = battle.sim.native.get_positions()
				for index in positions.size():
					if battle.sim.team[index] != battle.sim.team[int(fields[0])] \
							and positions[index].distance_to(center) <= fields[3] + 0.35:
						enemies_in_field += 1
	_check(correct and visible == PackedInt32Array([delay_ticks, delay_ticks + 1, delay_ticks + 2]),
		"設定した刻みから選んだ円が描かれ、保留分は一度だけ発動する")
	if _expiry_with_hit:
		_check(placed_particle and hit_particle and enemies_in_field > 0,
			"射程切れの円が敵に当たると、設置粒子と命中粒子が出る")
	elif _range_end:
		_check(placed_particle and not hit_particle and enemies_in_field == 0,
			"空の場所に設置粒子が出て、命中粒子は出ない")
	else:
		_check(placed_particle and hit_particle, "子の設置技で選んだ粒子が発動とともに出る")
	if _flight_child:
		_check(child_hit, "親弾が消えた後、移設先で保存から再開して子弾が命中する")
	if _child_options:
		_check(child_slots.has(0) and child_slots.has(1), "出撃と再開後に両方の候補が実際に命中する")
	if _terminal_children:
		var first_slot := 16 if _range_end else 8
		_check(child_slots.has(first_slot) and child_slots.has(first_slot + 1),
			"通常出撃から保存・再開すると、終点に割り当てた両方の子弾が命中する")
	_check(same, "描画と粒子の有無で命中と発動順が変わらない")


func _check_mixed_resume(battle: Node, reference: Object) -> void:
	var together := false
	var child_hit := false
	var same := true
	var slot := 16 if _range_end else 8
	for frame in 35:
		battle.sim.step()
		battle.view.on_step()
		reference.step()
		var native: Object = battle.sim.native
		together = together or (0 in native.get_ground_field_slots() and slot in native.get_homing_child_slots())
		var events: PackedFloat32Array = native.get_events()
		for offset in range(0, events.size(), 5):
			var flags := int(events[offset + 3])
			child_hit = child_hit or (int(events[offset]) == 0 and flags & FollowupSim.HIT_HOMING_CHILD
				and FollowupSim.homing_child_slot(flags) == slot)
		same = same and reference.checksum() == battle.sim.checksum() and reference.get_events() == events
	_check(together and child_hit, "保存・移設後の通常戦闘で設置と子弾が同時に出て、子弾が命中する")
	_check(same, "描画と粒子の有無で混在候補の発生と結果が変わらない")


func _check_chain_resume(battle: Node, reference: Object) -> void:
	var child_seen := false
	var grandchild_seen := false
	var field_seen := false
	var same := true
	for frame in 70:
		battle.sim.step()
		battle.view.on_step()
		reference.step()
		var native: Object = battle.sim.native
		child_seen = child_seen or 16 in native.get_homing_child_slots()
		grandchild_seen = grandchild_seen or (child_seen and 1 in native.get_homing_chain_slots())
		field_seen = field_seen or (grandchild_seen and 0 in native.get_ground_field_chain_slots())
		same = same and reference.checksum() == battle.sim.checksum() and reference.get_events() == native.get_events()
		if field_seen:
			break
	_check(child_seen and grandchild_seen and field_seen, "移設した作品を再開すると子弾、孫弾、設置技の順に出る")
	_check(same, "実画面と描画なしの戦闘は連鎖を同じ順番で処理する")


func _check_ground_expiry_resume(battle: Node, reference: Object) -> void:
	var next_field := false
	var shot_seen := false
	var child_hit := false
	var same := true
	for frame in 24:
		battle.sim.step()
		battle.view.on_step()
		reference.step()
		var native: Object = battle.sim.native
		next_field = next_field or 0 in native.get_ground_field_chain_slots()
		shot_seen = shot_seen or 1 in native.get_homing_chain_slots()
		var events: PackedFloat32Array = native.get_events()
		for offset in range(0, events.size(), 5):
			var flags := int(events[offset + 3])
			child_hit = child_hit or (int(events[offset]) == 0 and FollowupSim.homing_chain_slot(flags) == 1)
		same = same and reference.checksum() == battle.sim.checksum() and reference.get_events() == events
	_check(next_field and shot_seen and child_hit, "移設と保存再開の後で設置技と追尾弾が発生し、命中する")
	_check(same, "描画の有無で自然に消える設置技の派生結果が変わらない")


func _terminal_fields(battle: Node) -> PackedFloat32Array:
	var fields: PackedFloat32Array = battle.sim.native.get_ground_fields()
	if not _flight:
		return fields
	var channels: PackedByteArray = battle.sim.native.get_ground_field_channels()
	var terminal := PackedFloat32Array()
	for index in channels.size():
		if channels[index] != 2:
			terminal.append_array(fields.slice(index * 7, (index + 1) * 7))
	return terminal
