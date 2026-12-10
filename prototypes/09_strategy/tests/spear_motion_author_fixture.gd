# 同梱の槍兵を骨エディターから別名保存し、試遊に割り当てる動きの文書を作る。
extends RefCounted

const Rig := preload("res://scripts/motion_rig.gd")
const Timeline := preload("res://scripts/editor/motion_rig_timeline.gd")
const SAMPLE := "res://library/共通/motions/workshop_spearman/motion.json"
# 始点を [0, 0] → [6, -3]、下見の終点を [51, -20] → [64, -24] へ変える。
# 槍が伸びる0.15～0.32秒の曲線は、第1取っ手だけ [0.45, 0.03] → [0.25, 0.55]。
const ORIGIN := Vector2(6.0, -3.0)
const ENDPOINT := Vector2(64.0, -24.0)
const EXTENSION_KEY := 1
const FIRST_HANDLE := Vector2(0.25, 0.55)
const PREVIEW_TIME := 0.23


# 終了時は地図エディターが現在の画面。呼び出し側が戦略画面へ切り替えられる。
static func author(runner: SceneTree, path: String) -> Dictionary:
	var destination := ProjectSettings.globalize_path(path)
	if destination.get_extension().to_lower() != "json" or FileAccess.file_exists(destination):
		return _problem("動きの別名保存先には未使用のJSONを指定する")
	var source_hash := FileAccess.get_sha256(SAMPLE)
	if source_hash.is_empty() or runner.change_scene_to_file("res://scenes/editor.tscn") != OK:
		return _problem("地図エディターと同梱の槍兵の動きを開く")
	await runner.scene_changed
	var editor := runner.current_scene
	editor.set_mode("motion_maker")
	await _settle(runner)
	var maker: Control = editor.motion_maker
	if not maker.is_visible_in_tree() or maker.document_path != SAMPLE:
		return _problem("骨と動きの画面に同梱の槍兵が開く")
	if not _select_option(maker, "MotionEditPhase", "motion") or not _select_option(maker, "MotionClipChoice", "spear"):
		return _problem("動きの槍突きを選択する")
	await _settle(runner)

	var original: Dictionary = maker.current_clip().spear.duplicate(true)
	if not _set_number(maker, "始点 X（骨から）", ORIGIN.x) or not _set_number(maker, "始点 Y（骨から）", ORIGIN.y) \
		or not _set_number(maker, "終点 X（足元から）", ENDPOINT.x) or not _set_number(maker, "終点 Y（足元から）", ENDPOINT.y):
		return _problem("槍先の移動範囲にある4つの数値欄を編集する")
	if not await _edit_extension(runner, maker):
		return _problem("伸びのキーからベジェ曲線の第1取っ手を編集する")
	var draft: Dictionary = maker.current_clip().spear.duplicate(true)
	var handles: Array = draft.keys[EXTENSION_KEY][3]
	var sample: Dictionary = Rig.sample(maker.draft, "spear", PREVIEW_TIME).spear
	if Vector2(draft.from[0], draft.from[1]) != ORIGIN or Vector2(draft.to[0], draft.to[1]) != ENDPOINT \
		or not Vector2(handles[0], handles[1]).is_equal_approx(FIRST_HANDLE) \
		or handles.slice(2) != original.keys[EXTENSION_KEY][3].slice(2) \
		or draft.hit_start != original.hit_start or draft.hit_end != original.hit_end:
		return _problem("新しい始点・終点・補間と元の判定区間が作者画面で共存する")

	var save := _button(maker, "名前を付けて保存…")
	if save == null:
		return _problem("名前を付けて保存するボタンを開く")
	_click(save, save.size * 0.5)
	await _settle(runner)
	var files: FileDialog
	for node: Node in maker.find_children("*", "FileDialog", true, false):
		var dialog := node as FileDialog
		if dialog.visible and dialog.file_mode == FileDialog.FILE_MODE_SAVE_FILE:
			files = dialog
			break
	if files == null:
		return _problem("動きの文書の別名保存ダイアログを開く")
	# 選択結果だけを渡し、文書とPNGの保存は作者画面の処理を通す。
	files.file_selected.emit(destination)
	await _settle(runner)
	var saved := Rig.load_file(destination)
	if saved.is_empty() or FileAccess.get_sha256(SAMPLE) != source_hash:
		return _problem("同梱元を保持して別名の文書を読み直す")
	var saved_spear: Dictionary = saved.clips.spear.spear
	var saved_sample: Dictionary = Rig.sample(saved, "spear", PREVIEW_TIME).spear
	if saved_spear.from != draft.from or saved_spear.to != draft.to or saved_spear.keys != draft.keys \
		or not is_equal_approx(float(saved_spear.hit_start), float(draft.hit_start)) \
		or not is_equal_approx(float(saved_spear.hit_end), float(draft.hit_end)) \
		or not saved_sample.tip.is_equal_approx(sample.tip) \
		or not _saved_images(destination, saved):
		return _problem("始点・終点・補間後の穂先と相対PNGを別名保存から読み戻す")
	print("槍突きの別名保存　始点 %s、終点 %s、伸びの曲線 %s、判定 %.2f～%.2f秒" % [
		saved_spear.from, saved_spear.to, saved_spear.keys[EXTENSION_KEY][3], saved_spear.hit_start, saved_spear.hit_end])
	return saved


