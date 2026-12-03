# 人材の未適用の下書きは、切替・追加・窓を閉じる時に消えない。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Data := preload("res://scripts/data_loader.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var map := Editor.new()
	map.initial_data = Data.load_json("res://data/strategy/city_workshop.json")
	root.add_child(map)
	await process_frame
	var people: Array = map.doc.data.persons
	var initial_count := people.size()
	var original: String = people[0].name
	var other: String = people[1].name
	map._open_people()
	var editor := map.get_child(map.get_child_count() - 1) as AcceptDialog
	await process_frame
	var field := editor.find_child("StrategyPersonName", true, false) as LineEdit
	var list := editor.find_child("StrategyPersonList", true, false) as ItemList
	var add := editor.find_child("StrategyPersonAdd", true, false) as Button
	var duplicate := editor.find_child("StrategyPersonDuplicate", true, false) as Button
	var apply := editor.find_child("StrategyPersonApply", true, false) as Button
	_enter(field, "港の見張り")
	_check(editor.title.contains("未適用") and apply.has_theme_color_override("font_color"),
		"入力中は題名と適用ボタンで未適用を知らせる")
	_select(list, 1)
	var prompt := _prompt(editor)
	if not _check(prompt != null and field.text == "港の見張り" and people[0].name == original,
		"切替時に確認し、下書きも作品も変えない"):
		map.queue_free()
		await process_frame
		_finish()
		return
	_check(list.is_selected(0), "決定するまで元の人材の選択を維持する")
	var capture := OS.get_environment("VAHREN_PERSON_DRAFT_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "確認画面を保存する")
	prompt.canceled.emit()
	await process_frame
	_check(field.text == "港の見張り" and list.is_selected(0) and editor.visible,
		"編集を続けると入力と選択が残る")
	_select(list, 1)
	_prompt(editor).confirmed.emit()
	await process_frame
	_check(people[0].name == "港の見張り" and field.text == other and list.is_selected(1)
		and not editor.title.contains("未適用"), "適用してから目的の人材へ切り替える")

	_enter(field, "消す下書き")
	add.pressed.emit()
	_prompt(editor).custom_action.emit(&"discard")
	await process_frame
	_check(field.text == "新しい人材" and people[1].name == other, "破棄して追加へ移ると人物は変わらない")
	_enter(field, "まだ配置していない下書き")
	editor.get_ok_button().pressed.emit()
	await process_frame
	prompt = _prompt(editor)
	_check(editor.visible and prompt != null and prompt.get_ok_button().disabled
		and prompt.dialog_text.contains("拠点"), "無効な下書きは理由を案内し適用できない")
	prompt.canceled.emit()
	await process_frame
	_check(field.text == "まだ配置していない下書き", "閉じる確認をやめると無効な入力も残る")
	_select(list, 0)
	_prompt(editor).custom_action.emit(&"discard")
	await process_frame
	_check(field.text == "港の見張り" and people.size() == initial_count, "新規の破棄で人物が増えない")

	_enter(field, "灯台の見張り")
	duplicate.pressed.emit()
	_prompt(editor).confirmed.emit()
	await process_frame
	_check(people[0].name == "灯台の見張り" and field.text == "灯台の見張り（複製）"
		and people.size() == initial_count, "適用後の人物を複製し、複製はまだ登録しない")
	var troops := editor.find_child("StrategyPersonTroops", true, false) as SpinBox
	var count := int(troops.value)
	troops.value = maxi(0, count - 1) if count > 0 else 1
	_check(editor.title.contains("未適用"), "数値欄の変更も下書きとして知らせる")

	# 枠の×が走る経路。標準の閉じる処理が順に走っても確認を出す。
	editor.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await process_frame
	await process_frame
	prompt = _prompt(editor)
	_check(is_instance_valid(editor) and editor.visible and prompt != null, "枠から閉じても確認が出る")
	prompt.canceled.emit()
	await process_frame
	_check(is_instance_valid(editor) and editor.visible and troops.value != count,
		"枠からの終了をやめると数値の下書きが残る")
	editor.confirmed.emit()
	await process_frame
	_prompt(editor).custom_action.emit(&"discard")
	await process_frame
	_check(not is_instance_valid(editor) and people.size() == initial_count, "破棄して閉じると複製を登録しない")

	map._open_people()
	var closing := map.get_child(map.get_child_count() - 1) as AcceptDialog
	await process_frame
	var close_name := closing.find_child("StrategyPersonName", true, false) as LineEdit
	_enter(close_name, "保存した見張り")
	closing.get_ok_button().pressed.emit()
	await process_frame
	_prompt(closing).confirmed.emit()
	await process_frame
	_check(not is_instance_valid(closing) and people[0].name == "保存した見張り", "適用して閉じると入力が作品に入る")
	map.queue_free()
	await process_frame
	_finish()


func _enter(field: LineEdit, value: String) -> void:
	field.text = value
	field.text_changed.emit(value)


func _select(list: ItemList, row: int) -> void:
	list.select(row)
	list.item_selected.emit(row)


func _prompt(person: AcceptDialog) -> ConfirmationDialog:
	return person.get_node_or_null("StrategyPersonPending") as ConfirmationDialog


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		push_error(label)
		failed += 1
	return ok


func _finish() -> void:
	print("人材の未適用の下書き　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
