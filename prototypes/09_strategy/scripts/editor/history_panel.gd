extends VBoxContainer

var ed
var memory:=Label.new()
var list:=ItemList.new()
var updating:=false

func setup(editor) -> void:
	ed=editor
	add_child(memory)
	list.name="HistorySteps"
	list.size_flags_vertical=Control.SIZE_EXPAND_FILL
	add_child(list)
	list.item_selected.connect(jump)
	var row:=HBoxContainer.new()
	add_child(row)
	row.add_child(ed._button("元に戻す",ed.undo))
	row.add_child(ed._button("やり直し",ed.redo))
	row.add_child(ed._button("履歴を消す",func(): ed.history.clear()))
	visibility_changed.connect(refresh)
	refresh()

func refresh() -> void:
	if not is_visible_in_tree() or not ed or updating: return
	memory.text="履歴の使用量（概算） %.2f MB / %d MB"%[ed.history.memory_bytes()/1048576.0,ed._height_ui.settings.history_mb]
	list.clear()
	if ed.doc_i<0: return
	var past: Array=ed.history._past
	var future: Array=ed.history._future.duplicate()
	future.reverse()
	list.add_item("開始時",get_theme_icon("GuiRadioUnchecked","EditorIcons") if has_theme_icon("GuiRadioUnchecked","EditorIcons") else null)
	var index:=0
	for item in past+future:
		index+=1
		list.add_item(("● " if index<=past.size() else "○ ")+String(item.label))
	list.select(past.size())
	list.ensure_current_is_visible()

func jump(index: int) -> void:
	updating=true
	while ed.history.undo_count()>index:
		if not ed.history.undo(): break
	while ed.history.undo_count()<index:
		if not ed.history.redo(): break
	updating=false
	refresh()