static func _edit_extension(runner: SceneTree, maker: Control) -> bool:
	var timeline: Control = maker._timeline
	var keys: Array = maker.lane_keys("extension")
	if keys.size() <= EXTENSION_KEY + 1 or not timeline.is_visible_in_tree():
		return false
	var lane := Timeline.LANES.keys().find("extension")
	var center := Vector2(timeline._x(float(keys[EXTENSION_KEY][0])), Timeline.RULER + (lane + 0.5) * Timeline.ROW)
	_click(timeline, center)
	await _settle(runner)
	var horizontal := maker.find_child("MotionEaseHandle0", true, false) as SpinBox
	var vertical := maker.find_child("MotionEaseHandle1", true, false) as SpinBox
	if maker.property != "extension" or maker.key_index != EXTENSION_KEY or horizontal == null or vertical == null:
		return false
	horizontal.value = FIRST_HANDLE.x
	vertical.value = FIRST_HANDLE.y
	return true


static func _set_number(parent: Control, caption: String, value: float) -> bool:
	for node: Node in parent.find_children("*", "Label", true, false):
		var label := node as Label
		if label.text != caption:
			continue
		for sibling: Node in label.get_parent().get_children():
			if sibling is SpinBox:
				sibling.value = value
				return true
	return false


static func _select_option(parent: Control, name: String, id: String) -> bool:
	var option := parent.find_child(name, true, false) as OptionButton
	if option == null:
		return false
	for i in option.item_count:
		if option.get_item_metadata(i) == id:
			option.select(i)
			option.item_selected.emit(i)
			return true
	return false


static func _button(parent: Control, caption: String) -> Button:
	for node: Node in parent.find_children("*", "Button", true, false):
		var button := node as Button
		if button.text == caption and button.is_visible_in_tree():
			return button
	return null


static func _saved_images(path: String, data: Dictionary) -> bool:
	var parts_folder := path.get_file().get_basename() + "_parts/"
	var found := false
	for part: Dictionary in data.parts:
		for key: String in ["image", "image_far"]:
			var ref := String(part.get(key, ""))
			if ref.is_empty():
				continue
			if not ref.begins_with(parts_folder) or Rig.read_image(path, ref) == null:
				return false
			found = true
	return found


static func _click(control: Control, local: Vector2) -> void:
	var window := control.get_window()
	var position := control.get_global_transform_with_canvas() * local
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	window.push_input(motion, true)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = position
		event.global_position = position
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed = down
		window.push_input(event, true)


static func _settle(runner: SceneTree) -> void:
	for i in 3:
		await runner.process_frame


static func _problem(message: String) -> Dictionary:
	print("NG 槍突きの作者操作　" + message)
	return {}
