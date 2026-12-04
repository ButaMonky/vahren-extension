# 技の三列の画面、追加メニュー、複製と削除の作業経路を確認する。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Data := preload("res://scripts/data_loader.gd")

var _ok := 0
var _ng := 0


func _initialize() -> void:
	_run.call_deferred()


# 作者画面から開き、表示・実際の入力・永続するウィンドウ寸法を一緒に確認する。
func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var editor := Editor.new()
	editor.initial_data = Data.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	_press_text(editor, "技を作る…")
	await process_frame
	await process_frame
	var dialog: Window = editor.get_child(editor.get_child_count() - 1)
	var menu_button := dialog.find_child("SkillAddMenu", true, false) as Button
	if _check(menu_button != null and menu_button.is_visible_in_tree(), "技を追加する入口が1つにまとまる"):
		await _exercise(dialog, editor)
	editor.queue_free()
	await process_frame
	print("技の制作画面　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng != 0))


# 選んだ技の確認・複製・取り消し・削除を、画面と保存値の両方で確かめる。
func _exercise(dialog: Window, editor: Control) -> void:
	var menu := dialog.find_child("SkillAddMenu", true, false) as Button
	var popup := dialog.get_node_or_null("SkillAddPopup") as PopupPanel
	if not _check(popup != null and not popup.visible and dialog.size.x >= 1100 and not dialog.unresizable,
			"広くて変えられる窓で、追加の項目は普段は閉じている"):
		return
	menu.pressed.emit()
	await process_frame
	_check(popup.visible and _press_text(popup, "追尾弾を追加"), "開いたメニューから追尾弾を追加する")
	await process_frame
	var id: String = dialog._active
	var skill: Dictionary = editor.doc.data.battle_skills[id]
	var tree := dialog.find_child("SkillList", true, false) as ItemList
	var preview := dialog.find_child("SkillPreview", true, false) as Control
	var name_field := dialog.find_child("SkillName", true, false) as LineEdit
	_check(tree != null and tree.global_position.x < preview.global_position.x
			and preview.global_position.x < name_field.global_position.x and preview.size.x >= 330.0,
		"一覧、広い下見、設定が左から並ぶ")
	var seek := dialog.find_child("SkillPreviewTime", true, false) as HSlider
	seek.value = 0.5
	var clock := dialog.find_child("SkillPreviewClock", true, false) as Label
	_check(clock != null and clock.text.contains("0.50") and clock.text.contains("15 コマ"),
		"再生位置に秒とコマが出る")
	_check(_press_text(dialog, "選んだ人材に割り当てる"), "人材へ通常の操作で割り当てる")
	var person: Dictionary = editor.doc.data.persons[0]
	var muzzle_toggle := dialog.find_child("SkillMuzzleEnabled", true, false) as CheckButton
	muzzle_toggle.button_pressed = true
	if DisplayServer.get_name() != "headless":
		await _drag_muzzle(dialog, skill)
	var original_speed: float = skill.speed
	var original_data := skill.duplicate(true)
	var capture := OS.get_environment("VAHREN_SKILL_495_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "三列の実画面を一枚保存する")
	_press_text(dialog, "複製")
	var copy: String = dialog._active
	var copied: Dictionary = editor.doc.data.battle_skills[copy]
	var field := dialog.find_child("SkillShotSpeed", true, false) as SpinBox
	field.value += 1.0
	copied.projectile_muzzle.offset_x += 3.0
	_check(copy != id and skill == original_data and copied.speed != original_speed and person.battle_skill == id,
		"複製先は別IDで、編集しても元の技と人材の割り当ては保つ")
	_press_text(dialog, "削除")
	_check(not editor.doc.data.battle_skills.has(copy), "割り当てがない複製は削除できる")
	_press_text(dialog, "削除")
	var prompt := dialog.get_node_or_null("SkillDeleteConfirm") as ConfirmationDialog
	if not _check(prompt != null and prompt.dialog_text.contains(String(person.name))
		and editor.doc.data.battle_skills.has(id), "使っている人材がいると確認が出て、すぐには消さない"):
		return
	prompt.canceled.emit()
	await process_frame
	_check(person.battle_skill == id and editor.doc.data.battle_skills.has(id), "取消しで状態を保つ")
	_press_text(dialog, "削除")
	prompt = dialog.get_node("SkillDeleteConfirm") as ConfirmationDialog
	prompt.confirmed.emit()
	await process_frame
	_check(not person.has("battle_skill") and not editor.doc.data.battle_skills.has(id),
		"確認後に技とその人材の割り当てだけを外す")
	var changed := Vector2i(1330, 810)
	dialog.size = changed
	await process_frame
	dialog.confirmed.emit()
	await process_frame
	await process_frame
	_press_text(editor, "技を作る…")
	await process_frame
	var reopened: Window = editor.get_child(editor.get_child_count() - 1)
	_check(reopened.size == changed, "閉じて開き直すと前の寸法に戻る")


# 黄色い発射点をつかみ、動きが見える位置までマウス入力で運ぶ。
func _drag_muzzle(dialog: Window, skill: Dictionary) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var preview := dialog.find_child("SkillMuzzlePreview", true, false) as Control
	var at: Vector2 = preview._handle_at
	if not _check(at.is_finite() and preview.get_cursor_shape(at) == Control.CURSOR_DRAG
			and not preview.get_tooltip(at).is_empty(), "発射点にドラッグのカーソルと説明が出る"):
		return
	var end := at + Vector2(13, -9)
	var intended: Vector2 = preview._to_bone * end
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = at
	preview._gui_input(press)
	var motion := InputEventMouseMotion.new()
	motion.position = end
	preview._gui_input(motion)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.position = end
	preview._gui_input(release)
	_check(absf(float(skill.projectile_muzzle.offset_x) - intended.x) <= 0.11 and
		absf(float(skill.projectile_muzzle.offset_y) - intended.y) <= 0.11,
		"発射点をドラッグした座標を骨からのずれへ反映する")


# 表示名に対応するボタンを実際と同じ信号に通す。
func _press_text(from: Node, text_: String) -> bool:
	for button: Button in from.find_children("*", "Button", true, false):
		if button.text == text_:
			button.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(from, text_)


func _check(ok: bool, label: String) -> bool:
	if ok:
		_ok += 1
	else:
		_ng += 1
		print("NG: " + label)
	return ok
