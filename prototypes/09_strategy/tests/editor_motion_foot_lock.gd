# 時間軸で接地区間を決め、歩く親と足先の位置、履歴、保存を確認する。
extends "res://tests/check_motion_maker.gd"

const CONTACT_START := 0.20
const CONTACT_END := 0.80
const FOOT := "foot"
const HIP := "hip"
const KNEE := "knee"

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
	var maker: Maker = editor.motion_maker
	await _author(maker)
	editor.queue_free()
	await _settle()
	print("足先を接地区間に固定　成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng > 0))


func _author(maker: Maker) -> void:
	var document := _document()
	maker._set_document(document, "", false)
	document = maker.draft.duplicate(true)
	maker._phase.select(1)
	maker._phase.item_selected.emit(1)
	_choose_walk(maker)
	maker.select_handle("bone", FOOT)
	var enable := maker.find_child("MotionIkEnabled", true, false) as CheckButton
	enable.button_pressed = true
	await _scrub(maker, CONTACT_START)
	_button(maker, "MotionRangeStart").pressed.emit()
	await _scrub(maker, CONTACT_END)
	_button(maker, "MotionRangeEnd").pressed.emit()
	await _settle()
	var lock := _button(maker, "MotionFootLockApply")
	_verify("足先の道具から、時間軸で指定した区間を固定できる", lock != null and not lock.disabled
		and is_equal_approx(maker.preview_start, CONTACT_START) and is_equal_approx(maker.preview_end, CONTACT_END))
	if lock == null:
		return

	var contact := _position(document, FOOT, CONTACT_START)
	_verify("元の歩きでは親と足先が移動する",
		_position(document, FOOT, CONTACT_END).distance_to(contact) > 8.0
		and _position(document, "root", CONTACT_START).distance_to(_position(document, "root", CONTACT_END)) > 10.0)
	var undo_count := maker._undo.size()
	var started := Time.get_ticks_usec()
	lock.pressed.emit()
	print("接地の記録 %.3f ms" % ((Time.get_ticks_usec() - started) / 1000.0))
	var baked := maker.draft.duplicate(true)
	var maximum := _max_slip(baked, contact)
	print("足先の最大ずれ %.5f px" % maximum)
	_verify("再生位置が終点でも始点の足先を採用し、キーの間でも接地点に留まる", maximum < 0.30)
	var old: Dictionary = document.clips.walk
	var result: Dictionary = baked.clips.walk
	_verify("区間外にあった回転キーの時刻・値・補間を保持する",
		_outside(result.tracks[HIP].rotation, maker.preview_start, maker.preview_end)
			== _outside(old.tracks[HIP].rotation, maker.preview_start, maker.preview_end)
		and _outside(result.tracks[KNEE].rotation, maker.preview_start, maker.preview_end)
			== _outside(old.tracks[KNEE].rotation, maker.preview_start, maker.preview_end))
	_verify("親骨・下腿の移動と画像設定、ループをそのまま保持する",
		result.tracks.root == old.tracks.root and result.tracks[KNEE].y == old.tracks[KNEE].y
		and baked.bones == document.bones and baked.parts == document.parts and result.loop == old.loop)
	_verify("回転キーが既存形式に適合し、開始・終了と区間内にも時刻がある",
		Rig.validate(baked).is_empty() and result.tracks[HIP].rotation.size() > old.tracks[HIP].rotation.size()
		and _has_time(result.tracks[HIP].rotation, CONTACT_START) and _has_time(result.tracks[HIP].rotation, CONTACT_END))

	_verify("記録は履歴一回分になる", maker._undo.size() == undo_count + 1)
	maker.undo()
	_verify("元に戻す一回で二本と区間の変更がすべて戻る", maker.draft == document)
	maker.redo()
	_verify("やり直すと焼き込んだ回転だけを復元する", maker.draft == baked)
	var path := "user://motion-foot-lock-%d.json" % Time.get_ticks_usec()
	maker._save_to(path)
	var reopened := Rig.load_file(path)
	_verify("保存した既存形式を再読込しても接地点に留まる", not reopened.is_empty()
		and _max_slip(reopened, contact) < 0.30)

	# 同じ接地点のまま歩きすぎると、後半だけ届かなくなる。
	maker.undo()
	maker.seek(0.95)
	_button(maker, "MotionRangeEnd").pressed.emit()
	var unchanged := maker.draft.duplicate(true)
	var before_reject := maker._undo.size()
	_button(maker, "MotionFootLockApply").pressed.emit()
	var notice := maker.find_child("MotionFootLockNotice", true, false) as Label
	_verify("足先が途中で届かない時刻を画面に示し、文書も履歴も変えない",
		notice != null and notice.text.contains("秒") and notice.text.contains("届かない")
		and maker.draft == unchanged and maker._undo.size() == before_reject)
	var capture := OS.get_environment("VAHREN_MOTION_FOOT_LOCK_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await _settle()
		await RenderingServer.frame_post_draw
		_verify("接地区間と届かない理由を1枚に保存する", root.get_texture().get_image().save_png(capture) == OK)
	maker._load_draft(path, false)
	_choose_walk(maker)
	var reverse_slip := 0.0
	for at: float in [0.74, 0.62, 0.39, 0.22]:
		await _scrub(maker, at)
		var pose: Transform2D = maker.current_pose().bones[FOOT]
		reverse_slip = maxf(reverse_slip, pose.origin.distance_to(contact))
	_verify("作品を編集画面で開き直し、逆向きのスクラブでも足先が滑らない",
		maker.document_path == path and reverse_slip < 0.30)
	DirAccess.remove_absolute(path)
	_check_short_spike(maker)


func _check_short_spike(maker: Maker) -> void:
	var document := _document()
	document.clips.walk.tracks.root.x = [[0.0, 0.0], [0.5156, 0.0], [0.5157, 90.0], [0.5158, 0.0], [1.0, 0.0]]
	maker._set_document(document, "", false)
	maker._select_clip("walk")
	maker.select_handle("bone", FOOT)
	var enable := maker.find_child("MotionIkEnabled", true, false) as CheckButton
	enable.button_pressed = true
	var original := maker.draft.duplicate(true)
	_button(maker, "MotionFootLockApply").pressed.emit()
	var note := maker.find_child("MotionFootLockNotice", true, false) as Label
	_verify("通常のコマ間にある親骨のキーで一瞬だけ届かなくても記録しない",
		maker.draft == original and maker._undo.is_empty() and note.text.contains("0.516 秒")
		and note.text.contains("届かない"))


func _document() -> Dictionary:
	return {"format": Rig.FORMAT, "version": Rig.VERSION, "name": "歩きと接地",
		"bones": [{"id": "root", "name": "身体"},
			{"id": HIP, "name": "太もも", "parent": "root", "rotation": 35.0},
			{"id": KNEE, "name": "すね", "parent": HIP, "y": -25.0, "rotation": -70.0},
			{"id": FOOT, "name": "足先", "parent": KNEE, "y": -25.0}],
		"parts": [], "clips": {"walk": {"duration": 1.0, "loop": true, "tracks": {
			"root": {"x": [[0.0, -3.0], [0.2, 0.0, "inout"], [0.8, 14.0], [0.95, 80.0], [1.0, 84.0]]},
			HIP: {"rotation": [[0.0, 35.0, "in"], [0.48, 37.0, "curve", [0.3, 0.2, 0.7, 0.8]], [1.0, 35.0, "out"]]},
			KNEE: {"rotation": [[0.0, -70.0, "inout"], [1.0, -70.0, "out"]],
				"y": [[0.0, -25.0], [1.0, -25.0]]}}}}}


func _choose_walk(maker: Maker) -> void:
	var chooser := maker.find_child("MotionClipChoice", true, false) as OptionButton
	chooser.select(1)
	chooser.item_selected.emit(1)


func _scrub(maker: Maker, at: float) -> void:
	var timeline: Control = maker._timeline
	var point := Vector2(timeline._x(at), 9)
	await _mouse(timeline, point, point)


func _button(maker: Control, id: String) -> Button:
	return maker.find_child(id, true, false) as Button


func _position(document: Dictionary, id: String, at: float) -> Vector2:
	var bone: Transform2D = Rig.sample(document, "walk", at).bones[id]
	return bone.origin


func _max_slip(document: Dictionary, contact: Vector2) -> float:
	var maximum := 0.0
	for sample in 137:
		var time := lerpf(CONTACT_START, CONTACT_END, sample / 136.0)
		maximum = maxf(maximum, _position(document, FOOT, time).distance_to(contact))
	return maximum


func _outside(keys: Array, from: float, to: float) -> Array:
	return keys.filter(func(key: Array) -> bool: return key[0] < from or key[0] > to)


func _has_time(keys: Array, time: float) -> bool:
	return keys.any(func(key: Array) -> bool: return is_equal_approx(float(key[0]), time))
