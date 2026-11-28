# 選択メニューの境界の操作。距離を指定するものは、利用者の確定を待って一回だけ履歴に積む。
# 地図そのものには書き込まず、表示中の地図の選択率を変更する。
extends RefCounted

const Operations := preload("selection_operations.gd")
const Catalog := preload("height_workbench_catalog.gd")


# 半径が不要な項目は直接実行し、必要な項目は数値を入力する窓を開く。
static func run(ed, action: String) -> void:
	var title: String = Catalog.COMMANDS.find_key(action)
	if action in ["sharpen", "remove_holes"]:
		_apply(ed, action, title, 1, false)
		return
	var dialog := ConfirmationDialog.new()
	dialog.name = "SelectionAmountDialog"
	dialog.title = title
	dialog.exclusive = true
	var box := VBoxContainer.new()
	dialog.add_child(box)
	var row := HBoxContainer.new()
	box.add_child(row)
	var caption := "縁の幅" if action == "border" else "半径"
	if action in ["grow", "shrink"]: caption = "縁を動かす距離"
	row.add_child(ed.make_label(caption))
	var number := preload("number_slider.gd").new()
	number.name = "SelectionRadius"
	number.min_value = 1
	number.max_value = maxi(255, maxi(ed.map.width, ed.map.height))
	number.step = 0.1 if action == "feather" else 1.0
	number.value = 3 if action == "feather" else 1
	number.suffix = "マス"
	number.select_all_on_focus = true
	row.add_child(number)
	var soft: CheckBox
	if action == "border":
		soft = CheckBox.new()
		soft.name = "SelectionSoftBorder"
		soft.text = "縁をぼかす"
		box.add_child(soft)
	dialog.register_text_enter(number.get_line_edit())
	dialog.confirmed.connect(_confirmed.bind(ed, ed.docs[ed.doc_i], action, title, number, soft))
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	ed._ui.add_child(dialog)
	dialog.popup_centered()
	number.get_line_edit().grab_focus()


# 最後に打った数値も反映し、窓を開いた地図にだけ操作を適用する。
static func _confirmed(ed, doc, action: String, title: String, number: SpinBox, soft: CheckBox) -> void:
	if ed.doc_i < 0 or ed.docs[ed.doc_i] != doc: return
	number.apply()
	_apply(ed, action, title, number.value, soft != null and soft.button_pressed)


# 以前の矩形道具が作った選択にも同じ演算を使う。何も選んでいないときは記録を増やさない。
static func _apply(ed, action: String, title: String, radius: float, soft: bool) -> void:
	var source: EditorSelectionMask = ed.selection_mask
	if not source.active:
		var legacy: Rect2i = ed.selection_tool().rect.intersection(Rect2i(Vector2i.ZERO, source.dimensions))
		if not legacy.has_area(): return
		source = source.copy()
		for y in range(legacy.position.y, legacy.end.y):
			for x in range(legacy.position.x, legacy.end.x):
				source.set_value(Vector2i(x,y), 1.0)
	ed.apply_selection(Operations.transform(source, action, radius, soft), title)
