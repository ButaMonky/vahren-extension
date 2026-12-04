# 四隅と九点ピンの動きをボーン画面で作り、作品を移して通常戦闘で下見する。
extends "res://tests/check_unit_roster_editor.gd"

const Maker := preload("res://scripts/editor/motion_maker.gd")
const Motion := preload("res://scripts/motion_rig.gd")
const BattleView := preload("res://scripts/rig_battle_view.gd")
const StrategyBattle := preload("res://scripts/strategy/strategy_battle.gd")
const COLOR_ART := [Color("#da318f"), Color("#f19524"), Color("#3ed96b"), Color("#55ade9")]
const TARGET := "workshop_city"


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://deform-battle-%d" % Time.get_ticks_usec())
	var source := folder.path_join("source")
	DirAccess.make_dir_recursive_absolute(source)
	var motion := source.path_join("旗と飾り.json")
	if await _author_motion(source, motion):
		await _package_and_start(folder, motion)
	_finish()


func _author_motion(source: String, motion: String) -> bool:
	change_scene_to_file("res://scenes/editor.tscn")
	await scene_changed
	var map_editor := current_scene
	map_editor.set_mode("motion_maker")
	await process_frame
	var maker: Maker = map_editor.motion_maker
	maker._new_draft()
	if not _check(_press_label(maker, "＋ 骨"), "ボーンの制作画面で変形用の骨を足す"):
		return false
	var pull := maker.bone_id
	var rest := Vector2(maker.draft.bones[1].x, maker.draft.bones[1].y)
	for slot in [0, 1]:
		var files := []
		for face in [0, 1]:
			var image := Image.create_empty(36, 20, false, Image.FORMAT_RGBA8)
			if slot == 0:
				image.fill(COLOR_ART[face])
			else:
				image.fill(Color("#252a44"))
				image.fill_rect(Rect2i(13, 5, 10, 10), COLOR_ART[slot * 2 + face])
			var png := source.path_join("旗%d_%d.png" % [slot, face])
			if not _check(image.save_png(png) == OK, "変形を見るための独自PNGを保存"):
				return false
			files.append(png)
		maker.bone_id = "root"
		if not _check(_press_label(maker, "＋ PNG"), "ボーン画面から手前のPNGを取り込む"):
			return false
		var import := _file_dialog(maker)
		if not _check(import != null, "手前のPNGを選ぶ窓を開く"):
			return false
		import.files_selected.emit(PackedStringArray([files[0]]))
		var height := _number_row(maker._inspector, "ずれ Y（px）")
		if not _check(height != null, "絵を足元から離して二つの変形を見分ける"):
			return false
		height.value = -66 if slot == 0 else -32
		var far := maker.find_child("MotionPartReplaceFar", true, false) as Button
		if not _check(far != null, "手前と別に奥の画像を選べる"):
			return false
		far.pressed.emit()
		var picker := _file_dialog(maker)
		if not _check(picker != null, "奥のPNGを選ぶ窓を開く"):
			return false
		picker.file_selected.emit(files[1])
		var anchor := maker.find_child("MotionPartAnchorDialog", true, false) as ConfirmationDialog
		if not _check(anchor != null, "奥のPNGの支点を確認できる"):
			return false
		anchor.confirmed.emit()
		await process_frame
		var setting := "MotionWarp" if slot == 0 else "MotionMesh"
		var toggle := maker.find_child(setting + "Enabled", true, false) as CheckButton
		if not _check(toggle != null, "四隅または九点ピンの変形を有効にする"):
			return false
		toggle.button_pressed = true
		await process_frame
		var pin := maker.find_child(setting + ("Corner" if slot == 0 else "Pin"), true, false) as OptionButton
		if not _check(pin != null, "動かす角または中央ピンを選ぶ"):
			return false
		pin.select(1 if slot == 0 else 4)
		pin.item_selected.emit(pin.selected)
		var bone := maker.find_child(setting + "Bone", true, false) as OptionButton
		if not _check(bone != null and _pick(bone, pull), "角と中央ピンを同じ骨に結ぶ"):
			return false
	maker._change_phase("motion")
	maker._select_clip("idle")
	maker.select_handle("bone", pull)
	for lane: String in ["x", "y"]:
		maker.select_property(lane)
		var value := rest.x if lane == "x" else rest.y
		var shift := 28.0 if lane == "x" else -7.0
		for at: float in [0.0, 0.5, 1.0]:
			maker.seek(at)
			if not _check(_press_label(maker, "再生位置にキーを追加"), "ボーンの移動キーを時刻に追加する"):
				return false
			var field := _number_row(maker._inspector, "値")
			if not _check(field != null, "選んだキーの移動量を入力できる"):
				return false
			field.value = value + shift if at == 0.5 else value
	maker.seek(0.0)
	var start := _deformation(maker.current_pose())
	maker.seek(0.5)
	var middle := _deformation(maker.current_pose())
	maker.seek(0.0)
	_check(_moving(start, middle) and _deformation(maker.current_pose()) == start,
		"角と中央ピンだけが動き、巻き戻すと元の形に戻る")
	var before := {}
	for face: String in ["near", "far"]:
		maker._change_facing(face)
		maker.seek(0.5)
		before[face] = _deformation(maker.current_pose())
	if not _check(_press_label(maker, "名前を付けて保存…"), "ボーン画面のボタンから動きを保存する"):
		return false
	var save := _file_dialog(maker)
	if not _check(save != null, "動きの保存先を選ぶ窓を開く"):
		return false
	save.file_selected.emit(motion)
	var saved := Motion.load_file(motion)
	var same := not saved.is_empty()
	for face: String in before:
		if same:
			same = _deformation(Motion.sample(saved, "idle", 0.5, face)) == before[face]
	_check(same, "保存して開き直しても、手前と奥の変形位置を保つ")
	return same


