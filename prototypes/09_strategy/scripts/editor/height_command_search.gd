# 高さモードのメニューから検索用の一覧を作る。
# 選ばれた項目は、通常のメニューが選ばれた時と同じシグナルで実行する。
extends AcceptDialog

var _query := LineEdit.new()
var _results := ItemList.new()
var _entries: Array[Dictionary] = []


# 実際に開けるメニューから、項目名と呼び先を集めて表示する。
func open(bar: Control) -> void:
	title = "コマンドの検索"
	ok_button_text = "実行"
	var box := VBoxContainer.new()
	add_child(box)
	_query.name = "CommandQuery"
	_query.placeholder_text = "項目の名前を入力"
	box.add_child(_query)
	_results.name = "CommandResults"
	_results.custom_minimum_size = Vector2(460, 300)
	box.add_child(_results)
	for button: MenuButton in bar.find_children("*", "MenuButton", false, false):
		if button.visible: _collect(button.get_popup(), button.text)
	_query.text_changed.connect(_filter)
	_query.text_submitted.connect(func(_text: String) -> void: _run_selected())
	_query.gui_input.connect(_navigate)
	_results.item_activated.connect(func(_index: int) -> void: _run_selected())
	confirmed.connect(_run_selected)
	canceled.connect(queue_free)
	_filter("")
	popup_centered()
	_query.grab_focus()


# 最近開いた地図など、その時点のサブメニューの中までたどる。
func _collect(popup: PopupMenu, category: String) -> void:
	popup.about_to_popup.emit()
	for i in popup.item_count:
		if popup.is_item_separator(i) or popup.is_item_disabled(i): continue
		var label := popup.get_item_text(i)
		if not popup.get_item_submenu(i).is_empty():
			_collect(popup.get_item_submenu_node(i), category + " → " + label)
		else:
			_entries.append({"label": label, "group": category, "popup": popup, "id": popup.get_item_id(i)})


# 同じ文字列を含む候補の中で、完全に同じ項目名を最初に出す。
func _filter(text: String) -> void:
	_results.clear()
	for exact: bool in [true, false]:
		for i in _entries.size():
			var entry := _entries[i]
			var label: String = entry.label
			if (label == text) != exact or not label.contains(text): continue
			var row := _results.add_item(entry.group + " → " + label)
			_results.set_item_metadata(row, i)
	if _results.item_count > 0: _results.select(0)


# 入力欄から上下キーで候補を選べるようにする。
func _navigate(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or _results.item_count == 0: return
	if event.keycode not in [KEY_UP, KEY_DOWN]: return
	var current := _results.get_selected_items()[0]
	_results.select(clampi(current + (-1 if event.keycode == KEY_UP else 1), 0, _results.item_count - 1))
	_results.ensure_current_is_visible()
	_query.accept_event()


# 入力欄の Enter と決定ボタンのどちらでも一度だけ実行する。
func _run_selected() -> void:
	if is_queued_for_deletion(): return
	var selected := _results.get_selected_items()
	if selected.is_empty(): return
	var entry := _entries[int(_results.get_item_metadata(selected[0]))]
	hide()
	queue_free()
	var popup: PopupMenu = entry.popup
	popup.id_pressed.emit(int(entry.id))
