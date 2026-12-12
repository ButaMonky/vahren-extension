# 地図のイベントを一覧で選び、名前や発生条件を編集する欄。
extends VBoxContainer

const Lua := preload("res://scripts/terrain_lua.gd")
const NumberSlider := preload("number_slider.gd")

var tool
var _list: ItemList
var _new: Button
var _duplicate: Button
var _remove: Button
var _details: VBoxContainer
var _title: LineEdit
var _area: OptionButton
var _object: OptionButton
var _source: CodeEdit
var _notice: Label
var _start_time: NumberSlider


func setup(owner_tool) -> void:
	tool = owner_tool
	add_child(tool.editor.make_label("地図のイベント"))
	_list = ItemList.new()
	_list.name = "GimmickEventList"
	_list.custom_minimum_size.y = 86
	_list.item_selected.connect(tool.select_event)
	add_child(_list)

	var actions := HBoxContainer.new()
	_new = _button("GimmickEventNew", "新規", tool.add_event)
	actions.add_child(_new)
	_duplicate = _button("GimmickEventDuplicate", "複製", tool.duplicate_event)
	_remove = _button("GimmickEventRemove", "一覧から外す", tool.remove_event)
	actions.add_child(_duplicate)
	actions.add_child(_remove)
	add_child(actions)

	_details = VBoxContainer.new()
	add_child(_details)


func _button(node_name: String, caption: String, action: Callable) -> Button:
	var button: Button = tool.editor._button(caption, action)
	button.name = node_name
	return button


func refresh() -> void:
	var event: Dictionary = tool.doc()
	_list.clear()
	for entry: Dictionary in tool.editor.gimmick_docs:
		var i := _list.add_item(String(entry.data.get("name", entry.path)))
		_list.set_item_tooltip(i, String(entry.path))
	if not event.is_empty():
		_list.select(tool.doc_i)
		_list.ensure_current_is_visible()
	_new.disabled = tool.ensemble_preview
	_duplicate.disabled = tool.ensemble_preview or event.is_empty()
	_remove.disabled = tool.ensemble_preview or event.is_empty()
	for child in _details.get_children():
		_details.remove_child(child)
		child.queue_free()
	if tool.ensemble_preview:
		_details.add_child(tool.editor.make_note("台本を編集するには「戦闘全体の下見」をオフにします"))
		return
	if event.is_empty():
		_details.add_child(tool.editor.make_note("「新規」から、この地図で起きるイベントを作れます"))
		return
	_build_details(event)


func _build_details(event: Dictionary) -> void:
	_details.add_child(tool.editor.make_label("選んだイベント"))
	_title = LineEdit.new()
	_title.name = "GimmickEventName"
	_title.text = String(event.get("name", ""))
	_title.placeholder_text = "イベント名（Enter で確定）"
	_title.text_submitted.connect(_rename)
	_details.add_child(_title)

	_start_time = NumberSlider.new()
	_start_time.name = "GimmickStartTime"
	_start_time.min_value = 0
	_start_time.max_value = 9999
	_start_time.step = 0.5
	_start_time.suffix = "秒"
	var data: Variant = event.get("start", {})
	var typed_start: Dictionary = data if data is Dictionary else {}
	_start_time.value = float(typed_start.get("t", 0.0))
	_start_time.value_changed.connect(tool.set_event_start)
	_details.add_child(_start_time)
	_details.add_child(tool.time_note(_start_time, "GimmickStartTimeNote"))

	var signal_row := HBoxContainer.new()
	signal_row.add_child(tool.editor.make_label("章に返す合図"))
	var result_signal := LineEdit.new()
	result_signal.name = &"GimmickResultSignal"
	result_signal.text = String(event.get("result_signal", ""))
	result_signal.placeholder_text = "空欄で合図なし"
	result_signal.tooltip_text = "任意。UTF-8で64バイトまで。Enterを押すか入力欄を離れると確定します。"
	result_signal.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var commit_signal := func():
		if result_signal.is_inside_tree() and is_same(event, tool.doc()):
			result_signal.text = tool.set_event_result_signal(result_signal.text)
	result_signal.text_submitted.connect(func(_value: String): commit_signal.call())
	result_signal.focus_exited.connect(commit_signal)
	signal_row.add_child(result_signal)
	_details.add_child(signal_row)

	var trigger := FoldableContainer.new()
	trigger.title = "発生条件（Lua）"
	var source: Variant = event.get("trigger", {})
	var condition: Dictionary = source if source is Dictionary else {}
	trigger.folded = condition.is_empty()
	var fields := VBoxContainer.new()
	trigger.add_child(fields)
	fields.add_child(tool.editor.make_note("条件が成立すると、指定した待ち時間の後に再生します。下見では選んだイベントの0秒から再生できます"))
	var area_names: Array = tool.editor.map.areas.keys()
	var object_names: Array = []
	for object: Dictionary in tool.editor.map.objects:
		var object_name := String(object.get("event_name", ""))
		if not object_name.is_empty() and not object_names.has(object_name):
			object_names.append(object_name)
	_area = _target(fields, "GimmickTriggerArea", "区域", area_names, String(condition.get("area", "")))
	_object = _target(fields, "GimmickTriggerObject", "物", object_names, String(condition.get("object", "")))
	_source = CodeEdit.new()
	_source.name = "GimmickTriggerLua"
	_source.text = String(condition.get("lua", ""))
	_update_start_caption(_source.text)
	_source.placeholder_text = "return unit_count() >= 20"
	_source.custom_minimum_size.y = 76
	_source.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	fields.add_child(_source)
	preload("res://scripts/strategy/lua_author_reference.gd").add_source_button(fields, _source, "gimmick")
	fields.add_child(_button("GimmickTriggerApply", "条件を適用", _apply_trigger))
	_notice = tool.editor.make_note("")
	fields.add_child(_notice)
	_details.add_child(trigger)


func _target(parent: Control, node_name: String, label: String, values: Array, current: String) -> OptionButton:
	var row := HBoxContainer.new()
	row.add_child(tool.editor.make_label(label))
	var choices := OptionButton.new()
	choices.name = node_name
	choices.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choices.clip_text = true
	choices.add_item("指定なし")
	choices.set_item_metadata(0, "")
	values.sort()
	for value: String in values:
		choices.add_item(value)
		choices.set_item_metadata(choices.item_count - 1, value)
		if value == current:
			choices.select(choices.item_count - 1)
	if not current.is_empty() and choices.selected == 0:
		choices.add_item("参照なし：" + current)
		choices.set_item_metadata(choices.item_count - 1, current)
		choices.select(choices.item_count - 1)
	row.add_child(choices)
	parent.add_child(row)
	return choices


func _rename(new_name: String) -> void:
	var error: String = tool.rename_event(new_name)
	_title.text = String(tool.doc().get("name", ""))
	if error.is_empty():
		_list.set_item_text(tool.doc_i, _title.text)
	else:
		tool.editor._message(error)


func _apply_trigger() -> void:
	var lua := _source.text
	var problem := Lua.validate(lua, String(tool.doc().get("name", "イベント")))
	if not problem.is_empty():
		_notice.text = problem
		return
	var area := String(_area.get_selected_metadata())
	var object_name := String(_object.get_selected_metadata())
	tool.set_event_trigger(area, object_name, lua)
	_update_start_caption(lua)
	_notice.text = "発生条件を反映しました"


func _update_start_caption(lua: String) -> void:
	_start_time.prefix = "戦闘開始から" if lua.strip_edges().is_empty() else "条件成立から"
	_start_time.bar.queue_redraw()