func _number_row(owner: Control, caption: String) -> SpinBox:
	for label: Label in owner.find_children("*", "Label", true, false):
		if label.text == caption:
			for field: Node in label.get_parent().get_children():
				if field is SpinBox:
					return field
	return null


func _deformation(pose: Dictionary) -> Array:
	var size := Vector2(36, 20)
	return [Motion.corner_positions(pose.parts[0], size), Motion.mesh_positions(pose.parts[1], size)]


func _moving(start: Array, middle: Array) -> bool:
	return (middle[0][1] - start[0][1]).is_equal_approx(Vector2(28, -7)) and middle[0][0] == start[0][0] \
		and (middle[1][4] - start[1][4]).is_equal_approx(Vector2(28, -7)) and middle[1][0] == start[1][0]


func _package_and_start(folder: String, motion: String) -> void:
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	game._open_city_workshop()
	game._open_strategy_workshop()
	var editor := game.get_child(game.get_child_count() - 1) as Editor
	editor.doc.data.intro_events.clear()
	editor.doc.data.events.clear()
	for spot: Dictionary in editor.doc.data.bases:
		if spot.id == TARGET:
			spot.maps.default = "maps/st_field.json"
			spot.erase("battle_gimmicks")
	for person: Dictionary in editor.doc.data.persons:
		person.troops = 0
	if not _check(_press_label(editor, "兵種と配属…"), "戦略の作者画面で兵種と配属を開く"):
		return
	var window := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	var kinds := window.find_child("UnitRosterKind", true, false) as ItemList
	if not _check(kinds != null and _pick(kinds, "soldier")
			and _press_label(window, "複製して作る"), "内蔵歩兵を複製して作品の兵種を作る"):
		return
	var id: String = kinds.get_item_metadata(kinds.get_selected_items()[0])
	var name_field := window.find_child("UnitName", true, false) as LineEdit
	name_field.text = "渡り旗の番兵"
	name_field.text_changed.emit(name_field.text)
	var choose := window.find_child("UnitMotionChoose", true, false) as Button
	choose.pressed.emit()
	var picker := _file_dialog(window)
	if not _check(picker != null, "兵種の動きのファイルを指定する"):
		return
	picker.file_selected.emit(motion)
	var people := window.find_child("RosterPerson", true, false) as OptionButton
	for person: String in ["pilot", "keeper"]:
		if not _check(people != null and _pick(people, person), "試す部隊の人材を選ぶ"):
			return
		var leader := window.find_child("RosterLeader", true, false) as OptionButton
		if not _check(leader != null and _pick(leader, id), "作者が両陣営の隊長を同じ作品の兵種にする"):
			return
	window.get_ok_button().pressed.emit()
	await process_frame
	var draft := folder.path_join("source/章.json")
	editor._save(draft)
	editor._load(draft)
	var unit: Dictionary = editor.doc.data.unit_defs[id]
	if not _check(unit.motion == motion, "戦略作品を保存して開き直しても動きの割り当てが残る"):
		return
	var exported := folder.path_join("送り出す作品")
	var moved := folder.path_join("受け取った作品")
	if not _check(editor.doc.export_portable(exported) == OK
			and DirAccess.rename_absolute(exported, moved) == OK
			and DirAccess.rename_absolute(motion.get_base_dir(), folder.path_join("参照しない元素材")) == OK
			and not FileAccess.file_exists(motion), "作品と素材を同梱し、元の割り当て先を参照できない場所へ移す"):
		return
	var received := moved.path_join(Editor.Document.Assets.FILE_NAME)
	editor._load(received)
	if not _check(editor.doc.data.unit_defs[id].motion.begins_with(moved + "/"), "移設先の作品に同梱した動きが割り当たる"):
		return
	editor._play()
	await process_frame
	game._start_new("blue")
	var attack: Dictionary = game.core.make_attack(["pilot"], TARGET)
	attack.seed = 662
	var stage := StrategyBattle.build_stage(game.core, attack, "attack")
	if not _check(stage.unit_defs[id].motion.begins_with(moved + "/")
			and stage.squads.size() == 2 and stage.squads.all(func(squad: Dictionary) -> bool: return squad.leader == id),
			"通常の出撃に移設した兵種と両隊長を渡す"):
		return
	game._open_battle_dialog(attack, "attack")
	if not _check(_press_label(game.dialog, "戦う（戦闘画面へ）"), "通常の出撃画面から戦場へ進む"):
		return
	await scene_changed
	var battle := current_scene
	battle.paused = true
	battle.set_process(false)
	await _check_battle(battle, moved)


