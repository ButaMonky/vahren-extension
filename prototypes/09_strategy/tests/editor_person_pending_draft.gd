# 人材の窓（#846）：作った人材は打ったその場で作品に入り、窓の中の「元に戻す／やり直す」（Ctrl+Z／Ctrl+Y）で戻せる。
# 新しい人材と複製の下書きだけは「追加」を押すまで作品に入らず、切替・閉じる時に確認する（消えない）。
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
	var undo := editor.find_child("StrategyPersonUndo", true, false) as Button
	var redo := editor.find_child("StrategyPersonRedo", true, false) as Button
	var troops := editor.find_child("StrategyPersonTroops", true, false) as SpinBox

	# ---- 作った人材：打ったその場で入る ----
	_check(not apply.visible and undo.disabled and redo.disabled, "作った人材では「適用」を出さない（履歴はまだ空）")
	map._dirty = false
	for part in ["港", "港の", "港の見張り"]:
		_enter(field, part)
	_check(people[0].name == "港の見張り" and not editor.title.contains("未適用") and map._dirty,
		"打ったその場で作品に入り、戦略地図も変更済みになる")
	_select(list, 1)
	_check(_prompt(editor) == null and list.is_selected(1) and field.text == other, "別の人材へは確認なしで移る")
	undo.pressed.emit()
	_check(people[0].name == original and list.is_selected(0) and field.text == original,
		"元に戻すで、続けて打った名前が 1 回で戻り、その人材を表示する")
	redo.pressed.emit()
	_check(people[0].name == "港の見張り", "やり直すで戻る")
	_enter(field, "  ")
	_check(people[0].name == "港の見張り" and editor._notice.text.contains("表示名"), "空の名前は作品に入れず、入力欄の下で知らせる")
	_enter(field, "港の見張り")
	# 数値欄と、Ctrl+Z（文字の欄の外）
	var count := int(troops.value)
	var changed := count - 1 if count > 0 else 1
	troops.value = changed
	_check(int(people[0].troops) == changed, "数値もその場で入る")
	field.release_focus()
	_key(editor, KEY_Z, false)
	_check(int(people[0].troops) == count, "Ctrl+Z で数値を戻す")
	_key(editor, KEY_Y, false)
	_check(int(people[0].troops) == changed, "Ctrl+Y でやり直す")
	_key(editor, KEY_Z, false)
	_key(editor, KEY_Z, true)
	_check(int(people[0].troops) == changed, "Ctrl+Shift+Z でもやり直す")
	# 勢力を変えると、その勢力の拠点へ移る（拠点が空のまま作品に入らない）
	var faction := editor.find_child("StrategyPersonFaction", true, false) as OptionButton
	var before_faction: String = people[0].get("faction", "")
	var target := ""
	for f: Dictionary in map.doc.data.factions:
		if f.id != before_faction and map.doc.data.bases.any(func(b: Dictionary) -> bool: return b.get("owner", "") == f.id):
			target = f.id
			break
	if target != "":
		for i in faction.item_count:
			if faction.get_item_metadata(i) == target:
				faction.select(i)
				faction.item_selected.emit(i)
		var base_owner := ""
		for b: Dictionary in map.doc.data.bases:
			if b.id == people[0].base:
				base_owner = b.get("owner", "")
		_check(people[0].faction == target and base_owner == target, "勢力を変えると、その勢力の拠点へ移る")
		undo.pressed.emit()
		_check(people[0].get("faction", "") == before_faction, "勢力の変更も 1 回で戻る（拠点も一緒）")

	# ---- 新しい人材の下書き：追加するまで入らない ----
	add.pressed.emit()
	_check(apply.visible and field.text == "新しい人材" and people.size() == initial_count, "追加は下書きから始め、まだ作品に入れない")
	_enter(field, "まだ配置していない下書き")
	_check(editor.title.contains("未適用"), "下書きは未適用と知らせる")
	editor.get_ok_button().pressed.emit()
	await process_frame
	var prompt := _prompt(editor)
	_check(editor.visible and prompt != null and prompt.get_ok_button().disabled
		and prompt.dialog_text.contains("拠点"), "無効な下書きを閉じようとすると理由を案内し、追加できない")
	prompt.canceled.emit()
	await process_frame
	_check(field.text == "まだ配置していない下書き", "閉じる確認をやめると下書きが残る")
	undo.pressed.emit()
	_check(people[0].name == "港の見張り", "下書きの間は元に戻すを使わない（作品の値は変えない）")
	_select(list, 0)
	_prompt(editor).custom_action.emit(&"discard")
	await process_frame
	_check(field.text == "港の見張り" and people.size() == initial_count, "下書きを捨てると人物は増えない")
	# 追加して、元に戻すで消し、やり直すで戻す
	add.pressed.emit()
	_enter(field, "追加した見張り")
	var base := editor.find_child("StrategyPersonBase", true, false) as OptionButton
	base.select(1)
	base.item_selected.emit(1)
	var new_id: String = editor._draft.id
	apply.pressed.emit()
	_check(people.size() == initial_count + 1 and people.back().id == new_id and not apply.visible, "追加すると作品に入る")
	undo.pressed.emit()
	_check(people.size() == initial_count and not people.any(func(p: Dictionary) -> bool: return p.id == new_id), "元に戻すで追加を取り消す")
	redo.pressed.emit()
	_check(people.size() == initial_count + 1 and people.back().id == new_id, "やり直すで追加し直す")

	# ---- 複製の下書き ----
	_select(list, 0)
	duplicate.pressed.emit()
	_check(field.text.ends_with("（複製）") and people.size() == initial_count + 1, "複製はまだ登録しない")
	_enter(field, "複製した見張り")
	editor.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await process_frame
	await process_frame
	prompt = _prompt(editor)
	_check(is_instance_valid(editor) and editor.visible and prompt != null, "枠から閉じても下書きの確認が出る")
	prompt.canceled.emit()
	await process_frame
	editor.confirmed.emit()
	await process_frame
	_prompt(editor).custom_action.emit(&"discard")
	await process_frame
	_check(not is_instance_valid(editor) and people.size() == initial_count + 1, "捨てて閉じると複製を登録しない")
	map.queue_free()
	await process_frame
	_finish()


func _enter(field: LineEdit, value: String) -> void:
	field.text = value
	field.text_changed.emit(value)


func _select(list: ItemList, row: int) -> void:
	list.select(row)
	list.item_selected.emit(row)


func _key(window: Window, code: Key, shift: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	event.ctrl_pressed = true
	event.shift_pressed = shift
	window._input(event)


func _prompt(person: AcceptDialog) -> ConfirmationDialog:
	return person.get_node_or_null("StrategyPersonPending") as ConfirmationDialog


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
		print("  ok  ", label)
	else:
		push_error(label)
		print("  NG  ", label)
		failed += 1
	return ok


func _finish() -> void:
	print("人材の窓（その場で反映・下書き）　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
