# ゲーム登録画面を閉じるとき、未登録の入力がある場合だけ破棄の確認が出ることを確かめる。
extends SceneTree

const Registration := preload("res://scripts/strategy/game_registration_editor.gd")
const SOURCE := "res://data/strategy/wanderer_snow_trial.json"
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	# 未変更なら確認なしで閉じる（閉じるボタン・Esc・×）
	for how: String in ["button", "esc", "x"]:
		var form := await _open()
		await _close_by(form, how)
		_check(not form.visible and _dialog(form) == null, "未変更は確認なしで閉じる：" + how)
		_drop(form)
	# 入力後は確認が出て、続けると入力が残る
	for how: String in ["button", "esc", "x"]:
		var form := await _open()
		_fill(form)
		await _close_by(form, how)
		_check(form.visible and _dialog(form) != null, "入力後は確認が出る：" + how)
		_check(_dialog(form) != null and _dialog(form).ok_button_text == "入力を破棄して閉じる", "確認の文言：" + how)
		if _dialog(form) != null:
			var pending := _dialog(form)
			pending.hide()
			pending.canceled.emit()
		await process_frame
		await process_frame
		_check(form.visible and _dialog(form) == null, "編集を続ける：" + how)
		_check(form._title_field.text == "作品" and form._description.text == "説明\n二行目", "名前と説明が残る：" + how)
		_check(form._scenarios.size() == 1 and _role_text(form) == "role_a", "役割が残る：" + how)
		_drop(form)
	# 破棄すると閉じる
	var form := await _open()
	_fill(form)
	await _close_by(form, "esc")
	var dialog := _dialog(form)
	if _check(dialog != null, "破棄用の確認を出す"):
		dialog.hide()
		dialog.confirmed.emit()
	await process_frame
	await process_frame
	_check(not form.visible, "破棄を選ぶと閉じる")
	_drop(form)
	# 説明欄にフォーカスがある時のEsc
	form = await _open()
	_fill(form)
	form._description.grab_focus()
	await process_frame
	_check(form._description.has_focus(), "説明欄にフォーカスがある")
	await _close_by(form, "esc")
	_check(form.visible and _dialog(form) != null, "説明欄でのEscも確認が出る")
	_drop(form)
	# ファイル選択の取消は確認なし・フォームも残る
	form = await _open()
	_fill(form)
	form.get_node("%s/GameRegistrationScenarioPathBrowse" % form.get_path_to(form._scenario_path.get_parent())).pressed.emit()
	await process_frame
	var picker: FileDialog = null
	for child: Node in form.get_children():
		if child is FileDialog:
			picker = child
	if _check(picker != null, "ファイル選択が開く"):
		picker.canceled.emit()
		picker.hide()
		await process_frame
		await process_frame
		_check(form.visible and _dialog(form) == null and form._title_field.text == "作品", "選択の取消は確認なしでフォームも残る")
	_drop(form)
	# 登録の失敗では閉じず、成功後の自動終了は確認なし
	form = await _open()
	_fill(form)
	_check(not form.submit(""), "書き出し先なしの登録は失敗する")
	_check(form.visible and form._title_field.text == "作品", "失敗しても入力が残る")
	_drop(form)
	# 登録に成功すると確認なしで自動終了する（試験用の書き出し先と登録は後で消す）
	form = await _open()
	_fill(form)
	var folder := ProjectSettings.globalize_path("user://registration_discard_trial")
	DirAccess.make_dir_recursive_absolute(folder)
	var ids: Array[String] = []
	form.registered.connect(func(game_id: String) -> void: ids.append(game_id))
	_check(form.submit(folder), "登録に成功する：" + form._problem.text)
	await process_frame
	await process_frame
	_check(not form.visible and _dialog(form) == null and ids.size() == 1, "登録成功では確認なしで閉じる")
	for game_id: String in ids:
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://registered_games/%s.json" % game_id))
	_remove_tree(folder)
	_drop(form)
	print("登録画面の破棄確認：成功 %d／失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _open() -> Registration:
	var form := Registration.new()
	root.add_child(form)
	form.popup_centered()
	await process_frame
	return form


# 次の試験に影響しないよう、確認窓ごとすぐ片付ける。
func _drop(form: Registration) -> void:
	for child: Node in form.get_children():
		if child is Window:
			child.hide()
	form.hide()
	form.free()


func _fill(form: Registration) -> void:
	form._title_field.text = "作品"
	form._description.text = "説明\n二行目"
	form.add_scenario(SOURCE)
	if form._scenarios.is_empty():
		return
	for entry: Dictionary in form._role_inputs:
		if entry.row.kind == "faction":
			entry.id_field.text = "role_a"
			break


func _role_text(form: Registration) -> String:
	for entry: Dictionary in form._role_inputs:
		if entry.id_field.text != "":
			return entry.id_field.text
	return ""


func _close_by(form: Registration, how: String) -> void:
	if how == "button":
		form.get_cancel_button().pressed.emit()
	elif how == "esc":
		var event := InputEventKey.new()
		event.keycode = KEY_ESCAPE
		event.physical_keycode = KEY_ESCAPE
		event.pressed = true
		Input.parse_input_event(event)
	else:
		form.close_requested.emit()
	await process_frame
	await process_frame


func _dialog(form: Registration) -> ConfirmationDialog:
	for child: Node in form.get_children():
		if child is ConfirmationDialog and child.is_in_group(&"strategy_confirm_dialog") and not child.is_queued_for_deletion():
			return child
	return null


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗：", label)
	return ok


func _remove_tree(path: String) -> void:
	for sub: String in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(sub))
	for file: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)
