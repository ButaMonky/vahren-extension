# 名前付きの腕・脚の姿勢を選んだ骨と全身へ写し、通常のキーとして保存する。
extends "res://tests/editor_motion_foot_lock.gd"

const POSE := "腕を上げて踏み出す"
const CAPTURE := 0.25
const EXISTING := 0.75
const NEW_TIME := 0.60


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
	var path := "user://motion-pose-library-%d.json" % Time.get_ticks_usec()
	await _exercise(editor.motion_maker, path)
	editor.queue_free()
	await _settle()
	DirAccess.remove_absolute(path)
	print("姿勢の登録と貼り付け　成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng > 0))


func _exercise(maker: Maker, path: String) -> void:
	maker._set_document(_figure(), "", false)
	maker._phase.select(1)
	maker._phase.item_selected.emit(1)
	_choose_walk(maker)
	maker.select_handle("bone", "arm")
	await _scrub(maker, CAPTURE)
	var register := _button(maker, "MotionPoseRegister")
	_verify("1920×1080の動きの画面に姿勢を登録するボタンがある", register != null and register.is_visible_in_tree())
	if register == null:
		return
	var before: Dictionary = maker.draft.clips.duplicate(true)
	var original_pose: Dictionary = _local(maker.draft, "walk", CAPTURE)
	await _register(maker, "  " + POSE + "  ")
	var pose: Dictionary = maker.draft.get("saved_poses", {}).get(POSE, {})
	var picker := maker.find_child("MotionPosePicker", true, false) as OptionButton
	_verify("名前を付けて腕と脚の姿勢を登録し、キーはそのまま保つ",
		not pose.is_empty() and _same_pose(pose, original_pose) and maker.draft.clips == before
		and picker != null and picker.text == POSE and picker.size.x >= 144.0)
	var history := maker._undo.size()
	await _register(maker, POSE)
	var notice := maker.find_child("MotionPoseNotice", true, false) as Label
	_verify("同名は上書きせず理由を表示し、履歴も増やさない",
		notice != null and notice.text.contains("使われています") and maker._undo.size() == history
		and maker.draft.saved_poses.size() == 1 and maker.draft.saved_poses[POSE] == pose)
	await _register(maker, "   ")
	notice = maker.find_child("MotionPoseNotice", true, false) as Label
	_verify("空欄は姿勢を登録せず入力を促す", notice.text.contains("名前を入力")
		and maker.draft.saved_poses.size() == 1 and maker._undo.size() == history)

	await _scrub(maker, EXISTING)
	var original: Dictionary = maker.draft.duplicate(true)
	_button(maker, "MotionPoseApplySelected").pressed.emit()
	var partial: Dictionary = maker.draft.duplicate(true)
	_verify("別時刻の選択腕だけが保存した位置・回転・拡縮になり、脚のキーは保つ",
		_same_pose(_local(partial, "walk", EXISTING).arm, pose.arm)
		and partial.clips.walk.tracks.leg == before.walk.tracks.leg
		and partial.clips.walk.tracks.root == before.walk.tracks.root)
	var updated: Array = partial.clips.walk.tracks.arm.rotation
	var old: Array = before.walk.tracks.arm.rotation
	_verify("既存時刻への貼り付けは同じキーを使い、そのイージングと他時刻を保つ",
		updated.size() == old.size() and updated[0] == old[0] and updated[1] == old[1]
		and updated[2][0] == old[2][0] and updated[2].slice(2) == old[2].slice(2) and updated[3] == old[3])
	_verify("選択骨の貼り付けは履歴1件", maker._undo.size() == history + 1)
	maker.undo()
	_verify("取り消し1回で選択骨の貼り付けが戻る", maker.draft == original)
	maker.redo()
	_verify("やり直し1回で貼り付けた姿勢を復元", maker.draft == partial)

	var clips := maker.find_child("MotionClipChoice", true, false) as OptionButton
	clips.select(0)
	clips.item_selected.emit(0)
	maker.seek(NEW_TIME)
	var idle: Dictionary = maker.current_clip().duplicate(true)
	_button(maker, "MotionPoseApplyAll").pressed.emit()
	var full := maker.draft.duplicate(true)
	_verify("同じ作品の別の動きへ全身の姿勢を新しい時刻に貼り付ける",
		_same_pose(_local(full, "idle", NEW_TIME), pose) and full.clips.walk == partial.clips.walk)
	var existing: Array = full.clips.idle.tracks.arm.rotation.filter(func(key): return key[0] != NEW_TIME)
	_verify("新しいキーを足しても既存キーのベジェ指定を完全に保つ",
		existing == idle.tracks.arm.rotation and full.clips.idle.tracks.arm.rotation.size() == existing.size() + 1)
	maker._save_to(path)
	var reopened := Rig.load_file(path)
	_verify("作業の再読込後も登録した姿勢と貼り付けたキーが残る", not reopened.is_empty()
		and _same_pose(reopened.saved_poses[POSE], pose) and _same_pose(_local(reopened, "idle", NEW_TIME), pose))
	maker._load_draft(path, false)
	_choose_walk(maker)
	maker.seek(0.52)
	_button(maker, "MotionPoseApplyAll").pressed.emit()
	_verify("読み直した作品から同じ姿勢を別のコマに再利用できる",
		_same_pose(_local(maker.draft, "walk", 0.52), pose))

	var capture := OS.get_environment("VAHREN_POSE_LIBRARY_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await _settle()
		await RenderingServer.frame_post_draw
		_verify("姿勢名が見える画面を1枚保存する", root.get_texture().get_image().save_png(capture) == OK)
	maker.select_handle("bone", "ornament")
	for button: Button in maker.find_children("*", "Button", true, false):
		if button.text == "削除" and button.is_visible_in_tree():
			button.pressed.emit()
			break
	_verify("骨を消すとその骨の保存分だけを外し、ほかの骨の姿勢を使える",
		not maker.draft.saved_poses[POSE].has("ornament") and maker.draft.saved_poses[POSE].has("arm")
		and Rig.validate(maker.draft).is_empty())
	maker.undo()
	_verify("取り消し1回で消した骨とその保存姿勢を復元する", maker.draft.saved_poses[POSE].has("ornament"))
	_check_library_edges(maker)


func _check_library_edges(maker: Maker) -> void:
	var original: Dictionary = maker.draft.duplicate(true)
	_button(maker, "MotionPoseRemove").pressed.emit()
	_verify("登録だけを消しても、書き込んだ動きのキーは残る",
		not maker.draft.has("saved_poses") and maker.draft.clips == original.clips)
	maker.undo()
	_verify("登録の削除を一回で取り消せる", maker.draft == original)
	var imported := original.duplicate(true)
	imported.saved_poses[POSE]["missing"] = imported.saved_poses[POSE].arm.duplicate()
	_verify("残っていない骨を参照する登録も、ほかの骨の姿勢を読み出せる", Rig.validate(imported).is_empty())
	maker._set_document(imported, "", false)
	_choose_walk(maker)
	maker.seek(0.51)
	_button(maker, "MotionPoseApplyAll").pressed.emit()
	var notice := maker.find_child("MotionPoseNotice", true, false) as Label
	_verify("失われた骨のキーは作らず、使える骨だけに貼って内訳を知らせる",
		not maker.current_clip().tracks.has("missing") and notice.text.contains("1 本は省きました"))
	var malformed := original.duplicate(true)
	malformed.saved_poses[POSE].arm.rotation = "40"
	_verify("登録された姿勢に数値でない回転があれば読み込みを拒む", not Rig.validate(malformed).is_empty())


func _register(maker: Maker, title: String) -> void:
	_button(maker, "MotionPoseRegister").pressed.emit()
	await _settle()
	var dialog := maker.find_child("MotionPoseNameDialog", true, false) as ConfirmationDialog
	if dialog == null:
		_verify("姿勢の名前を入力する窓が開く", false)
		return
	var field := dialog.find_child("MotionPoseName", true, false) as LineEdit
	field.text = title
	dialog.confirmed.emit()
	dialog.hide()
	await _settle()


func _local(document: Dictionary, clip: String, at: float) -> Dictionary:
	var result := {}
	var tracks: Dictionary = document.clips[clip].tracks
	for bone: Dictionary in document.bones:
		var values := {}
		for channel: String in Rig.CHANNELS:
			var fallback := 1.0 if channel.begins_with("scale") else 0.0
			var keys: Array = tracks.get(bone.id, {}).get(channel, [])
			values[channel] = float(bone.get(channel, fallback)) if keys.is_empty() else Ease.Keys.sample(keys, at)
		result[bone.id] = values
	return result


func _same_pose(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return false
	for key in a:
		if not b.has(key):
			return false
		if a[key] is Dictionary:
			if not _same_pose(a[key], b[key]):
				return false
		elif not is_equal_approx(float(a[key]), float(b[key])):
			return false
	return true


func _figure() -> Dictionary:
	var bones := [{"id": "root", "name": "身体"},
		{"id": "arm", "name": "腕", "parent": "root", "x": -8.0, "y": -20.0, "scale_x": 0.8},
		{"id": "leg", "name": "脚", "parent": "root", "x": 4.0, "y": 5.0},
		{"id": "ornament", "name": "飾り", "parent": "arm", "y": -13.0}]
	var walk := {"root": {"x": [[0.0, 0.0], [1.0, 7.0]]},
		"arm": {"rotation": [[0.0, 10.0, "in"], [CAPTURE, 48.0, "curve", [0.3, 0.2, 0.7, 0.8]],
			[EXISTING, -30.0, "out"], [1.0, -12.0]], "scale_x": [[0.0, 1.0], [1.0, 1.8]]},
		"leg": {"rotation": [[0.0, 0.0, "step"], [CAPTURE, 28.0], [EXISTING, -16.0], [1.0, 0.0]]}}
	var idle := {"arm": {"rotation": [[0.0, -18.0, "curve", [0.4, 0.2, 0.8, 0.9]], [1.0, -7.0]]}}
	return {"format": Rig.FORMAT, "version": Rig.VERSION, "name": "腕と脚の姿勢", "bones": bones, "parts": [],
		"clips": {"walk": {"duration": 1.0, "loop": true, "tracks": walk},
			"idle": {"duration": 1.0, "loop": true, "tracks": idle}}}