func _check_battle(battle, moved: String) -> void:
	var sim = battle.sim
	var expected := {}
	for unit in sim.n:
		var rig: Dictionary = sim.motion_rigs.get(sim.utype[unit], {})
		if String(rig.get("path", "")).begins_with(moved + "/"):
			expected[BattleView.pose_facing(sim.facing[unit])] = unit
			_check(_moving(_deformation(Motion.sample(rig.data, "idle", 0.0)),
				_deformation(Motion.sample(rig.data, "idle", 0.5))), "戦場が移設した四隅・九点ピンの時間変化を読む")
	if not _check(expected.has("near") and expected.has("far"), "実際の配置で手前と奥の部隊を表示する"):
		return
	if DisplayServer.get_name() == "headless":
		return
	var view = battle.view
	var near: Vector2 = view.foot_of(expected.near)
	var far: Vector2 = view.foot_of(expected.far)
	battle.camera.position = (near + far) / 2.0 - Vector2(0, 30)
	battle.camera.zoom = Vector2(2.0, 2.0)
	battle.camera.force_update_scroll()
	view.cull_rect = Rect2(battle.camera.position - Vector2(1500, 1000), Vector2(3000, 2000))
	battle.minimap.hide()
	battle.hud.hide()
	battle.end_label.hide()
	var start := await _picture(view, 0.0)
	var middle := await _picture(view, 0.5)
	for face in 2:
		var foot := near if face == 0 else far
		var a := _colored_bounds(start, view, foot, COLOR_ART[face])
		var b := _colored_bounds(middle, view, foot, COLOR_ART[face])
		var c := _colored_bounds(start, view, foot, COLOR_ART[2 + face])
		var d := _colored_bounds(middle, view, foot, COLOR_ART[2 + face])
		_check(a.has_area() and b.has_area() and b != a and b.size.x > a.size.x,
			"戦闘の手前・奥それぞれに、四隅で広がった別色のPNGが見える")
		_check(c.has_area() and d.has_area() and d != c,
			"戦闘の手前・奥それぞれに、中央ピンで動いた別色の目印が見える")


func _picture(view, delta: float) -> Image:
	view.advance(delta)
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _colored_bounds(image: Image, view, foot: Vector2, color: Color) -> Rect2i:
	var at := Vector2i(view.get_canvas_transform() * foot)
	var region := Rect2i(at - Vector2i(125, 200), Vector2i(250, 206)).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	var result := Rect2i()
	for y in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var pixel := image.get_pixel(x, y)
			if absf(pixel.r - color.r) + absf(pixel.g - color.g) + absf(pixel.b - color.b) < 0.08:
				var point := Rect2i(x, y, 1, 1)
				result = result.merge(point) if result.has_area() else point
	return result


func _finish() -> void:
	print("変形した兵種を戦闘で下見　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))
