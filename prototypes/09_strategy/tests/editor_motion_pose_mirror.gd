# 回転した親を含む腕と脚の組を、動きの画面で指定して反対側へ写す。
extends "res://tests/editor_motion_foot_lock.gd"

const MOMENT := 0.4
const PAIRS := [["arm_l", "arm_r"], ["hand_l", "hand_r"], ["leg_l", "leg_r"]]


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var editor: Node = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	await _settle()
	if is_instance_valid(editor.autosave.recovery):
		editor.autosave.recovery.get_ok_button().pressed.emit()
	editor.set_mode("motion_maker")
	await _settle()
	var path := "user://motion-mirror-%d.json" % Time.get_ticks_usec()
	await _check_mirror(editor.motion_maker, path)
	editor.queue_free()
	await _settle()
	DirAccess.remove_absolute(path)
	print("左右の姿勢を写す　成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng > 0))


func _check_mirror(maker: Maker, path: String) -> void:
	maker._set_document(_figure(), "", false)
	var dialog_button := _button(maker, "MotionMirrorPairs")
	_verify("組み立ての画面から左右の骨の組を指定できる", dialog_button != null and dialog_button.is_visible_in_tree())
	if dialog_button == null:
		return
	dialog_button.pressed.emit()
	await _settle()
	var dialog := maker.find_child("MotionMirrorDialog", true, false) as AcceptDialog
	_verify("1920×1080の画面に骨の左右の選択欄と組の一覧がある", dialog != null and dialog.visible
		and Vector2(dialog.size).x < root.size.x)
	if dialog == null:
		return
	var left := dialog.find_child("MotionMirrorLeftBone", true, false) as OptionButton
	var right := dialog.find_child("MotionMirrorRightBone", true, false) as OptionButton
	for pair: Array in PAIRS:
		_select_id(left, pair[0])
		_select_id(right, pair[1])
		(dialog.find_child("MotionMirrorAddPair", true, false) as Button).pressed.emit()
	var authored: Array = maker.draft.get("mirror_pairs", [])
	var members := dialog.find_child("MotionMirrorPairList", true, false) as ItemList
	_verify("腕・手・脚の3組を作者が個別に登録できる", authored == PAIRS and members != null and members.item_count == 3)
	_select_id(left, "arm_l")
	_select_id(right, "decoration")
	var index := maker._undo.size()
	(dialog.find_child("MotionMirrorAddPair", true, false) as Button).pressed.emit()
	_verify("すでに組に入った骨の追加は文書と履歴を変更しない", authored == maker.draft.mirror_pairs
		and maker._undo.size() == index)
	dialog.hide()
	await _settle()

	maker._phase.select(1)
	maker._phase.item_selected.emit(1)
	_choose_walk(maker)
	maker.select_handle("bone", "hand_l")
	await _scrub(maker, MOMENT)
	var initial := maker.draft.duplicate(true)
	var before: Dictionary = maker.current_pose().bones
	var count := maker._undo.size()
	var left_to_right := _button(maker, "MotionMirrorLeftToRight")
	var right_to_left := _button(maker, "MotionMirrorRightToLeft")
	var swap := _button(maker, "MotionMirrorSwap")
	_verify("現在時刻へ一方向の写しと全体の反転を選べる",
		left_to_right != null and right_to_left != null and swap != null and not swap.disabled)
	if left_to_right == null or right_to_left == null or swap == null:
		return
	left_to_right.pressed.emit()
	var after: Dictionary = maker.current_pose().bones
	_verify("曲がった親の下でも、左の腕と足の姿勢を中心軸で右へ映す",
		_one_side(before, after, 0) and _same(before.torso, after.torso))
	_verify("左側の骨と対応外の子のキーを保ち、履歴は1件",
		_same_keys(initial, maker.draft, ["arm_l", "hand_l", "leg_l", "torso", "decoration"])
		and maker._undo.size() == count + 1)
	var copied := maker.draft.duplicate(true)
	maker.undo()
	_verify("元に戻す1回で左から右の写しを取り消す", maker.draft == initial)
	maker.redo()
	_verify("やり直し1回で元のコピーを復元する", maker.draft == copied)
	maker.undo()
	_button(maker, "MotionMirrorRightToLeft").pressed.emit()
	_verify("右から左への写しでは右側を保つ", _one_side(before, maker.current_pose().bones, 1))
	maker.undo()

	_select_facing(maker, "far")
	_verify("奥向きの画面でも元の両側の姿勢を保つ", maker.facing == "far" and _same_pose(before, maker.current_pose().bones))
	_button(maker, "MotionMirrorSwap").pressed.emit()
	var flipped: Dictionary = maker.current_pose().bones
	_verify("全体の反転は左右の両方を一度に交換する", _targets(before, flipped, 0) and _targets(before, flipped, 1)
		and _same(before.root, flipped.root) and _same(before.torso, flipped.torso))
	_verify("区間外の回転キーを保つ", _other_times(initial, maker.draft, "arm_l")
		and _other_times(initial, maker.draft, "arm_r"))
	_button(maker, "MotionMirrorSwap").pressed.emit()
	_verify("二度反転した姿勢は元の位置と向きに戻る", _same_pose(before, maker.current_pose().bones))
	maker.undo()
	_verify("二度目の反転を一回で戻せる", _same_pose(flipped, maker.current_pose().bones))

	maker._save_to(path)
	var reopened := Rig.load_file(path)
	_verify("既存形式の作品に左右の組と反転したキーが残る", not reopened.is_empty()
		and reopened.get("mirror_pairs", []) == PAIRS and _same_pose(flipped, Rig.sample(reopened, "walk", MOMENT).bones))
	maker._load_draft(path, false)
	_choose_walk(maker)
	await _scrub(maker, MOMENT)
	_select_facing(maker, "near")
	_verify("手前向きで開き直しても同じ反転を表示する", maker.facing == "near" and _same_pose(flipped, maker.current_pose().bones))
	var capture := OS.get_environment("VAHREN_MOTION_MIRROR_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await _settle()
		await RenderingServer.frame_post_draw
		_verify("左右の操作が見える画面を1枚保存する", root.get_texture().get_image().save_png(capture) == OK)
	await _check_pair_cleanup(maker)
	_check_close_keys(maker)
	_check_invalid_pose(maker)


func _check_pair_cleanup(maker: Maker) -> void:
	_button(maker, "MotionMirrorPairs").pressed.emit()
	await _settle()
	var dialog := maker.find_child("MotionMirrorDialog", true, false) as AcceptDialog
	var list := dialog.find_child("MotionMirrorPairList", true, false) as ItemList
	list.select(2)
	(dialog.find_child("MotionMirrorRemovePair", true, false) as Button).pressed.emit()
	_verify("組だけを外すと骨は残り、反転の対象から外れる", maker.draft.mirror_pairs == PAIRS.slice(0, 2)
		and maker.draft.bones.any(func(bone): return bone.id == "leg_r"))
	dialog.hide()
	await _settle()
	maker.undo()
	maker.select_handle("bone", "leg_r")
	for button: Button in maker.find_children("*", "Button", true, false):
		if button.text == "削除" and button.is_visible_in_tree():
			button.pressed.emit()
			break
	_verify("骨を消したら対応する組も消え、一回の取り消しで両方戻る",
		maker.draft.mirror_pairs == PAIRS.slice(0, 2) and Rig.validate(maker.draft).is_empty()
		and not maker.draft.bones.any(func(bone): return bone.id == "leg_r"))
	maker.undo()
	_verify("取り消し後の骨と組で引き続き作品を保存できる",
		maker.draft.mirror_pairs == PAIRS and Rig.validate(maker.draft).is_empty())


func _check_close_keys(maker: Maker) -> void:
	var dense := _figure()
	dense.mirror_pairs = [PAIRS[0]]
	var second := MOMENT + 0.00000001
	dense.clips.walk.tracks.arm_r.rotation.insert(2, [second, -79.0, "step"])
	maker._set_document(dense, "", false)
	_choose_walk(maker)
	maker.seek(MOMENT)
	_button(maker, "MotionMirrorLeftToRight").pressed.emit()
	var first_result: Array = maker.current_clip().tracks.arm_r.rotation.duplicate(true)
	_verify("ぴったり一致するキーに記録し、1億分の1秒後の別キーは保つ",
		first_result.size() == 4 and first_result[1][0] == MOMENT and first_result[1][1] != -32.0
		and first_result[2] == [second, -79.0, "step"])
	maker.seek(second)
	_button(maker, "MotionMirrorLeftToRight").pressed.emit()
	var later: Array = maker.current_clip().tracks.arm_r.rotation
	_verify("隣のキーへ移ると、最初のキーを上書きせず隣だけに記録する",
		later.size() == 4 and later[1] == first_result[1] and later[2][0] == second and later[2][1] != -79.0)


func _check_invalid_pose(maker: Maker) -> void:
	var shear := _figure()
	shear.mirror_pairs = PAIRS.duplicate(true)
	shear.bones[1].scale_y = 2.3
	maker._set_document(shear, "", false)
	_choose_walk(maker)
	maker.seek(MOMENT)
	var previous := maker.draft.duplicate(true)
	_button(maker, "MotionMirrorSwap").pressed.emit()
	var warning := maker.find_child("MotionMirrorNotice", true, false) as Label
	_verify("キーで表せない形は理由を知らせ、履歴も作品も変えない",
		warning.text.contains("表せません") and maker.draft == previous and maker._undo.is_empty())
	var singular := _figure()
	singular.mirror_pairs = PAIRS.duplicate(true)
	singular.bones[1].scale_x = 0.0
	var blocked := Rig.mirror_pose(singular, "walk", MOMENT, "swap")
	_verify("倍率ゼロの親を持つ骨は、位置を計算できない理由を返す",
		blocked.problem.contains("ゼロ") and not blocked.has("values"))
	var invalid := _figure()
	invalid.mirror_pairs = [["arm_l", "missing"]]
	_verify("失われた骨の組は拒み、左右の組を持たない旧ファイルは引き続き読める",
		not Rig.validate(invalid).is_empty() and Rig.validate(_figure()).is_empty())


func _figure() -> Dictionary:
	var bones := [
		{"id": "root", "name": "身体", "x": 7.0},
		{"id": "torso", "name": "胸", "parent": "root", "y": -24.0, "rotation": 27.0},
		{"id": "arm_l", "name": "左腕", "parent": "torso", "x": -8.0},
		{"id": "arm_r", "name": "右腕", "parent": "torso", "x": 8.0},
		{"id": "hand_l", "name": "左手", "parent": "arm_l", "y": -16.0, "rotation": -19.0},
		{"id": "hand_r", "name": "右手", "parent": "arm_r", "y": -14.0, "rotation": 13.0},
		{"id": "leg_l", "name": "左脚", "parent": "root", "x": -6.0, "y": 8.0, "rotation": -38.0},
		{"id": "leg_r", "name": "右脚", "parent": "root", "x": 5.0, "y": 10.0, "rotation": 12.0},
		{"id": "decoration", "name": "飾り", "parent": "hand_r", "y": -4.0},
	]
	var tracks := {"arm_l": {"rotation": [[0.0, 24.0, "inout"], [MOMENT, 62.0, "in"], [1.0, 58.0]]},
		"arm_r": {"rotation": [[0.0, -44.0, "out"], [MOMENT, -32.0, "out"], [1.0, -17.0]]},
		"decoration": {"x": [[0.0, 2.0], [1.0, 4.0]]}}
	return {"format": Rig.FORMAT, "version": Rig.VERSION, "name": "片側を上げたポーズ",
		"bones": bones, "parts": [], "clips": {"walk": {"duration": 1.0, "loop": true, "tracks": tracks}}}


func _select_id(control: OptionButton, id: String) -> bool:
	for i in control.item_count:
		if control.get_item_metadata(i) == id:
			control.select(i)
			control.item_selected.emit(i)
			return true
	return false


func _select_facing(maker: Maker, facing: String) -> void:
	for choice: OptionButton in maker._toolbar.find_children("*", "OptionButton", false, false):
		if _select_id(choice, facing):
			return


func _one_side(before: Dictionary, after: Dictionary, source: int) -> bool:
	return _targets(before, after, source) and PAIRS.all(func(pair): return _same(before[pair[source]], after[pair[source]]))


func _targets(before: Dictionary, after: Dictionary, source: int) -> bool:
	var root_pose: Transform2D = before.root
	var reverse := Transform2D(Vector2.LEFT, Vector2.DOWN, Vector2.ZERO)
	var across := Transform2D(reverse.x, reverse.y, Vector2(2 * root_pose.origin.x, 0))
	return PAIRS.all(func(pair): return _same(across * before[pair[source]] * reverse, after[pair[1 - source]]))


func _same_pose(a: Dictionary, b: Dictionary) -> bool:
	return a.size() == b.size() and a.keys().all(func(id): return b.has(id) and _same(a[id], b[id]))


func _same(a: Transform2D, b: Transform2D) -> bool:
	return a.origin.distance_to(b.origin) < 0.001 and a.x.distance_to(b.x) < 0.0005 and a.y.distance_to(b.y) < 0.0005


func _same_keys(before: Dictionary, after: Dictionary, ids: Array) -> bool:
	return ids.all(func(id): return before.clips.walk.tracks.get(id) == after.clips.walk.tracks.get(id))


func _other_times(before: Dictionary, after: Dictionary, id: String) -> bool:
	var earlier: Array = before.clips.walk.tracks[id].rotation
	var later: Array = after.clips.walk.tracks[id].rotation
	return earlier[0] == later[0] and earlier[-1] == later[-1]
