# 編集画面で関節の角度を設定し、届かない手先の下見を回転キーとして保存する。
# 手前・奥での再生、制限の解除と取り消し、ファイルの開き直しまで通す。
extends "res://tests/editor_motion_ik.gd"


# 実際の編集画面、選択、入力欄を使う。保存先は試験ごとに分ける。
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
	var data := _document("")
	maker._set_document(data, "", false)
	var path := "user://motion-joint-limits-%d.json" % Time.get_ticks_usec()
	if await _set_range(maker, UPPER, 0.0, 0.0) and await _set_range(maker, LOWER, 20.0, 130.0):
		await _check_disable(maker)
		await _author_pose(maker, path)
	editor.queue_free()
	await _settle()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	print("関節角度の編集と保存：成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng > 0))


# 骨ごとに作者が実際に使うスイッチと数値欄から可動域を設定する。
func _set_range(maker: Maker, bone: String, low: float, high: float) -> bool:
	maker.select_handle("bone", bone)
	var enabled := _find(maker, "JointLimitEnabled") as BaseButton
	_verify("制限のない骨 %s の設定を表示する" % bone, enabled != null and not enabled.button_pressed)
	if enabled == null:
		return false
	enabled.button_pressed = true
	await _settle()
	var minimum := _find(maker, "JointLimitMin") as SpinBox
	var maximum := _find(maker, "JointLimitMax") as SpinBox
	_verify("下限・上限の入力欄が使える", minimum != null and maximum != null)
	if minimum == null or maximum == null:
		return false
	maximum.value = high
	await _settle()
	minimum = _find(maker, "JointLimitMin") as SpinBox
	minimum.value = low
	await _settle()
	var record := maker._record(maker.draft.bones, bone)
	_verify("骨 %s の角度設定を記録する" % bone,
		record.get("limit_min_deg") == low and record.get("limit_max_deg") == high)
	return true


# 制限を外すと旧式と同じ骨になり、元に戻すと両端がそろって復旧する。
func _check_disable(maker: Maker) -> void:
	var before := maker.draft.duplicate(true)
	var enabled := _find(maker, "JointLimitEnabled") as BaseButton
	enabled.button_pressed = false
	await _settle()
	var lower := maker._record(maker.draft.bones, LOWER)
	_verify("制限の解除で両方の設定を除く", not lower.has("limit_min_deg") and not lower.has("limit_max_deg"))
	maker.undo()
	await _settle()
	_verify("元に戻すと角度設定も復旧する", maker.draft == before)


# 到達できる点とできない点を往復して、表示と実際に保存するキーの一致を見る。
func _author_pose(maker: Maker, path: String) -> void:
	maker._change_phase("motion")
	maker._select_clip("idle")
	maker.select_handle("bone", TIP)
	maker.seek(KEY_TIME)
	var enabled := _find(maker, "MotionIkEnabled") as BaseButton
	enabled.button_pressed = true
	await _settle()
	var x := _find(maker, "MotionIkTargetX") as SpinBox
	var y := _find(maker, "MotionIkTargetY") as SpinBox
	var apply := _find(maker, "MotionIkApply") as Button
	var notice := _find(maker, "MotionIkNotice") as Label
	var before := maker.draft.duplicate(true)
	var closest := Vector2(14.0, -21.0)
	x.value = closest.x
	y.value = closest.y
	_verify("制限内の目標に届く", maker.ik_marker().get("reach", false)
		and _position(maker.current_pose(), TIP).distance_to(closest) < 0.02)
	y.value = -11.0
	for side in ["near", "far"]:
		maker._change_facing(side)
		var marker := maker.ik_marker()
		_verify("%sで届かない目標を知らせ、手先を一番近い位置まで寄せる" % side,
			not marker.get("reach", true) and marker.get("target") == Vector2(14.0, -11.0)
			and notice.text.contains("届かない") and not apply.disabled
			and _position(maker.current_pose(), TIP).distance_to(closest) < 0.02)
	_verify("下見ではキーを変えない", maker.draft == before)
	var capture := OS.get_environment("VAHREN_JOINT_LIMIT_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await _settle()
		await RenderingServer.frame_post_draw
		_verify("到達位置と目標の画面を保存する", root.get_texture().get_image().save_png(capture) == OK)
	apply.pressed.emit()
	var changed := maker.draft.duplicate(true)
	var tracks: Dictionary = maker.current_clip().tracks
	_verify("届いた姿勢を2本の通常のキーにし、既存の補間を保つ",
		is_zero_approx(float(tracks[UPPER].rotation[1][1])) and tracks[UPPER].rotation[1].slice(2) == before.clips.idle.tracks[UPPER].rotation[1].slice(2)
		and absf(float(tracks[LOWER].rotation[1][1]) - 90.0) < 0.02)
	maker.undo()
	_verify("確定した2本だけを一緒に元に戻せる", maker.draft == before)
	maker.redo()
	_verify("やり直すと制限内の姿勢が戻る", maker.draft == changed)
	maker._save_to(path)
	var reopened := Rig.load_file(path)
	_verify("標準のファイルとして開ける", not reopened.is_empty())
	if reopened.is_empty():
		return
	maker._load_draft(path)
	for side in ["near", "far"]:
		var pose := Rig.sample(maker.draft, "idle", KEY_TIME, side)
		_verify("開き直して%sで同じ位置を再生する" % side,
			_position(pose, TIP).distance_to(closest) < 0.02)
	maker._change_phase("setup")
	maker.select_handle("bone", LOWER)
	var minimum := _find(maker, "JointLimitMin") as SpinBox
	var maximum := _find(maker, "JointLimitMax") as SpinBox
	_verify("開き直した骨の入力欄にも下限20度・上限130度を表示する",
		minimum != null and maximum != null and minimum.value == 20.0 and maximum.value == 130.0)
