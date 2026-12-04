# 粒子を見比べ、今の帯または見本を名前付きで保存できることを作者の手順で確かめる。
extends "res://tests/editor_cutscene_particle_presets.gd"


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var editor := Workbench.new()
	root.add_child(editor)
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	var shot := _shot("save_flow", 0.0, 530.0, true)
	var original := shot.duplicate(true)
	editor.edit_shot(shot)
	var panel := _open_presets(editor)
	if not _check(panel != null, "粒子帯から一覧を開く"):
		_finish()
		return
	var tabs := panel.find_child("ParticlePresetSource", true, false) as TabBar
	tabs.current_tab = 1
	if DisplayServer.get_name() != "headless":
		for i in 9:
			await process_frame
			await RenderingServer.frame_post_draw
		var file := OS.get_environment("VAHREN_PARTICLE_511_CAPTURE")
		if not file.is_empty():
			_check(root.get_texture().get_image().save_png(file) == OK, "1920×1080でプリセット一覧を記録")
	var list := panel.find_child("ParticlePresetList", true, false) as ItemList
	var save := panel.find_child("ParticlePresetSave", true, false) as Button
	var apply := panel.find_child("ParticlePresetApply", true, false) as Button
	var files := panel.find_child("ParticlePresetFiles", true, false) as MenuButton
	_check(save != null and save.text == "今の設定を保存…" and panel.find_child("ParticlePresetCopyExample", true, false) == null,
		"一覧から見える保存が一つ")
	_check(files != null and files.get_popup().item_count == 2, "読み込みと書き出しはファイルメニューにまとまる")
	_check(apply.get_global_rect().end.x > save.get_global_rect().end.x, "適用を操作列の右端に置く")
	if DisplayServer.get_name() != "headless":
		var icons: Array[int] = []
		for i in list.item_count:
			var icon := list.get_item_icon(i)
			if icon != null:
				icons.append(hash(icon.get_image().get_data()))
		_check(icons.size() == 4 and icons[0] != icons[1] and icons[1] != icons[2],
			"見本4件にそれぞれ粒子のサムネイルを描く")
	if save == null or files == null:
		_finish()
		return
	_click(panel, save)
	await process_frame
	var naming := panel.find_child("ParticlePresetNameDialog", true, false) as ConfirmationDialog
	if not _check(naming != null and naming.visible, "押すと名前を聞く"):
		_finish()
		return
	var pick := naming.find_child("ParticlePresetSaveSource", true, false) as OptionButton
	var name_field := naming.find_child("ParticlePresetName", true, false) as LineEdit
	_check(pick != null and pick.selected == 0 and name_field.text.is_empty(), "見本を閲覧中でも保存対象の初期値は今の帯")
	name_field.text = "点検用の火の粉"
	_click(naming, naming.get_ok_button())
	await process_frame
	_check(tabs.current_tab == 0 and list.item_count == 1 and list.get_item_text(0) == "点検用の火の粉"
		and shot == original and not editor.can_undo_edit(), "保存先の一覧に表示され、作品の帯と履歴は変えない")
	tabs.current_tab = 1
	await process_frame
	_click(panel, save)
	await process_frame
	naming = panel.find_child("ParticlePresetNameDialog", true, false) as ConfirmationDialog
	pick = naming.find_child("ParticlePresetSaveSource", true, false) as OptionButton
	pick.select(1)
	pick.item_selected.emit(1)
	name_field = naming.find_child("ParticlePresetName", true, false) as LineEdit
	var chosen_name := name_field.text
	_check(not chosen_name.is_empty() and list.get_item_text(0) == chosen_name,
		"見本を選ぶと名前が入り保存元が分かる")
	naming.confirmed.emit()
	await process_frame
	_check(tabs.current_tab == 0 and list.item_count == 2, "一つの入口から見本も個人設定にできる")
	_finish()


# 実ウィンドウでは押す座標を通し、画面なしではボタンの入力信号を使う。
func _click(window: Window, button: Button) -> void:
	if DisplayServer.get_name() == "headless":
		button.pressed.emit()
		return
	var point := Vector2(window.position) + window.get_final_transform() * button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.position = point
		event.global_position = point
		event.pressed = down
		root.push_input(event, true)


func _finish() -> void:
	print("粒子プリセットの使いやすさ　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))
